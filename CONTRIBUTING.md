# Contributing to EchoPaw

EchoPaw is in planning. Start with the [README](README.md) and the focused documents in `docs/`. Planning fixes, source verification, user-flow feedback and tightly scoped prototypes are welcome. Discuss architecture changes or production work in an issue before opening a large pull request.

1. Ask or file an issue describing the user problem, suggested change and how to verify it. Use the [private reporting path](SECURITY.md) for security findings.
2. Make one focused change. Keep decisions, proposed behavior and test results distinct. For provider and platform claims, link primary documentation, add the date reviewed, and record what needs a live or hardware check.
3. Keep credentials, viewer content, personal character material, and voice files out of commits, examples and screenshots. Use synthetic test data and assets you have permission to contribute. Include relevant license and author details for new dependencies or assets.
4. Run the applicable build or test instructions in the owning directory. For text-only changes, check links, paths and `git diff --check`. List results and manual checks still pending in your pull request.

For the documentation site, follow [the site’s local build instructions](apps/docs/README.md). See the [native development guide](apps/native/README.md) for the Xcode project. Twitch sign-in in a source build is optional: copy `apps/native/Config/Config.xcconfig.example` to the ignored `Config.xcconfig` and add the Client ID of your own public Twitch application, as the [developer installation guide](apps/docs/src/content/docs/develop/installation.md#twitch-client-id) explains. Without it the app runs with Twitch Connect off. The ID is public, but keep it out of commits, and never add a client secret. Xcode's file template writes a locale date such as 12/2/26, so run `bun scripts/check-swift-headers.ts --fix` from the repository root after you create a Swift file. Contributions are covered by [the repository license](LICENSE) unless a file has its own stated license and permission.

## Headless snapshots

To review the app without it taking over your screen or pointer, render it into windows that are never shown. The `HeadlessSnapshotTests` suite in `EchoPawTests` does this. It reports as skipped unless you give it an output folder:

```sh
TEST_RUNNER_ECHOPAW_SNAPSHOT_DIR="$TMPDIR/echopaw-headless" xcodebuild \
  -project apps/native/EchoPaw.xcodeproj -scheme EchoPaw -destination 'platform=macOS,arch=arm64' \
  -parallel-testing-enabled NO -only-testing:EchoPawTests/HeadlessSnapshotTests test
```

xcodebuild passes the variable to the tests as `ECHOPAW_SNAPSHOT_DIR`. The folder gets 68 PNGs at 2x named `headless-<appearance>-<size>-<NN>-<page>.png`, numbered like the CI tour, plus a `manifest.json`. Each run replaces the earlier `headless-*.png` files there. The set covers every sidebar page, the Character inspector, the EchoPaw is stopped banner on Dashboard and Character, the still-off row each shows after Resume, the Twitch sign-in waiting state with its code hidden, each Quick Start step and the Quick Start finish screen before and during a practice stop, in light and dark at the default and minimum window sizes. It uses the starter wolf, throwaway preferences, in-memory credentials and the Debug Twitch fixture. It never contacts the network, asks for the microphone or plays sound. Auto-blink keeps its default, on, with its timer stopped so the eyes stay open. The CI tour turns it off. A run leaves one empty preferences file, `~/Library/Preferences/com.mrdemonwolf.echopaw.tests.snapshots.plist`. To remove it and the per-screen files that earlier builds of the suite left, run `rm -f ~/Library/Preferences/com.mrdemonwolf.echopaw.tests.snapshots*.plist`. The Microphone page still shows whether this Mac already granted EchoPaw Dev microphone access. xcodebuild launches EchoPaw Dev as the test host. In a unit test run it opens no workspace, Quick Start window, menu bar item or Dock icon, and each snapshot draws in a window that stays off screen.

The capture draws the layer tree inside the test process, so it differs from the CI tour:

- Liquid Glass, materials and shadows need the window server. The sidebar panel and title bar draw flat on the window background with square corners, and toolbar buttons show only their outlines.
- The window never has focus. AppKit draws its parts unfocused: gray window buttons, title and toolbar labels, switches and sidebar selection. SwiftUI controls draw as focused.
- Sidebar text and symbols lose vibrancy and draw in the plain label color, so section headers are not dimmed.
- Hover, focus rings, menus, popovers, sheets, dialogs and the OBS mascot window are not captured. Use the CI tour for those.

## Continuous integration and test builds

Pull requests and pushes to `main` run the docs checks, native unit tests and workspace UI tests. GitHub runs the native tests on Apple silicon with Xcode 26.6. One macOS job builds once, then runs the unit tests and the UI tests. Test credentials are synthetic, and the tests never need the Twitch client ID secret. Debug builds read `ECHOPAW_TEST_CHOOSE_PNG` so UI tests can pick a PNG without the open panel. XCUITest could not see that panel on the hosted macOS 26 runner in run 49707422970 (2026-12-15). A failing native job keeps its XCTest result bundles for three days. A new push to a pull request cancels its older run. CI never cancels a `main` run once it starts.

Since 2026-12-16, every native run that reaches the UI tests uploads a screenshot tour of each workspace page, the Quick Start welcome, the Twitch sign-in waiting state, the stopped banner, the still-off row after Resume and the OBS mascot window in light and dark as the seven-day `ui-tour-screenshots` artifact. To view it, open the run in [Actions](https://github.com/MrDemonWolf/echopaw/actions/workflows/ci.yml), download that artifact and unzip it to browse PNGs named `tour-<appearance>-<size>-<page>.png`.

The app supports macOS 15.0, so a second, non-blocking job checks that release on the hosted `macos-15` Apple silicon runner. It uses Xcode 26.3, the newest Xcode on that image (runner images list, read 2026-12-16), because Xcode 26.6 is not installed there. It builds once, runs `EchoPawTests`, then runs only the light default-size tour. The job sets `TEST_RUNNER_ECHOPAW_TOUR_SUFFIX=macos15`, which xcodebuild passes to the tour as `ECHOPAW_TOUR_SUFFIX`, so its shots are named `tour-light-default-<page>-macos15.png`. They upload as the three-day `ui-tour-screenshots-macos15` artifact, and a failed run keeps its result bundles for three days as `native-test-results-macos15`. A failure marks this job only: the run still passes, and the Release job does not wait for it.

After the checks pass, the Release job builds `TWITCH_CLIENT_ID` into the app when the repository secret exists, so fork pull requests build with Connect off. It verifies the binary architecture, minimum macOS version, bundle signature and that built-in client ID. Without the secret it still runs those checks but delivers no test build, so every delivered build can connect to Twitch. Successful main runs offer a seven-day ad hoc test build and a static docs artifact in [Actions](https://github.com/MrDemonWolf/echopaw/actions/workflows/ci.yml). Unzip the native artifact twice to reach the app. Production DMGs, Sparkle feeds and the public docs domain follow the [release gates](docs/architecture/distribution.md).

Follow the [Code of Conduct](CODE_OF_CONDUCT.md) in project spaces.
