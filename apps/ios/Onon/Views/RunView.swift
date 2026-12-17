import CoreImage.CIFilterBuiltins
import SwiftUI

struct RunView: View {
    @EnvironmentObject private var model: AppModel
    @State private var invitations: [RunInvite] = []
    @State private var pending: RunInvite?
    @State private var session: RunSession?
    @State private var scannedPayload: String?
    @State private var scanning = false
    @State private var creating = false
    @State private var selected: RecordingSummary?

    var body: some View {
        NavigationStack {
            Group {
                if let session {
                    RunMap(session: session) {
                        session.pause()
                        self.session = nil
                    }
                    .id(session.invite.id)
                } else {
                    lobby
                }
            }
            .navigationTitle("Progressive Trail Release")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $scanning, onDismiss: {
                guard let payload = scannedPayload else { return }
                scannedPayload = nil
                do { pending = try RunInvite.scan(payload) }
                catch { model.alertMessage = "Scan a valid local run invitation." }
            }) {
                NavigationStack {
                    QRCodeScannerView { payload in
                        scannedPayload = payload
                        scanning = false
                    }
                    .navigationTitle("Scan run invitation")
                    .toolbar { Button("Cancel") { scanning = false } }
                }
            }
            .alert("Join this run?", isPresented: Binding(
                get: { pending != nil }, set: { if !$0 { pending = nil } }
            ), presenting: pending) { invite in
                Button("Join") { session = RunSession(invite: invite) }
                Button("Cancel", role: .cancel) {}
            } message: { invite in
                Text("\(invite.role.title) on \(invite.server.absoluteString)\nJoin only a trusted server. Joining does not enable recording uploads.")
            }
            .confirmationDialog("Create a 24-hour run?", isPresented: Binding(
                get: { selected != nil }, set: { if !$0 { selected = nil } }
            ), presenting: selected) { recording in
                Button("Create run") {
                    creating = true
                    Task {
                        defer { creating = false }
                        do { invitations = try await RunInvite.create(recordingID: recording.id) }
                        catch { model.alertMessage = "Could not create run. Check the recording is synced to this server." }
                    }
                }
            } message: { recording in
                Text("Share the trail recorded \(recording.startedAt.formatted()) with the trailmaster. Hounds see only released sections.")
            }
        }
    }

    private var lobby: some View {
        List {
            if invitations.isEmpty {
                Section("Trailmaster, trailmistress or hound") {
                    Button("Scan run invitation", systemImage: "qrcode.viewfinder") { scanning = true }
                    Text("Join on the same local network. No pairing required.")
                }
                Section("Hare · Choose a synced recording") {
                    let choices = model.recordings.filter { $0.syncState == .confirmed && $0.sampleCount > 1 }
                    if !model.isPaired || choices.isEmpty {
                        Text("Finish a recording and sync it under Server to create a run.")
                    } else {
                        ForEach(choices) { recording in
                            Button { selected = recording } label: {
                                VStack(alignment: .leading) {
                                    Text(recording.startedAt.formatted())
                                    Text("\(recording.sampleCount) points · \(recording.waypointCount) waypoints").font(.caption)
                                }
                            }
                        }
                    }
                }
                if creating { ProgressView("Creating run…") }
            } else {
                Section("Run invitations") {
                    Text("Show the private code only to the person controlling release. Codes expire in 24 hours. Keep this screen available for rescanning.")
                    ForEach(invitations, id: \.role) { invite in
                        NavigationLink(invite.role == .leader ? "Private · \(invite.role.title)" : "Share with hounds") {
                            InvitationCode(invite: invite)
                        }
                    }
                    Button("Forget these codes", role: .destructive) { invitations = [] }
                }
            }
        }
        .disabled(creating)
    }
}

private struct InvitationCode: View {
    let invite: RunInvite

    var body: some View {
        VStack(spacing: 16) {
            Text(invite.role.title).font(.title2.bold())
            if let image = code {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(24)
                    .background(.white)
                    .accessibilityLabel("Run QR code for \(invite.role.title)")
            } else {
                Text("Could not generate invitation.")
            }
            Text(invite.role == .leader ? "Anyone with this code can see and release the full trail." : "Scan in Onon under Run.")
        }
        .padding()
    }

