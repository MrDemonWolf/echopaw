# EchoPaw code audit, December 2, 2026

Audited 2026-12-02 at commit `7641109`, covering the work from 2026-11-18 to 2026-12-01. Fifteen read-only review lenses ran, and a second reviewer tried to refute each finding. This public copy leaves out one nit and two refuted items that concern other repositories or private session history. Status updated 2026-12-15.

## Status on 2026-12-15

| ID | Status | Commits on `main` |
| --- | --- | --- |
| M1 | Fixed. Run 49714834046 on `b4afee7` (2026-12-15) passed docs, every unit test and all 10 UI tests, and published the arm64 test build. Two earlier runs failed in one UI test each: 49707422970 because XCUITest could not see the hosted open panel, and 49713351285 because the test clicked the Character inspector before it drew. | `fc1f444`, `29af288`, `4de4df8`, `b4afee7` |
| M2 | Fixed. A `main` run that has started finishes, and one macOS job runs both suites. A `main` run still waiting to start is replaced by a newer push. A ruleset that requires CI is still open. | `fc1f444` |
| M3 | Fixed | `44a8670` |
| M4 | Fixed. Apply images keeps the pack's name, blinks and wardrobe, and asks first when the starter wolf hides a saved character. | `0c6d9e2`, `f483768` |
| M5 | Fixed | `af6d476`, `858cbb2`, `6de5cd6` |
| M6 | Partly fixed. Only an invalid-client reply maps to the Client ID message. The `invalid client` string on `/device` and `/token` is assumed, not yet measured. The live empty-scope gate stays open. | `af2ff30`, `32183e1`, `f2f7b35` |
| M7 | Fixed | `68d374e` |
| M8 | Fixed | `3ac69a4`, `30ea391` |
| M9 | Fixed | `ad9a0bf` |
| M10 | Fixed. `bun scripts/check-swift-headers.ts --fix` rewrites Xcode's locale dates. | `9a04e18`, `6de5cd6` |
| M11 | Fixed | `6fa445b` |
| L30 | Fixed. The sidebar button title follows the AppKit split item, and the UI test asserts it. | `69e41c1` |
| L48 | Superseded. The long-filename UI test picks its PNG through a Debug-only hook instead of the open panel. | `29af288` |

The 66 other low findings and the 19 nits shown here are still open.

## Verdict

- **Solid offline prototype.** No critical or high bugs survived verification. PackGuard import, Keychain use and credential redirects hold up.
- **The biggest gap is process, not code.** CI has not finished verifying any commit since `7a64353`, so the only downloadable test build is missing every Dec 1 UI fix.
- **Next action:** re-run CI on HEAD and get a fresh arm64 build before the Mac mini rehearsal. Then work the 11 medium items, starting with the OBS panel and character data loss.

## Scoreboard

132 kept findings from 15 lenses, merged into 99 after dedupe.

| Severity | Count |
| --- | --- |
| Critical | 0 |
| High | 0 |
| Medium | 11 |
| Low | 68 |
| Nit | 20 |
| Disputed | 0 |
| Refuted | 8 |

(P) marks a finding the verifier rated "plausible": the code path is real, but it was not proven by running the app. This copy shows 18 of these.

## Baseline checks

| Check | Result |
| --- | --- |
| Local docs checks and `xcodebuild` | Not run during the audit. |
| CI on HEAD `7641109` (run 46770450372) | EchoPawTests **pass**. Docs and design tokens **pass**. EchoPawUITests **cancelled**. Verify arm64 Release **skipped**. |
| CI on `478f5c4` (run 46744092878) | **Failed:** "The job was not acquired by Runner of type hosted even after multiple attempts". |
| Read-only checks the lenses ran | `check-swift-headers.ts` pass (30 files). `native-tokens.ts --check` pass. `sync-icon-logo.ts --check` pass. `check-links` on the existing dist pass (30 pages). |

Key point: the failures come from runner capacity and cancellations, not from failing tests. The unit tests pass on HEAD, but the UI tests have not run there.

## Top fixes

No critical or high findings survived. `claims-1` was filed as high and verified as medium.

