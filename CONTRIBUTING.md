# Contributing to EchoPaw

EchoPaw is in planning. Start with the [README](README.md) and the focused documents in `docs/`. Planning fixes, source verification, user-flow feedback and tightly scoped prototypes are welcome. Discuss architecture changes or production work in an issue before opening a large pull request.

1. Ask or file an issue describing the user problem, suggested change and how to verify it. Use the [private reporting path](SECURITY.md) for security findings.
2. Make one focused change. Keep decisions, proposed behavior and test results distinct. For provider and platform claims, link primary documentation, add the date reviewed, and record what needs a live or hardware check.
3. Keep credentials, viewer content, personal character material, and voice files out of commits, examples and screenshots. Use synthetic test data and assets you have permission to contribute. Include relevant license and author details for new dependencies or assets.
4. Run the applicable build or test instructions in the owning directory. For text-only changes, check links, paths and `git diff --check`. List results and manual checks still pending in your pull request.

For the documentation site, follow [the site’s local build instructions](apps/docs/README.md). See the [native development guide](apps/native/README.md) for the Xcode project. Xcode's file template writes a locale date such as 12/2/26, so run `bun scripts/check-swift-headers.ts --fix` from the repository root after you create a Swift file. Contributions are covered by [the repository license](LICENSE) unless a file has its own stated license and permission.

## Continuous integration and test builds

Pull requests and pushes to `main` run the docs checks, native unit tests and workspace UI tests. GitHub runs the native tests on Apple silicon with Xcode 26.6. One macOS job builds once, then runs the unit tests and the UI tests. Test credentials are synthetic. Debug builds read `ECHOPAW_TEST_CHOOSE_PNG` so UI tests can pick a PNG without the open panel. XCUITest could not see that panel on the hosted macOS 26 runner in run 49707422970 (2026-12-15). A failing native job keeps its XCTest result bundles for three days. A new push to a pull request cancels its older run. CI never cancels a `main` run once it starts.

Since 2026-12-16, every native run that reaches the UI tests uploads a screenshot tour of each workspace page, the Quick Start welcome, the Twitch sign-in waiting state, the stopped rehearsal and the OBS mascot window in light and dark as the seven-day `ui-tour-screenshots` artifact. To view it, open the run in [Actions](https://github.com/MrDemonWolf/echopaw/actions/workflows/ci.yml), download that artifact and unzip it to browse PNGs named `tour-<appearance>-<size>-<page>.png`.

After the checks pass, the Release job verifies the binary architecture, minimum macOS version and bundle signature. Successful main runs offer a seven-day ad hoc test build and a static docs artifact in [Actions](https://github.com/MrDemonWolf/echopaw/actions/workflows/ci.yml). Unzip the native artifact twice to reach the app. Production DMGs, Sparkle feeds and the public docs domain follow the [release gates](docs/architecture/distribution.md).

Follow the [Code of Conduct](CODE_OF_CONDUCT.md) in project spaces.