    private var code: UIImage? {
        guard let data = try? JSONEncoder().encode(invite) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        guard let output = filter.outputImage,
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}

private struct RunMap: View {
    @ObservedObject var session: RunSession
    let leave: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var recenter = 0
    @State private var preview = false
    @State private var manual: Double?
    @State private var confirmAdvance = false
    @State private var confirmClose = false
    @State private var failedClose = false

    var body: some View {
        VStack(spacing: 10) {
            if session.closed {
                ContentUnavailableView("Run ended or invitation expired", systemImage: "flag.checkered")
            } else if !session.ready {
                ProgressView("Connecting to run…")
                if !session.connected { Text("Check local network access. Retrying automatically.").font(.caption) }
            } else {
                if let style = BundledMap.cachedStyleURL(dark: colorScheme == .dark) {
                    MapCanvas(styleURL: style, recording: nil, visibleBounds: .constant(nil),
                              initialZoomLevel: 16, recenterRequest: recenter,
                              runPoints: session.points.prefix(visibleCount))
                    .overlay(alignment: .topTrailing) {
                        Button { recenter += 1 } label: {
                            Image(systemName: "location.fill").frame(width: 44, height: 44)
                        }
                        .background(.regularMaterial, in: Circle())
                        .accessibilityLabel("Follow my location")
                        .padding()
                    }
                } else {
                    ContentUnavailableView("Offline map unavailable", systemImage: "map")
                }
                if !session.connected { Label("Offline · Retrying", systemImage: "wifi.slash") }
                if session.invite.role == .leader {
                    controls.padding(.horizontal)
                } else {
                    Text(session.points.isEmpty ? "Waiting for trail release" : "Following released trail")
                }
            }
        }
        .padding(.bottom)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button("Leave", action: leave) }
            if session.invite.role == .leader && session.ready && !session.closed {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("End", role: .destructive) { confirmClose = true }
                }
            }
        }
        .confirmationDialog("End run and revoke both invitations?", isPresented: $confirmClose) {
            Button("End run", role: .destructive) {
                Task {
                    do { try await session.close() }
                    catch { failedClose = true }
                }
            }
        } message: { Text("Offline phones may retain the last released trail until they reconnect.") }
        .alert("Could not end run. Release paused. Reconnect and retry.", isPresented: $failedClose) {
            Button("OK") {}
        }
        .task {
            while !Task.isCancelled && !session.closed {
                await session.refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .onDisappear { session.pause() }
    }

    private var visibleCount: Int {
        if let manual { return Int(manual) }
        return preview ? session.released : session.points.count
    }

    @ViewBuilder private var controls: some View {
        VStack(spacing: 8) {
            Text("\(session.released) of \(session.points.count) points released")
            if session.progress.count > session.released {
                Text("Waiting to send \(session.progress.count - session.released) points").font(.caption)
            }
            if let manual {
                Text("Preview through point \(Int(manual))").font(.headline)
                Slider(value: Binding(get: { manual }, set: { self.manual = $0 }),
                       in: Double(session.progress.count)...Double(session.points.count), step: 1)
                    .accessibilityLabel("Release through point")
                HStack {
                    Button("Cancel") { self.manual = nil }
                    Button("Release section") { confirmAdvance = true }
                        .disabled(Int(manual) <= session.progress.count)
                }
                .confirmationDialog("Release through point \(Int(manual))?", isPresented: $confirmAdvance) {
                    Button("Release to all hounds", role: .destructive) {
                        session.advance(to: Int(manual))
                        self.manual = nil
                    }
                }
            } else {
                Toggle("Show hounds’ view", isOn: $preview)
                if session.progress.count < session.points.count {
                    HStack {
                        if session.active {
                            Button("Pause release") { session.pause() }
                        } else {
                            Button("Start release") { session.start() }
                            Button("Advance manually") { manual = Double(session.progress.count) }
                        }
                    }.buttonStyle(.borderedProminent)
                    if session.active {
                        ReleaseStatus(recorder: session.recorder)
                    } else {
                        Text("Keep Run open. The visible trail end may suggest your position.").font(.caption)
                    }
                }
            }
        }
    }
}

private struct ReleaseStatus: View {
    @ObservedObject var recorder: LocationRecorder
    var body: some View {
        Text(recorder.lastError ?? (recorder.lastLocation == nil ? "Waiting for GPS" : "Following trail in order · 20 m radius"))
            .font(.caption)
    }
}
