# Internal iPhone beta

Run and Test use Debug. Archive uses Release. The shared Onon scheme keeps
the same product name for the test host. Debug installs as Onon Dev with a
purple icon, bundle ID `au.local.onon.dev` and deep link `onon-dev://pair`.
Release keeps the teal Onon identity `au.local.onon` and `onon://pair`.
Both accept printed laptop pairing codes in the original format after
confirmation. Each has its own recordings, preferences and Keychain access.
Pair Dev with an isolated test laptop. Pairing both to one server still sends
both sets of finished recordings there.

## Prepare locally

1. Follow the [iPhone requirements](../apps/ios/README.md#requirements).
   For a workspace, reference the prepared **two-city** map read-only.
   Confirm `onon-regions.pmtiles` is present. Do not rebuild through a symlink.
2. Run the [local checks](TESTING.md#iphone-builds-and-reports). Choose a
   new positive build number for each upload. The version comes from
   `MARKETING_VERSION`, the build from `CURRENT_PROJECT_VERSION`.
3. Run `scripts/ios.sh check-archive 4` for an unsigned Release rehearsal.
   The script checks app identity, URL scheme, icon, manifest and map archive.
   It refuses to overwrite a previous archive. Output stays under
   `.local/archives/Unsigned-Onon-4.xcarchive`.
4. For a signed candidate select the correct Apple team in Xcode, make sure
   the signing certificate and provisioning profile match, and set
   `ONON_TEAM_ID` in your local shell. Keep signing material outside Git.
   If the cached profile and certificate disagree, resolve provisioning
   with the team owner before continuing. A device-signed app by itself
   does not establish distribution eligibility.

   ```sh
   scripts/ios.sh archive 4
   scripts/ios.sh testflight 4
   ```

   The second command checks the signed archive, build number, team and
   internal-only export option locally. Neither command uploads. Open
   `.local/archives/Onon-4.xcarchive` in Organizer to inspect the archive.

## Separate approval for upload

Confirm the team owns the explicit Release identifier, has an App Store
Connect app record, upload permissions, valid distribution signing and
current agreements. Review the privacy report including MapLibre, precise
location handling, diagnostic feedback, export compliance, beta instructions
and the internal tester group. Check that the build number is unused.
Confirm whether an existing group automatically receives new builds.

Only with publication approval, run `scripts/ios.sh testflight 4 --upload`.
It passes [TestFlight.plist](../apps/ios/TestFlight.plist) to Xcode with
internal testing only and keeps the chosen build number. This path cannot
serve external testers or an App Store release. Use the build number from
your archive in every command. CI never uploads.

Check [Apple’s build status](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
and [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)
for processing, group availability, installation and feedback separately.
Use synthetic routes. TestFlight shares the Release identity. Back up important
recordings before replacing an existing install. If a beta fails, stop
distribution of the affected build and provide a verified replacement.