Start here, in order:

1. **M1:** re-run CI on HEAD. The Mac mini build is stale.
2. **M2:** stop CI from cancelling main runs.
3. **M3:** stop the OBS mascot panel from hiding on Cmd-H. This is a one-line fix.
4. **M4:** stop "Apply images" from wiping a pack's outfits and blink art.
5. **M5:** give users a way to delete imported character art.

Full details for all 11 are in the next section.

## Medium

App paths are relative to `apps/native/EchoPaw/` unless shown in full.

### M1. No verified build since `7a64353`, and the CI failure was not reported

- **Where:** `.github/workflows/ci.yml:88` (`needs: [native, docs]` gates the build artifact)
- **What breaks:** Only one arm64 artifact exists: `echopaw-arm64-test-build-7a64353` (Dec 1, 19:42). The runs for `fc09430` through `fb87b34` were cancelled. `478f5c4` and `7641109` failed because no runner picked up the UI test job. A Mac mini test with that build lacks the title-bar, split navigation, inspector and sidebar-jump fixes, so the fixes will look broken.
- **Fix:** Re-run CI on HEAD. Confirm a green run and a fresh artifact before the rehearsal. Report the CI state after every push.
- **Lenses:** claims

### M2. CI cancels most main runs and gates nothing

- **Where:** `.github/workflows/ci.yml:14`
- **What breaks:** `cancel-in-progress: true` on `github.ref` means each push to main kills the run before it. Of 15 runs: 1 success, 9 cancelled, 5 failed. Each push starts two `macos-26` jobs that compete for scarce runners. There is no branch protection or ruleset, so a red main blocks nothing.
- **Fix:** Set `cancel-in-progress: ${{ github.event_name == 'pull_request' }}`. Run both test targets in one macOS job. Add a main ruleset that requires CI. Later: a tag release workflow, a docs deploy and Dependabot for actions.
- **Lenses:** claims

### M3. The OBS mascot panel disappears when EchoPaw is hidden

- **Where:** `Services/Capture/MascotWindow.swift:62`
- **What breaks:** The panel sets `hidesOnDeactivate = false` but never sets `canHide`, which defaults to true. Cmd-H, or Hide Others from OBS, orders the panel out, and the mascot vanishes on stream. The app still shows the window as visible.
- **Fix:** Add `panel.canHide = false` in `makePanel()`. Add a check that the panel stays visible after `NSApp.hide(nil)`.
- **Lenses:** swiftui

### M4. "Apply images" silently replaces the whole pack

- **Where:** `Services/Characters/CharacterPack.swift:139` (lines 138 to 142). Called from `Views/Character/CharacterView.swift:89`.
- **What breaks:** Swapping only Idle and Speaking rebuilds the pack with no blink frames, no outfits and no accessories, and renames it after the idle file. It overwrites the only saved copy, with no confirmation. "Use starter wolf" also has no way back to the import.
- **Fix:** Keep the blink frames, wardrobe and name when only the base poses change. If that is not possible, confirm first and say what will be lost. Add "Use imported character" to the Change character menu.
- **Lenses:** uiux, logic

### M5. Imported character art can never be deleted, and Reset brings it back

- **Where:** `apps/docs/src/content/docs/start/install.md:21`, `Core/PreviewSession.swift:157`, `Core/EchoPawReset.swift:31`
- **What breaks:** The art lives in `Application Support/<bundle id>/Characters/character.plist`. Nothing in the app deletes it. Reset clears `useSampleCharacter`, so a pack the user had switched away from becomes active again. The "Uninstall and remove data" guide, which the privacy draft points to, never mentions this file.
- **Fix:** Add a "Remove imported character" action. Have Reset write `useSampleCharacter = true` after clearing preferences. Document the real folder path in `install.md` and the privacy draft. Drop the reference to the "Logs & Privacy" screen, which does not exist yet.
- **Lenses:** brand-docs, appstore-privacy, logic

### M6. (P) Broadcaster sign-in sends an empty `scopes`, and any rejection reads as a bad Client ID

- **Where:** `Services/Connections/TwitchOAuth.swift:63` (also lines 14 and 133)
- **What breaks:** Twitch documents `scopes` as required. If Twitch rejects the empty list, line 133 turns any unmatched `/device` 4xx into "Enter the Client ID of a public Twitch application." The streamer re-pastes a valid ID and gets the same error every time. `twitch.md:11` already lists this as an open gate, but the user guide states identity-only sign-in as fact.
- **Fix:** Run the `twitch.md:11` gate against a live public client. Map only Twitch's invalid-client response to `.clientID`. Soften `connect/twitch-broadcaster.md:19` until the gate passes.
- **Lenses:** gap-2-provider-api-contracts

### M7. Character import errors are invisible when the inspector is hidden

- **Where:** `Views/Character/CharacterView.swift:102`
- **What breaks:** `characterError` is drawn only inside the inspector pane. With the inspector hidden, a failed "Import folder…" shows nothing and looks ignored. If the saved pack fails to load at launch, the app quietly falls back to the starter wolf.
- **Fix:** Show the error in the always-visible header. Show load failures on the Dashboard too.
- **Lenses:** uiux

### M8. PackGuard tests prove less than they appear to

- **Where:** `apps/native/EchoPawTests/CharacterImportTests.swift:140`, `Services/Characters/CharacterPack.swift:27-29, 178, 245`, `Services/Characters/CharacterWardrobe.swift:84, 88, 106`
- **What breaks:** The oversized-pose test still passes with the 2048 px guard deleted, because a 16 px idle makes it fail on canvas mismatch instead. All 8 throw checks accept any error. Nothing tests the per-file or per-pack byte caps, the pixel budget, the manifest version, the outfit and prop counts, scale and rotation ranges, FIFOs or a symlinked `art/`. AGENTS.md calls PackGuard mandatory.
- **Fix:** Make `PackError` Equatable and assert exact cases. Make idle 2049 px as well. Add the hostile fixtures listed in `docs/architecture/character-packs.md:71`.
- **Lenses:** tests, security-packguard

### M9. "Preview blink" flickers between enabled and disabled while the mascot talks

- **Where:** `Core/PreviewSession.swift:69`
- **What breaks:** A pack with `blinking.png` but no `talking-blinking.png` disables the control on every syllable. Clicking it, or pressing Shift-Cmd-B as the docs suggest, works about half the time.
- **Fix:** Base the enabled state on `hasBlinkFrames && !isStopped`. Fall back to the open-eye frame, as auto-blink already does.
- **Lenses:** swiftui

### M10. The Xcode header template writes a US date that the CI check rejects

- **Where:** `apps/native/EchoPaw.xcodeproj/xcshareddata/IDETemplateMacros.plist:10`, `scripts/check-swift-headers.ts:18`
- **What breaks:** `___DATE___` expands to `12/1/26` on an en_US Mac. The check needs `YYYY-MM-DD`, so every new Swift file made in Xcode fails CI. AGENTS.md says the template "supplies the header fields". WolfWave's AGENTS.md warns about this; the copy in EchoPaw does not.
- **Fix:** Add WolfWave's "rewrite the date to ISO" note to AGENTS.md, CONTRIBUTING.md and `apps/native/README.md`. Or add a `--fix` mode to the checker that writes the git add date.
- **Lenses:** xcode-project, standards-spec, claims, brand-docs

### M11. The required design-system doc describes the layout that was removed

- **Where:** `docs/product/design-system.md:76`
- **What breaks:** It still says "Character uses SwiftUI's trailing inspector". `51d26ac` removed `.inspector`, and CharacterView now uses a fixed-width HStack pane. The AppKit sidebar workaround is not documented anywhere. An agent following the doc, as AGENTS.md requires, would bring back the title-bar clipping and sidebar jump.
- **Fix:** Rewrite line 76 to match HEAD: the fixed-width pane, NavigationSplitView with the `.useConstraints` workaround, and why each was chosen. Date the entry.
- **Lenses:** claims, swiftui

## Low and nits

App paths are relative to `apps/native/EchoPaw/`. Docs paths shortened from `apps/docs/src/content/docs/` to `docs-site/`.

| ID | Sev | Issue | Where | Fix | Lenses |
| --- | --- | --- | --- | --- | --- |
| L1 | Low | Pack import, decode and plist write run on the main thread. A slow or iCloud folder freezes the UI, Emergency stop and the OBS panel. | `Services/Characters/CharacterPack.swift:14` | Move I/O and decode off the main actor | concurrency, security-packguard, logic |
| L2 | Low | The toolbar Emergency stop becomes Resume in place, so a double-click undoes the stop | `Views/Dashboard/DashboardView.swift:74` | Make it stop-only; put Resume elsewhere | standards-spec, uiux |
| L3 | Low | Cancelling a Twitch refresh mid-request loses the rotated token. The test stub hides this. | `Services/Connections/TwitchOAuth.swift:60` | Run refresh and write in an unstructured Task; make the stub honor cancellation | concurrency, security-creds, logic |
| L4 | Low | A refreshed Twitch pair is dropped if the Keychain write fails, so the next check signs out | `Services/Connections/TwitchConnections.swift:168` | Keep the pair in memory and retry the write | logic |
| L5 | Low | Disconnect, invalid-grant, duplicate and cancelled sign-ins leave Twitch grants live | `Services/Connections/TwitchConnections.swift:132` | Best-effort revoke before discarding tokens | security-creds, logic |
| L6 | Low | Twitch errors map by status for every endpoint. A 429 says "polling interval"; a refresh 401 omits "sign in again". | `Services/Connections/TwitchOAuth.swift:118` | Map by endpoint | logic, gap-2 |
| L7 | Low (P) | A Confidential Twitch app works for about 4 hours, then retries every 60 s with "check your connection" | `Services/Connections/TwitchOAuth.swift:81` | Test a refresh right after sign-in; show a "not a Public app" error | gap-2 |
| L8 | Low | The bot role requests `user:read:chat`, but nothing reads chat | `Services/Connections/TwitchOAuth.swift:14` | Request no scopes until a chat feature ships | appstore-privacy |
| L9 | Low | Changes to the System Default output are not observed, so a clip plays on through a newly selected device | `Services/Audio/PreviewAudio.swift:144` | Add a default-output listener, stop on change, revalidate on wake | gap-1 |
| L10 | Low (P) | Mic "System Default" is bound once and never named. On the audit Mac it was a loopback device. | `Services/Microphone/LocalMicrophone.swift:245` | Show the device name, warn on loopback, add a default-input listener | gap-1 |
| L11 | Low | The mic is not turned off on system sleep, which `microphone.md:17` requires | `Services/Microphone/LocalMicrophone.swift:261` | Observe `willSleepNotification` and call `mic.stop()` | standards-spec |
| L12 | Low | At volume 0 the mascot still lip-flaps, because the meter reads before gain | `Services/Audio/PreviewAudio.swift:133` | Treat volume 0 as silent | gap-1 |
| L13 | Low | Onboarding's "Choose audio output" button can never appear | `Views/Onboarding/OnboardingView.swift:262` | Check availability before `lastError` | gap-1 |
| L14 | Low | A disconnected output loses its name, has 4 different labels, and has no "Use System Default" action | `Views/Settings/PreferencesView.swift:107` | Persist the name, use one label, add the actions | duplicates, gap-1 |
| L15 | Low | Any device event clears unrelated playback errors on an explicit route | `Services/Audio/PreviewAudio.swift:153` | Clear only route errors | gap-1 |
| L16 | Low | The route readback check can never fail, so its message never shows | `Services/Audio/PreviewAudio.swift:83` | Resolve the UID through CoreAudio first | gap-1 |
| L17 | Low (P) | Releasing Talk cancels recognition and may cut off the last words | `Services/Microphone/LocalMicrophone.swift:100` | Call `endAudio()` and briefly wait for the final result | concurrency |
| L18 | Low (P) | Escape or Cmd-W closes the borderless OBS panel after it is dragged | `Services/Capture/MascotWindow.swift:83` | Do not close on `cancelOperation` | uiux |
| L19 | Low | Denied mic or speech access has no link to System Settings | `Views/Settings/MicrophonePreferences.swift:77` | Add an "Open Privacy & Security" deep link | uiux |
| L20 | Low (P) | The Dashboard says "Offline rehearsal" while the OBS panel is open | `Views/Dashboard/DashboardView.swift:168` | Change the label when the panel is visible | uiux |
| L21 | Low | Two-PNG import errors name `idle.png` and `talking.png`, not the user's files | `Services/Characters/CharacterPack.swift:339` | Use the chosen file name or the role label | uiux |
| L22 | Low | Apply images, Start listening and Connect are disabled with no reason given | `Views/Character/CharacterView.swift:94` | Add one line of reason text beside each | uiux |
| L23 | Low | Secondary status text measures 3.95:1 in light mode, below 4.5:1 | `Views/Dashboard/DashboardView.swift:170` | Use `.primary` for status text | uiux |
| L24 | Low | The audio output row's accessible name does not match its visible text (Voice Control) | `Views/Dashboard/DashboardView.swift:289` | Make the label "Audio output" | uiux |
| L25 | Low | Stop and output loss are announced only while the Dashboard is open | `Views/Dashboard/DashboardView.swift:93` | Announce from PreviewSession | uiux |
| L26 | Low (P) | Onboarding reopens every time the Dashboard window reopens | `Views/Onboarding/OnboardingView.swift:290` | Offer it once per launch | uiux |
| L27 | Low | Help > Onboarding only refocuses the finished screen | `Views/Onboarding/OnboardingView.swift:240` | Reset `completion` on reopen | swiftui |
| L28 | Low | Auto-blink follows the Dashboard window, not the previews actually shown | `Views/Dashboard/DashboardView.swift:91` | Count visible PreviewSurfaces | swiftui |
| L29 | Low | The App body reads speech-rate state, so the workspace re-renders on every mouth flap | `EchoPawApp.swift:125` | Move menu items into small views; make `resetApp` stable | swiftui |
| L30 | Low (P) | The sidebar toggle walks private AppKit views and never updates `columns` | `Views/Dashboard/DashboardView.swift:110` | Sync `columns` after toggling; assert the label in the UI test | swiftui, standards-spec |
| L31 | Low | 16-bit PNGs decode to twice the 64 MiB working-art target | `Services/Characters/CharacterPack.swift:248` | Budget bytes by bit depth; add a 16-bit fixture | security-packguard |
| L32 | Low (P) | The legacy Keychain updates existing items in place and keeps their ACL | `Services/Connections/ProviderKeys.swift:68` | Delete then add; move to the data protection keychain once team-signed | security-creds |
| L33 | Low (P) | The key check maps by status only, so IP-allowlist and region errors get wrong advice | `Services/Connections/ProviderKeyVerification.swift:64` | Read a bounded error body; broaden the copy | gap-2 |
| L34 | Low (P) | Brain rehearsal caps (Sol 128, Gemini 16) leave no room for reasoning: billed, then fails. DEBUG only. | `Services/Connections/BrainRehearsal.swift:137` | Raise the caps to 1024 and 256 | gap-2 |
| L35 | Low | Wake-phrase code is unreachable, uses a 3 s cooldown against a 15 s spec, and the permission prompt advertises it | `Services/Microphone/LocalMicrophone.swift:61` | Remove it until its milestone; change the purpose string | standards-spec, duplicates, appstore-privacy |
| L36 | Low | Release shows Brain provider and model pickers that nothing uses | `Views/Settings/ProviderPreferences.swift:57` | Hide them or label them as coming in Store builds | appstore-privacy |
| L37 | Low | There is no in-app privacy policy link | `EchoPawApp.swift:108` | Add Help > Privacy Policy | appstore-privacy |
| L38 | Low | The privacy page claims keyword detection and viewer memory, and has no contact or retention section | `docs-site/reference/privacy.md:5` | Tag planned rows; list stores and how to delete them | brand-docs, appstore-privacy |
| L39 | Low (P) | GPL contributions without a CLA could block the planned Mac App Store edition | `CONTRIBUTING.md:10` | Add a CLA before accepting outside PRs | appstore-privacy |
| L40 | Low | Tests poll with sleeps in 8 copies. MicrophoneTests has no deadline and can hang CI for 25 min. | `apps/native/EchoPawTests/MicrophoneTests.swift:32` | One shared `waitUntil` plus `.timeLimit` | concurrency, tests, duplicates |
| L41 | Low | UI-test isolation is opt-in per test. A missing env var hits your real Keychain. | `apps/native/EchoPawUITests/WorkspaceTests.swift:16` | One launch helper; fail closed in DEBUG | tests, duplicates |
| L42 | Low | Test runs leave 81 plists in `~/Library/Preferences` and share the real Debug window frame | `apps/native/EchoPawUITests/WorkspaceTests.swift:13` | Remove domains in teardown; reset frames | tests, xcode-project |
| L43 | Low | The reset test writes to the real login Keychain and skips cleanup on failure | `apps/native/EchoPawTests/EchoPawResetTests.swift:20` | Clean up in `defer`; use an in-memory store | tests |
| L44 | Low | The credential URLSession is built 3 ways, Twitch's lacks the hardening, and redirect blocking is untested | `Services/Connections/ProviderKeyVerification.swift:19` | One factory; add URLProtocol tests | tests, duplicates |
| L45 | Low | Status tests assert only the error type, so wrong mappings pass | `apps/native/EchoPawTests/ProviderKeysTests.swift:158` | Assert exact cases | tests |
| L46 | Low | Twitch revalidation ignores the injected clock, and several safety branches are untested | `Services/Connections/TwitchConnections.swift:253` | Inject the clock; add bad-URL tests | tests |
| L47 | Low (P) | UI tests use fixed coordinates, `NSScreen.main` and long typing | `apps/native/EchoPawUITests/WorkspaceTests.swift:25` | Use element-relative drags; pin the language | tests |
| L48 | Low (P) | The slow-test fix was never timed, and the fallback still types a path | `apps/native/EchoPawUITests/WorkspaceTests.swift:340` | Run it on HEAD and time it | claims |
| L49 | Low | Hardened runtime and the mic entitlement apply only to Release, and CI never checks them | `apps/native/EchoPaw.xcodeproj/project.pbxproj:303` | Assert entitlements and the runtime flag in CI | xcode-project, security-packguard |
| L50 | Low | The default scheme and the README command run all 10 UI tests, which take over the mouse | `apps/native/EchoPaw.xcodeproj/xcshareddata/xcschemes/EchoPaw.xcscheme:15` | Add a test plan or `-only-testing:EchoPawTests` | xcode-project |
| L51 | Low (P) | CI pins Xcode 26.6, local is 27.2, and no doc names a minimum version | `.github/workflows/ci.yml:60` | Align the versions and document them | xcode-project, brand-docs |
| L52 | Low | The ad hoc test build has no Gatekeeper or permission-reset instructions | `.github/workflows/ci.yml:104` | Document "Open Anyway" | xcode-project |
| L53 | Low (P) | Product > Profile builds hardened Release, so Allocations may not attach | `apps/native/EchoPaw.xcodeproj/project.pbxproj:301` | Add a Profile config | xcode-project |
| L54 | Low (P) | The "EchoPaw Dev" name is invisible on macOS | `apps/native/EchoPaw.xcodeproj/project.pbxproj:285` | Set the Debug `PRODUCT_NAME` | xcode-project |
| L55 | Low | `decisions.md` and AGENTS.md still say planning, one test target and no providers | `docs/product/decisions.md:16` | Record the Nov 20 reorder and the Nov 22 Mac App Store decision | standards-spec, appstore-privacy |
| L56 | Low | The pack docs leave out the pack-wide pixel and byte budgets and the ID and filename rules | `docs-site/character/import.md:11` | Document the limits with a sizing example | brand-docs |
| L57 | Low | The docs never say the OBS panel is a fixed 512 pt square | `docs-site/character/images.md:5` | State the size and fit | brand-docs |
| L58 | Low | Four docs list four different first sets of Stream Deck actions | `docs-site/stream/stream-deck.md:11` | Align them to the live co-host plan | brand-docs |
| L59 | Low | Troubleshooting sends push-to-talk to the keyword page and names a meter that does not exist | `docs-site/reference/troubleshooting.md:12` | Fix the link and the wording | brand-docs |
| L60 | Low | The homepage preview shows removed pages | `apps/docs/src/components/DashboardPreview.astro:7` | Update it or mark it superseded | brand-docs |
| L61 | Low | Names are mixed: rehearsal and preview; docs say "Quick Start", the app says "Get started" | `docs-site/start/install.md:14` | Pick one term for each | brand-docs, uiux |
| L62 | Low | The revocation guide leaves out Gemini | `docs-site/start/advanced-setup.md:34` | Add Google AI Studio | brand-docs |
| L63 | Low | The native README commands work only from the repo root | `apps/native/README.md:8` | Add "From the repository root" | brand-docs |
| L64 | Low | Unused color and status tokens are still required by the generator | `design-system/scripts/native-tokens.ts:16` | Keep one status palette | duplicates, standards-spec |
| L65 | Low | The cost calculator defaults are copied 3 times, and the check tests its own copy | `apps/docs/scripts/check-links.ts:4` | Export the defaults once | duplicates |
| L66 | Low | Wardrobe limits are written twice | `Services/Characters/CharacterPack.swift:197` | Use shared constants | duplicates |
| L67 | Low | Swatch hex labels are hard-coded | `apps/docs/src/components/DesignSystemExamples.astro:3` | Derive them from `tokens.css` | duplicates |
| L68 | Low | The default Brain models are defined twice | `Views/Settings/ProviderPreferences.swift:15` | Use `defaultModel` | duplicates |
| N1 | Nit | Recent activity rows use the offset as their ID | `Views/Dashboard/DashboardView.swift:201` | Use an Identifiable event | swiftui |
| N2 | Nit | There is no String Catalog, and a rawValue serves as both UI text and the Keychain account | `Views/Settings/TwitchPreferences.swift:125` | Separate `displayName` | swiftui |
| N3 | Nit | Views build `Binding(get:set:)` in their bodies, and one `@Binding` is only read | `Views/Character/CharacterView.swift:110` | Use bindable projections | swiftui |
| N4 | Nit | `OutputDevice` is not Equatable | `Services/Audio/PreviewAudio.swift:16` | Add Equatable | swiftui |
| N5 | Nit | View files hold unrelated types | `Views/Shared/PreviewSurface.swift:12` | One type per file | swiftui |
| N6 | Nit | Tests use negated `#expect`, a `test` prefix and loops | `apps/native/EchoPawTests/PreviewSessionTests.swift:63` | Follow Swift Testing style | tests |
| N7 | Nit | The pack name cap counts graphemes only, so stacked combining marks get through | `Services/Characters/CharacterPack.swift:231` | Also cap scalars | security-packguard |
| N9 | Nit | The header checker uses the newest add date and accepts any year | `scripts/check-swift-headers.ts:20` | Use the oldest add date | standards-spec |
| N10 | Nit | There are two `tokens.css` parsers | `scripts/sync-icon-logo.ts:24` | Share one helper | duplicates |
| N11 | Nit | Session predicates are re-derived in 4 views | `EchoPawApp.swift:114` | Add `canToggleCapture` | duplicates |
| N12 | Nit | Test fakes and suite setup are repeated | `apps/native/EchoPawTests/ProviderKeysTests.swift:189` | Add `TestSupport.swift` | duplicates |
| N13 | Nit | Some API surface is unused | `Services/Capture/MascotWindow.swift:21` | Delete it | duplicates |
| N14 | Nit | Dead-code stripping is off | `apps/native/EchoPaw.xcodeproj/project.pbxproj:161` | Set `DEAD_CODE_STRIPPING` | xcode-project |
| N15 | Nit | Compilation caching and eager linking are off | `apps/native/EchoPaw.xcodeproj/project.pbxproj:246` | Optional; benchmark first | xcode-project |
| N16 | Nit | The README is off the house format | `README.md:1` | Apply mrdw-readme | brand-docs |
| N17 | Nit | Design-system examples and the screenshot are stale | `apps/docs/src/components/DesignSystemExamples.astro:34` | Update the label; retake the screenshot | brand-docs |
| N18 | Nit (P) | Welcome statuses "Working" and "Coming" are unclear | `Views/Onboarding/OnboardingView.swift:16` | Plainer status text | uiux |
| N19 | Nit | The -16 dBFS threshold comment describes the deleted tone | `Services/Audio/PreviewAudio.swift:132` | Update the comment | gap-1 |
| N20 | Nit | The Gemini guide does not say what the key check leaves unproven | `docs-site/connect/gemini.md:8` | Add one sentence | gap-2 |

## Disputed findings

None. No finding was left disputed. The second reviewer refuted 8 findings, and the appendix lists the 6 this copy shows.

Lower confidence instead: 18 items shown here are marked (P). Their code paths are real, but the impact needs a live run, hardware or a real account to confirm. The most important is **M6**, the Twitch empty-scope gate.

## Progress claims

The claims lens compared stated progress with the repo and GitHub runs. The gaps were CI never finishing the December 1 UI fixes (M1), runs cancelling each other (M2), a header template that wrote dates the check rejects (M10) and a stale design-system doc (M11). The platform targets, window limits, test counts, header and token checks, and GitHub secret scanning matched their descriptions.

## Coverage and skills used

All lenses were read-only. Nothing was built, launched or run as a UI test. The docs site was not rebuilt.

| Lens | Skills loaded | Notes |
| --- | --- | --- |
| swiftui | swiftui-pro, swiftui-expert-skill | All views read in full. Invalidation counts not measured. |
| concurrency | swift-concurrency-pro | URLSession cancellation proven with a scratch harness. Decode cost measured. |
| tests | swift-testing-pro, swift-testing-expert | All 9 test files read. Tests not run. |
| security-creds | security-audit | No secrets in git. No live Twitch check. |
| security-packguard | security-audit | Import hardening strong. 16-bit decode probed. |
| logic | code-review | All Services read. No reachable crashes found. |
| standards-spec | code-review | Header, token and icon checks pass. Docs build not run. |
| duplicates | audit-duplicates | Token and asset usage grepped. |
| xcode-project | xcode-project-analyzer, spm-build-analysis | No Swift packages, so spm-build-analysis had nothing to check. |
| appstore-privacy | app-store-review-audit, gdpr-compliance | A privacy manifest is not required on macOS. |
| brand-docs | mrdw-brand-guidelines, mrdw-readme | Contrast and cost math recomputed and correct. |
| uiux | uiux-review | Contrast measured from a screenshot. VoiceOver not run. |
| claims | none | Stated progress compared with the repo and GitHub runs. |
| gap-1 audio routing | code-review, swift-concurrency-pro | Silent probes at volume 0. Mid-playback device removal not tested. |
| gap-2 provider APIs | code-review, security-audit | Primary docs fetched 2026-12-02. No paid or live account calls. |

**Skills that failed to load:** none.

**Not checked anywhere:** a full `xcodebuild`, UI tests on HEAD, `bun run check` and `bun run build` (the baseline logs are pending), OBS or Mac mini hardware, live Twitch and provider accounts, VoiceOver and Voice Control.

## Appendix: refuted (8, 6 shown)

- **concurrency-4:** SecItem calls are in one actor, so at most one thread waits on securityd. No deadlock.
- **concurrency-7:** InputWorker's queue confinement is correct at every entry point. The skill says not to flag GCD used for framework interop.
- **standards-spec-7:** The sample greeting popover needs no key and is not DEBUG-only, which matches the personality page.
- **appstore-privacy-1:** The Release config is the Developer ID DMG build. A sandboxed Store config is already planned as gate 2.
- **brand-docs-13:** No earlier official logo existed, and `decisions.md:27` already keeps the icon open for approval.
- **claims-5:** The bundled Twitch client ID is a tracked deferral (`next-steps.md:46`), not a dropped request.
