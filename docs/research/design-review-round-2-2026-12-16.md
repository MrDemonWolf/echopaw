# EchoPaw design review, round 2, 2026-12-16

Status: Approved by the owner on December 16, 2026 with every recommendation; wave 1 built in fc56022 to 43c2c45; wave 2 built in c0b51b4 to 000b9fc: B1 as a running experiment (step 1, narrowed to filled accent controls), B7, B9, the shared `NoticeLabel` in B18, B20, A20, C2, C9 and C12. B1 step 2 followed the CI tour sample: the Quick Start accent, the bordered prominent style on default buttons for macOS 15, and a tour pixel check. CI run 49925681806 (2026-12-16) measured step 2 on macOS 26 and 15. Remaining: B21, which needs OBS hardware. A13, the Twitch half of A10 and the client ID link in B12 no longer apply. The owner calls are in [decisions](../product/decisions.md).

Owner answers, December 16, 2026: C14, the banner button is Resume. C15, yes: the local character with its mouth following the microphone is usable on a real stream now, and live arming gates only Twitch chat and AI replies. A copy pass makes both renames, so wave 1 leaves the rehearsal and Resume preview strings as they were.

Where waves 1 and 2 differ from the proposals:

- A15: the Output page's Mascot window row also gives a short reason while it is dimmed.
- A19 and B6: "Hear your character" and "Move my character's mouth when I speak" replace the proposed mascot wording, under the character-neutral copy rule.
- B3: the Sensitivity slider has no tick marks and rounds to whole decibels. There is no hold slider, per C10.
- B5: the panel also drops its `performClose` override, because Escape still closed it through that path.
- B2: a part that comes back on keeps its place in the still-off row with a check mark until the row closes, so a fast double click cannot press the next button. Only listening that moves the mouth takes Microphone off the list, not a Talk turn.
- B2 and B6, final check on December 16, 2026: the still-off row takes the stopped banner's place, and on Character with the inspector shown its Show mascot window sat under Resume, so a double click on Resume reopened the mascot window. Quick Start's fix slot turned Resume into Unmute speech the same way. Every control that turns something back on now ignores the second click of a double click (`DoubleClickGuard`). The minimum size screenshot tour double-clicks Resume on Character and checks that the second click lands on Show mascot window. The UI tests also double-click Resume on Character at the default size and in Quick Start, where the second click lands beside the new buttons (headless render, December 16, 2026), so those only check that Resume acts once. Bordered SwiftUI buttons are covered by the tour alone, and the unit tests press only Dismiss, an AppKit control.
- B2, review of the guard on December 16, 2026: a third or later fast click may still turn something off, so mashing after a mistaken click ends off. A click made before the last guarded change ran is ignored however late it arrives. That covered a stall before the first press only: the final check on December 16, 2026 found that when the main thread stalled after the first press, the second click, made after the press but handled late, looked old enough to be a leftover and pressed what took Resume's place. The guard now judges a repeat click by when the app began handling it, noted by an event monitor, so a live second click is ignored however late it arrives. A mouse up that an AppKit button takes in its own tracking loop gets no note, and then the guard treats the click as live. Microphone also lists inputs off the main thread now, which a probe measured at up to 2.3 seconds on the first listing. Navigation buttons were thought safe, but at the minimum window with speech muted, a probe put Try Talk's center inside Hold to Talk on Microphone, so Hold to Talk and Try Talk use the guard too. The Window, Character and Session menu toggles ignore key repeat. The Dashboard Playback status reserves its longest text, because at the minimum window the control row moved 24 points whenever the status changed.
- A20, in part: the browser Dashboard demo and the Interface preview page were brought in line with the app early, in wave 1. The page stays under Start here, because the home page, the Start here list and the design system examples link to it. The A20 screenshot, its alt text and the OpenAI permission label remain for wave 2.
- B6: on Microphone the shared reason row hides while stopped, because the A2 row already names the stop. On Character it hides while the still-off row offers Unmute speech. The Play sample line help names blockers in the Playback status order.
- B11: the Character menu keeps the proposed "Auto-blink". The copy pass decides whether Title Case makes it "Auto-Blink".
- B13: a dropped folder replaces the saved imported character without a question, as Import Character Folder does. Whether folder import should confirm first is an open owner question.
- C1: three fixed chords (Control-Shift-Command-K, S or Period) instead of a key recorder. The final check on December 16, 2026 moved them off Control-Option-Command, which holds the default VoiceOver modifier and took VO-Command-K, VO-Command-S and the Increase contrast shortcut. Not measured yet: a press without Accessibility access, over a full-screen app, or on macOS 15.
- C4: the Dashboard state line is status only, and each control appears once on the page. The still-off row repeats its buttons on purpose. Every Start listening control shares one rule, which also respects a denied microphone.
- C11: the proposed name is Mouth movement. Microphone, the Playback status and the docs use it, and the copy pass settles it.
- The UI suite stays at 15 tests for the CI time budget, so the Output row check runs inside the resume test. The headless snapshot set has 68 PNGs.
- B1, wave 2: only step 1 is built. The first try put `.tint(Color(nsColor: .controlAccentColor))` on the workspace root (b7f852b), and a headless render on macOS 27.0.1 (2026-12-16) drew every bordered button and popup label in Blue 600 on a pale tinted fill: 4.46:1 in light and 3.37:1 in dark, under 4.5:1. The owner narrowed it the same day: one `filledAccent()` modifier tints only the filled accent controls, Play sample line, Apply images, and the default buttons in Quick Start and the API key sheet. Quick Start's default buttons and the gallery's Play sample line get it now rather than after the sample. The same render (2026-12-16) put bordered buttons back at 13.02:1 and 9.90:1, and the default-size workspace pages match the render from before the experiment, apart from the C12 row. A probe tint showed it reaches only Play sample line and the Quick Start default buttons in the 68 shots, and that a window drawn inactive turns them grey with no tinted label. The three Quick Start `Color.accentColor` uses stay as they are, because a tint does not reach them. Sample the next CI tour at Play sample line (190, 584), and check that the bordered buttons and Emergency stop stay untinted.
- B1, step 2: CI run 49902097891 (macOS 26, 2026-12-16) settled the sample. Wave 1 moved Play sample line off the planned point (190, 584), so the sample is at (215, 560): 17,120,184 in light and dark. Get started and Apply images drew the same, and the bordered buttons and Emergency stop stayed untinted. The Quick Start step capsules and welcome symbols still drew 0,122,255. The macOS 15 job in run 49915356605 (2026-12-16) drew Play sample line as a gradient from 40,117,186 to 20,104,178, but Get started from 41,145,255 to 2,123,255: on macOS 15, a default button in the automatic style ignores the tint. The same run drew the sidebar selection at 0,100,225, where macOS 26 draws 1,98,158. So `filledAccent()` now sets the bordered prominent style too, and the three Quick Start `Color.accentColor` uses take a shared `Color.controlAccent`. The fallback was not needed. A headless render on macOS 27.0.1 (2026-12-16) matches the wave 2 render pixel for pixel in 64 of 68 shots, Quick Start included, because locally both colors are already Blue 600. The other four are Microphone, which changed with the machine's microphone and speech permission. CI run 49925681806 (2026-12-16) measured step 2 and passed the new tour checks, which look for Blue 600 and against system blue on Play sample line, Get started and the step capsules, in light and dark on macOS 26 and in light in the macOS 15 job. The capsules drew 17,120,184 on both systems, the welcome symbols drew Blue 600, and the welcome screen had no pixel near 0,122,255. On macOS 15, Get started now runs from 48,122,188 to 10,98,176. Play sample line is unchanged on both systems and Apply images is unchanged on macOS 26, the only job that draws it. The other macOS 26 shots match run 49902097891 apart from the Twitch deadline time, the mascot's animation frame and the sidebar backdrop. The finish check marks are reasoned only, because the tour skips setup.
- B7, wave 2: the key removal error and the Debug rehearsal failure show but are not announced. Already silent, and still silent: a character error that repeats its text, Twitch retries every 60 seconds that fail the same way, and what already shows at launch. That a stop with the workspace window closed was silent before is reasoned from the view's lifetime, not measured with the observer.
- B9, wave 2: Resume does not fade. The still-off row takes the banner's place at once, so the double click on Resume meets the layout wave 1 tested. Notices move on Dashboard, Character and Quick Start; notices in the settings forms still appear at once. The sidebar slide stays for later. CI has Reduce Motion on, so the motion is unmeasured, and the design system checklist holds the hand checks.
- B18, wave 2: callout for every notice. Eight settings notices went from the default size to callout, and the Twitch deadline, now a row label, went from callout to the body size. The count of sites differs from the 5 and 7 above. The Apply images reason also draws as a note.
- B20, wave 2: the 690 ms did not reproduce: four 2048 x 2048 poses took 126 to 374 ms on macOS 27.0.1 (2026-12-16). Looks now draw off the main actor with a two-look cache, and the main actor waits 0.1 to 0.2 ms. The iCloud Drive import measurement and L1 were not started. A preview with `ENABLE_DEBUG_DYLIB = NO` was not rendered, because headless Xcode needed an approval; the previews compile into the Debug app. `StatusRow` is deleted. Each UI test also keeps one storage name, and each new app in a test empties that storage and forgets the window frames AppKit saved. The first run to reach the UI tests (CI run 49902097891, 2026-12-16) failed two tests on storage. Preferences named by a file path read back stale values after a relaunch, so Quick Start stayed on its first step, and a probe on macOS 27.0.1 (Xcode 27.3) showed the same; preferences now use a plain suite name. A window frame saved by one launch also opened the next at the minimum width. Once each test opened at the default width (CI run 49910714636, 2026-12-16), the resize test showed it had moved the window partly off the 1024-point runner screen before dragging its corner, and had passed only because an earlier test had already shrunk the window. It now moves the window only where it fits. On CI (run 49889525316, 2026-12-16), Swift 6.3.3 and 6.2 rejected a local `let draw = draw` in the look composer, because a closure above it already used the `draw` property. Swift 6.4.4 accepts it. The local is now `drawLook`. The official Swift 6.3.3 and 6.2.4 Docker images reproduced the error with the old line and compiled the renamed file (2026-12-16).
- C2, wave 2: the minimum is 740 points, and the Character inspector collapses by itself below a 680-point page. Showing it there hides the sidebar, so the window keeps its size. The toolbar now reads microphone stop, inspector button, then Emergency stop, so nothing slides into the place of a control that goes away. The minimum tour's `02-character-inspector-shown` is now `02-character-inspector-collapsed`, and its double click aims at Resume's leading fifth and lower quarter, where Show mascot window takes its place. Not measured: macOS 15, where showing the sidebar beside the inspector and the still-off row might widen the window once.
- B15, wave 2: a pose also holds from the keyboard, with Space on a focused thumbnail, and VoiceOver sees a "Show <pose> on the stage" switch. Both are reasoned, not probed. The switch's first form crashed the Swift 6.3.3 compiler in Xcode 26.6 (CI run 49878683756, 2026-12-16), in the line where its Binding took the main actor `show` function itself. The setter now wraps it in a closure, as every other Binding in the app does. The crash does not reproduce on the local Xcode 27.3. The next CI run (49889525316) logged no crash for the file, though that build stopped on another error.
- C9, wave 2: the job uses Xcode 26.3, the newest on the macos-15 image. The first run (CI run 49878683756, macOS 15.8.3, 2026-12-16) never reached the Swift code: actool crashed while it compiled `AppIcon.icon`, with IBPlatformToolFailureException from AssetCatalogAgent-AssetRuntime. A search result summary for Apple Developer Forums thread 799820 describes the same exception for a macOS app with an Icon Composer icon on CI; the thread itself was not read (2026-12-16). The job now builds without the icon, and the jobs on macOS 26 still compile it. The second run (49889525316) got past the asset step and stopped at the same look composer error as the native job. The third (49902097891) built the app and stopped in the unit tests, where Swift 6.2 found `*` ambiguous in a snapshot blend that mixed CGFloat and Double; the blend now uses Doubles only. The fourth (49910714636) passed the unit tests and stopped in the tour: macOS 15 listed the sidebar toggle twice, one button inside the other, with one identifier, so the tour now takes the first match for each toolbar button.
- A20, wave 2: the OpenAI permission is named List models, from OpenAI's permissions table (read 2026-12-16). The label in the OpenAI dashboard still needs a hand check. The new Dashboard screenshot predates the B1 tint.

Update, December 16, 2026: two owner calls landed after this review was written. The Twitch client ID now ships inside the app, as WolfWave does, so the Client ID field goes away; A13, the Twitch half of A10 and the client ID link in B12 no longer apply. A character-neutral copy pass also landed, so proposed strings below use "your character" and keep "starter wolf" for the built-in only.

Scope: main at `d2e5315`, after the first [design review](design-review-2026-12-16.md) shipped. Evidence is the 32 new tour screenshots from the hosted macOS 26 runner (1x, 1024 x 768 screen, default window 940 x 674, minimum 864 x 596), the Swift sources, the docs, and offscreen probes on macOS 27.0.1.

Method: six review lenses (HIG and native feel, accessibility, visual and brand, copy and structure, streamer workflow, SwiftUI code) produced findings. A second pass rechecked each one against the screenshots, the code and its own probes. Findings that only partly held are narrowed below. Duplicates across lenses are merged.

Not measured anywhere in this review: anything on macOS 15, a live VoiceOver or Voice Control run, Increase Contrast, OBS behavior, and the animated path (the CI runner has Reduce Motion on). Each proposal says what still needs a hand check.

Screenshot names are shortened: `01-dashboard` means `tour-<light|dark>-default-01-dashboard.png`. A `minimum-` prefix means the 864-point window. Code paths are under `apps/native/EchoPaw/` unless they start with `docs/`, `apps/docs/`, `design-system/` or `.github/`.

Nothing below weakens PackGuard, fail-closed behavior, explicit live arming, Emergency stop or decisions B1 to B6. Where a proposal touches a locked decision, it is a question in section C.

## Summary

- The design pass worked. Settings pages share one row shape, the toolbar grouping is right, the Twitch code is hidden, and the light stage is brand paper. The layout is close to top-tier.
- The biggest visible gap: the brand accent is only half applied. Switches, the slider and the sidebar selection are Blue 600. Play sample line, Apply images and all of Quick Start are still system blue (B1 below).
- The biggest streamer gaps are around Emergency stop and the microphone:
  - After a stop, five of seven pages go dim with no reason, and Resume does not say the mascot window and listening stay off (A1, B2).
  - The mouth-follows-mic gate has a fixed threshold with no meter, so with a quiet mic the character's mouth never moves (B3).
  - Emergency stop has no fast path while OBS or a game is in front (B4, C1).
- One open item from round 1 is solved: the narrow sidebar is a modifier-order bug (C3).
- 22 items can ship now, 21 are recommended, and 18 need an owner answer.

## A. Ship now

Small, low risk, no owner decision. One line each.

### After a stop or mute

| # | Where | Fix |
| --- | --- | --- |
| A1 | `Views/Dashboard/DashboardView.swift:94` | The disabled Emergency stop help says "Resume preview from the banner" on all seven pages, but only Dashboard and Character have a banner. Change to "Stopped. Resume from Dashboard, Character or Session > Resume Preview." Update UI tests that read this help. |
| A2 | `Views/Settings/MicrophonePreferences.swift:50, 57, 99` | While stopped, every control dims with no reason. Add one row: "Rehearsal stopped. Resume preview to use the microphone." |
| A3 | `Views/Dashboard/DashboardView.swift:350, 360` | The banner says only that speech stays muted. `resume()` also leaves the mascot window and listening off (`Core/PreviewSession.swift:547-564`). New body: "Sound, listening and the mascot window are off. They stay off until you turn each one back on." New help: "Restore controls. Nothing turns back on by itself." Retake both stopped shots, because the banner already wraps to three lines on `minimum-02-character-stopped`. |
| A4 | `Views/Dashboard/DashboardView.swift:350-352, 325-327` | Draw the banner body in primary. Draw the Playback status in primary when it reads Stopped, Muted or Output unavailable. Other secondary text stays the system label. |
| A5 | `Views/Character/CharacterView.swift:66-71` | Give the Character status line the same shape as Dashboard: label "Playback", value from `session.playbackLabel`. Keep the line in all states. It is the reason beside the dimmed buttons. |
| A6 | `Views/Dashboard/DashboardView.swift:340-357` | Make the banner a container and mark "Rehearsal stopped" as a heading so the Headings rotor lands on it. Probe result: AXGroup > AXHeading > AXStaticText. Check on CI that `session.stoppedBanner` still resolves to one element. |

### Accessibility

| # | Where | Fix |
| --- | --- | --- |
| A7 | `Views/Character/CharacterView.swift:155-161` | The Reduce Motion note is not read with the Auto-blink switch. Measured: the switch has the title "Auto-blink" and no help. Add the note as `.accessibilityHint`, keep the visible line, and fix the code comment. Reword to "Paused in this preview while Reduce Motion is on. The mascot window blinks whenever this is on." |
| A8 | `Views/Onboarding/OnboardingView.swift:119-121` | The Quick Start progress element reaches macOS as AXUnknown. Add `.accessibilityAddTraits(.isStaticText)`, the same fix as the Twitch code row. Update `EchoPawUITests/WorkspaceTests.swift:236, 239`, because the text may move from label to value. |
| A9 | `Views/Character/CharacterView.swift:93` | The name heading repeats itself as help ("Blue wolf", help "Blue wolf"). Remove the `.help` so Character matches Dashboard. |
| A10 | `Views/Dashboard/DashboardView.swift:393-395`, `Views/Settings/TwitchPreferences.swift:71` | Output row: name "Audio output", value the device, hint "Opens Output" (measured to work). Move `WorkspaceTests.swift:62` to an identifier. Drop the "Save Twitch client ID" override so the name matches the visible "Save client ID". |

### Layout and controls

| # | Where | Fix |
| --- | --- | --- |
| A11 | `Views/Dashboard/DashboardView.swift:311-318` | Try Talk... moves from x 460 to x 472 when the title becomes "Unmute speech". Reserve the width of the longer title. Keep the icons as they are. |
| A12 | `Views/Onboarding/OnboardingView.swift:71-74` | The app icon's art starts at x 31 and the title at x 24. Shift the icon about 6 points left. Check both appearances on the tour. |
| A13 | `Views/Settings/TwitchPreferences.swift:58-72` | Return does nothing in the Client ID field. Add `.onSubmit` that runs the same save under the same guard as the button. Leave the Reset sheet alone. |
| A14 | `Views/Settings/MicrophonePreferences.swift:108-118`, `Services/Microphone/LocalMicrophone.swift:79, 136, 145` | After a denial, the request button stays and the only help is a sentence. Show "Open Privacy & Security..." when a status is denied or restricted. Name the pane that is missing (Microphone or Speech Recognition). Keep the request button for the not-yet-asked state only. Check both settings URLs by hand on macOS 15 and 26. |
| A15 | `Views/Settings/PreferencesView.swift:25-31` | The Output page has "Use green screen" with no guidance. New footer: "In OBS, add Window Capture and choose EchoPaw Mascot. Turn on green screen only if OBS shows a solid background, then add a Chroma Key filter in OBS." Add a "Mascot window" row with Show or Hide mascot window on the right, using the Dashboard disabled rule. |

### Copy and docs

| # | Where | Fix |
| --- | --- | --- |
| A16 | `Services/Microphone/LocalMicrophone.swift:262-264`, `EchoPaw.xcodeproj/project.pbxproj:290, 311` | "The microphone output could not be opened." becomes "This microphone could not start. Reconnect it or choose another input." Drop "or wake phrase listening" from the speech usage string until that feature ships. |
| A17 | `Services/Characters/CharacterPack.swift:494`, `apps/docs/src/content/docs/start/five-minute-setup.mdx:16, 20`, `apps/docs/src/content/docs/character/import.md:15` | Say "starter wolf" everywhere. Error: "The starter wolf is missing from this build." Blue wolf stays the character's name. |
| A18 | `Views/Settings/ProviderPreferences.swift:66, 97`, `Views/Settings/TwitchPreferences.swift:137` | Say plainly that nothing is switched on, without promising a date. For example: "The Brain is the AI model that writes your character's replies. Replies are not available yet. Saving a key only checks that it works." and "EchoPaw does not read or send chat yet." |
| A19 | `Views/Onboarding/OnboardingView.swift:24-37, 209-219, 228, 234` | Make each step name equal its title ("Hear your mascot", "Check OBS"). Turn the OBS step into a numbered list that includes "turn off Show cursor" (OBS turns it on by default, OBS knowledge base fetched 2026-12-16). Lead with record, play, play back. Finish lines: "Sample line played" or "Sample line skipped", "Picture and sound confirmed in OBS" or "OBS check skipped". Update `WorkspaceTests.swift:236-239, 254, 276`, `docs/onboarding/setup.md` and step 1 of `apps/docs/src/content/docs/stream/obs.md`. |
| A20 | `docs/onboarding/screenshots/rehearsal-dashboard.png`, `apps/docs/src/content/docs/start/five-minute-setup.mdx:16, 26`, `apps/docs/src/content/docs/start/interface-preview.mdx`, `apps/docs/src/content/docs/connect/openai.md:6` | The only app screenshot in the docs shows the old sidebar names and the old stage. Replace it with the new Dashboard shot and fix the alt text. Say "mascot window" everywhere. Move Interface preview out of Start here or title it "Planned dashboard". Use one permission label for OpenAI in the app and the guide, after checking the OpenAI dashboard. |
| A21 | `Core/PreviewSession.swift:556, 607-610`, `Views/Dashboard/DashboardView.swift:248-263` | Recent activity has no times. Store a date with each entry and show a short time. Rename "Emergency stop" to "Emergency stop pressed". Change the button help to "Show the last five actions". Keep five entries, in memory only. |
| A22 | `Services/Characters/CharacterPack.swift:218-225, 333-345, 508` | A character made from loose PNGs is named after the Idle file, so the heading reads "idle". When the base name is a pose word, use the parent folder name unless it is generic (Downloads, Desktop, Documents), or else the existing "Imported character". Errors for picked files should name the pose and the picked file, not `talking.png`. Update the naming tests. |

## B. Recommended

Ranked by streamer impact.

### B1. Finish the brand accent (decision B3)

- What: add `.tint(Color(nsColor: .controlAccentColor))` on the workspace root, the Quick Start root and the DEBUG gallery. Replace the four `Color.accentColor` uses in `Views/Onboarding/OnboardingView.swift:110, 168, 226, 232` with the tint shape style. Fix `docs/product/design-system.md:24`, which says no `.tint` calls are needed.
- Why: the main button on Dashboard and Character is a different blue from the switch beside it. White on #007AFF measures 4.02:1. Blue 600 was picked because white on it measures 4.77:1.
- Evidence, sampled 2026-12-16:

  | Element | Screenshot | Colour |
  | --- | --- | --- |
  | Play sample line | `01-dashboard` (190, 584), light and dark | 0,122,255 |
  | Apply images | `minimum-02-character-images-pending` (740, 332) | 0,122,255 |
  | Quick Start capsule and Get started | `08-onboarding-welcome` | 0,122,255 |
  | Auto-blink switch | `02-character` (880, 457) | 17,116,178 |
  | Sidebar selection | `01-dashboard` | 1,98,158 light, 0,88,145 dark |

  The button blue is identical in light and dark, which looks like a fixed fallback. A probe showed `.tint` does not change what `Color.accentColor` resolves to, so the four Quick Start fills need their own change.
- Effort: S to M. Risk: low.
- Not proven: the cause on the runner, and the fix on macOS 26. Two probes on macOS 27.0.1 disagreed on what `controlAccentColor` returns. So do it as an experiment: tint the workspace root only, run the tour, sample (190, 584). If it reads near 17,120,184, apply the rest and add a tour pixel check. If not, try the fallback: tint with the asset colour only while the system accent is Multicolor. Do not hard-code Blue 600 as an unconditional tint, because that would override a person's own accent choice.

### B2. Tell the streamer what is still off after Resume

- What: keep the B2 banner as it is while stopped (with the A3 copy). After Resume, show a separate dismissible "Still off after the stop" row on Dashboard and Character. It lists only what is still off, each with its own button: Show mascot window, Unmute speech, Start listening. Post one VoiceOver announcement. Add a hint to reselect EchoPaw Mascot in OBS if the source stays empty.
- Why: after Resume, the preview looks the same whether or not the OBS window is open, and the mic button just vanishes from the toolbar. The streamer finds out from chat.
- Evidence: `Core/PreviewSession.swift:547-564`, `EchoPawApp.swift:81-84`, `minimum-01-dashboard-stopped`.
- Effort: S to M. Risk: low. Nothing restores itself.

### B3. Input meter and sensitivity for mouth-follows-mic

- What: on Microphone, add a coarse live input meter with a threshold marker and a Sensitivity slider that shows its dB value. Levels stay local, unlogged and never announced per tick. Add a fixture replay unit test that uses the same level type the app reads.
- Why: the mouth opens above -36 dB and closes at -43 dB, fixed (`Services/Microphone/LocalMicrophone.swift:369`). A streamer with a quiet mic sees a character whose mouth never moves and has nothing to diagnose it with. `docs/architecture/microphone.md:23, 25, 38` already asks for a meter and a sensitivity control.
- Evidence: the gate rule replayed on a 9.4 second synthetic speech clip. At the original level the mouth is open 85% of the time. At 26 dB quieter it never opens. `04-microphone` shows no meter.
- Limits: the replay used raw block level, and the app reads a smoothed level, so the flapping figures (5.8 changes a second at 20 dB quieter) are an upper bound. Not measured on a real mic.
- Effort: M. Risk: low to medium. The hold time is a separate owner question (C10).

### B4. A Dock menu as a second path to Emergency stop

- What: add an app delegate with `applicationDockMenu`: Emergency Stop (disabled while stopped), Show or Hide Mascot Window, Mute or Unmute Speech, Open EchoPaw. No Resume, which keeps B2.
- Why: Shift-Command-K needs EchoPaw in front. The menu bar extra is the only other path, and the HIG says "the system hides menu bar extras to make room for app menus" and "Avoid relying on the presence of menu bar extras". https://developer.apple.com/design/human-interface-guidelines/the-menu-bar (fetched 2026-12-16)
- Evidence: no `applicationDockMenu` anywhere in `apps/native` (grep, 2026-12-16). `EchoPawApp.swift:182-198`.
- Effort: S to M. Risk: low. It adds a path and removes none.
- Hand check first: that SwiftUI forwards the Dock menu call on macOS 15 and 26, and that a Dock click reopens the workspace when only the mascot window is showing. The Dock is hidden behind a full-screen game, so this is a second path, not a guarantee.

### B5. Stop Escape and Command-W from closing the mascot window

- What: set `becomesKeyOnlyIfNeeded = true` (or return false from `canBecomeKey`) and drop the `cancelOperation` override in `Services/Capture/MascotWindow.swift:113-127`. Add a unit test that Escape leaves the panel visible. Optional: a right-click menu with Hide Mascot Window and Use Green Screen.
- Why: clicking the mascot to drag it makes it key. A stray Escape then removes it from the stream.
- Evidence: offscreen probe on a copy of the panel, 2026-12-16. It becomes key and Escape closes it. A panel that cannot become key stays open and still reports movable by background. Open since audit item L18.
- Effort: S. Risk: low. The app's titles stay correct either way, because the close is reported.
- Hand check: dragging still works with OBS in front, and OBS does not capture the right-click menu.

### B6. Reasons and recovery beside dimmed controls

- What:
  - Pull Quick Start's `playbackHelp` (`Views/Onboarding/OnboardingView.swift:249-263`) into a shared view. Use it under the Character transport and on the Microphone Sample line row. Muted shows Unmute speech. A missing output shows Choose audio output. No second Resume on Character, because the banner has it.
  - Make the `TalkingButton` help name the cause when disabled (`Views/Shared/PreviewSurface.swift:99`).
  - Microphone reasons: "Turn on Move the mascot's mouth when I speak to start.", "Stop listening to change the input.", "Stop listening to use Talk."
- Why: `docs/product/design-system.md:38` says "Give a reason next to the disabled control". After Resume, speech stays muted and Play sample line on Microphone is dead with no Muted text anywhere on the page.
- Evidence: accessibility dumps of the real views, 2026-12-16. `Views/Settings/MicrophonePreferences.swift:21, 50, 57-58`, `Views/Character/CharacterView.swift:66-71, 209-215`.
- Effort: M. Risk: low.

### B7. Announce outcomes to VoiceOver

- What: one small announce helper. Announce, once per change: output loss (`audio.lastError`), blocking microphone messages, Twitch connected or needs attention, key check errors, and Resume. Post stop and resume from somewhere that outlives the workspace window. Give Stopped high priority.
- Why: the app has seven announcement sites. The listening cue is announced, but the result of a Talk turn, a lost output and a Twitch outcome are silent.
- Evidence: grep and an external announcement observer, 2026-12-16. A probe showed a high priority reaches macOS.
- Effort: M. Risk: low to medium (over-announcing).
- Not measured: whether a stop with the workspace window closed is silent today. Verify with the observer before claiming it. Transcript speech is C18.

### B8. Name the device that went missing

- What: save the display name with the device ID when a device is picked. Show "<name> (not connected)" in both pickers and the Dashboard row. One status phrase, "Output not connected". Error: "<name> is not connected. Reconnect it or choose another output." Same for the input.
- Why: the same state uses four strings ("Device unavailable", "Unavailable device", "Output unavailable", "Saved input"), and none can name the device.
- Evidence: `Services/Audio/PreviewAudio.swift:49, 63, 151`, `Views/Dashboard/DashboardView.swift:373`, `Views/Settings/PreferencesView.swift:114-119`, `Views/Settings/MicrophonePreferences.swift:45`.
- Effort: S. Risk: low. Two new preference keys, cleared by Reset.

### B9. Motion, step 1

- What: emit `EP.durationFast = 0.15` from `design-system/scripts/native-tokens.ts`. Add one Reduce Motion aware helper. Animate the inspector show and hide, the pending Apply row, notices and the Quick Start capsules. Add symbol replace on the play and stop, and mute, symbols. The stopped banner appears at once and may fade only on resume. Stop, mute and pose swaps stay instant.
- Why: the app has zero animations (grep, 2026-12-16), while `docs/product/design-system.md:15` asks for a 150 ms transition where movement explains a change. The stage top moves from y 126 to y 210 in one frame on a stop (`minimum-01-dashboard` against `minimum-01-dashboard-stopped`).
- Effort: S to M. Risk: low for this step.
- Limits: the CI runner has Reduce Motion on, so the tour cannot show or guard the animated path. Add a manual check to the design system checklist. The inspector slide needs a hands-on check that the window width does not jump.
- Later, as its own change: the sidebar slide. An AppKit probe showed `animator().isCollapsed` slides in about 0.2 seconds with the window width unchanged, but that was not inside the app's split view on macOS 26, and tests assert the width right after toggles.

### B10. Same header on Dashboard and Character

- What: give both pages the same top padding and header-to-stage spacing from one shared constant. Place the stopped banner with one padding rule. Left-align the transport on both.
- Why: the heading and stage top jump 22 points between the two pages most used (stage top y 126 on `01-dashboard`, y 104 on `02-character`).
- Effort: S. Risk: low.
- Limit: the goal is "the heading and stage top do not move". The mascot still changes size, because the pages differ on purpose. Whether Character gets a line above its title is C16.

### B11. Complete the menu bar

- What:
  - Character menu: Use Starter Wolf, Import Character Folder... (Command-O), then Mirror Horizontally and Auto-blink as checkmark items.
  - Session menu: Start Listening or Stop Listening.
  - Window menu: Use Green Screen.
  - View menu: one item per page, Command-1 to Command-7.
- Why: the menu bar can switch to the imported character but not back. Menu search and Full Keyboard Access cannot find import or listening. No shortcut switches pages.
- Evidence: `EchoPawApp.swift:120-158`, `Views/Character/CharacterView.swift:95-102`.
- Effort: M. The importer state is local to the Character view and must be lifted. Risk: low. Imports use the same PackGuard path. Use small command views that read the session. Title Case per B4.

### B12. Help menu that works, and links to the guides

- What: use `CommandGroup(replacing: .help)` with EchoPaw Help, Quick Start (same title, a test looks it up), Privacy Policy and Report an Issue. Add "How to get a client ID" in the Twitch application footer.
- Why: Command-? is the system default item with no help book, which AppKit answers with "Help isn't available". The app never links to its own guides.
- Evidence: menu probe on macOS 27.0.1, 2026-12-16: the default item stays with `CommandGroup(after: .help)`. The alert itself was not triggered. `EchoPawApp.swift:125-127`.
- Effort: S. Risk: low. Link targets are C13.

### B13. Drag and drop for character art

- What: accept one folder dropped on the Character stage and one PNG dropped on a pose row. A PNG only sets the pending pick. A folder goes through the same import and the same replace confirmation.
- Why: dragging out of Finder is the Mac gesture for this. `docs/architecture/character-packs.md:66` already says "Offer Choose folder and drag/drop of one folder."
- Evidence: no `onDrop` or `dropDestination` in `apps/native` (grep, 2026-12-16).
- Effort: M. Risk: low to medium. Reject anything that is not exactly one regular PNG or one folder. Add tests for multi-item, wrong-type and symlink drops, and a test that no drop reaches decode without PackGuard.

### B14. Practice the stop in Quick Start

- What: on the finish screen, add an optional "Practice the stop": a Try Emergency stop button that names Shift-Command-K, the real banner with Resume preview, and one line pointing to the menu bar item. Label it plainly: "This really stops sound, listening and the mascot window." Add a "Use your own art" link to Character.
- Why: `docs/product/handoff.md` item 2 names "menu bar controls, emergency stop and explicit resume". Quick Start mentions none of them. A first stop should not happen live.
- Effort: M. Risk: low. Keep the test that forbids microphone permission in Quick Start.

### B15. See each pose

- What: make each approved pose thumbnail a button that holds that pose on the stage while pressed. Pending picks keep the document icon.
- Why: the four 32-point thumbnails are near-identical. Crops differ by 1 to 4 pixels out of 1,156 on the 1x runner (`02-character`). A wrong blink frame only shows up on stream.
- Effort: S. Risk: low. Uses only poses PackGuard approved.

### B16. Show the mascot on the Microphone page

- What: add the compact 132 x 152 preview that Quick Start uses, beside the Listening section.
- Why: Start listening with mouth-follow and the Sample line row both animate a mascot the streamer cannot see unless the OBS window is open.
- Evidence: `04-microphone`, `Views/Settings/MicrophonePreferences.swift:49-58`.
- Effort: S to M. Risk: low. Whether Talk should move the mouth is C17.

### B17. Mic status in the menu bar extra

- What: add a disabled status line and Start Microphone Listening. Move Stop Microphone Listening out of the top slot so the menu stops shifting.
- Why: Emergency Stop is the sixth item, and the seventh while listening, because the stop-listening item is inserted at the top. The menu can stop listening but not start it.
- Evidence: `EchoPawApp.swift:186, 227-254`.
- Effort: S. Risk: low. Start stays disabled while stopped and when the mouth switch is off. Build with C4 if that is approved.

### B18. One warning label

- What: a `NoticeLabel` component for the 12 hand-built warning labels, with one font rule decided up front. Replace the string-match set in `Views/Settings/MicrophonePreferences.swift:31-37` with a message value that carries "is a note".
- Why: 5 sites use callout and 7 use the default size, mixed within the Twitch page (lines 73 and 128). Every new microphone message needs edits in two files.
- Effort: M. Risk: low. Visible text and identifiers stay.

### B19. Warn about art with no transparent background

- What: after PackGuard accepts and decodes a pack, sample the alpha along the Idle image border. If nearly all of it is opaque, show: "This art has no transparent background, so viewers will see a box around it. Export it again with a transparent background." Link to the images guide. Do not suggest green screen, which does not fix it.
- Why: `apps/docs/src/content/docs/character/images.md:13` says EchoPaw does not warn yet. The streamer finds out in OBS.
- Effort: M. Risk: low. Already listed under P2 in `docs/product/next-steps.md`. This only pulls it forward.

### B20. Smaller code items

- Compose looks off the main actor or cache them. Worst case measured locally: 690 ms to compose four 2048 x 2048 poses on each outfit or mirror toggle. Import at the PackGuard limits stalls under 1.5 seconds on local disk. Measure an import from an iCloud Drive folder with evicted files before doing the larger import refactor (audit item L1). Effort: M.
- Count visible preview surfaces instead of tying blinking to the workspace window (`Views/Dashboard/DashboardView.swift:121-122`, audit item L28). Today Preview Blink stays enabled on pages with no mascot, and the Quick Start mascot never blinks with the workspace closed. Effort: S.
- Add DEBUG preview fixtures (stopped, muted, missing output), `#Preview` blocks for the stage pages and the banner, and gallery sections for the design-pass components. Test one preview with the current `ENABLE_DEBUG_DYLIB = NO` first. Delete `StatusRow` or use it. Effort: M. No streamer-visible effect, but it shortens the next design pass.

### B21. Two measurements to run

- OBS 33, Stop and Resume three times: does the mascot source come back by itself? This is the unchecked P0 item in `docs/product/next-steps.md`. Known so far: the panel keeps one window ID and title through hide, close and reshow (offscreen probe, 2026-12-16). OBS does not list hidden windows by default.
- Is a covered mascot window still captured by OBS?

Write both dated results into `apps/docs/src/content/docs/stream/obs.md`. Then add a one-time Dashboard tip on first show: "The character on your desktop is the mascot window. Drag it anywhere." On laptops the panel still lands over the Dashboard (`09-obs-mascot`: 226 points of overlap on a 1512-point screen).

## C. Owner decisions

Recommendation first in each.

### C1. A background Emergency stop shortcut?

- Why ask: during a stream, OBS or a game is in front. `docs/architecture/native.md:68` and `docs/onboarding/screen-map.md:59` leave this as a separate spike.
- Options:
  1. Recommended: run the spike for one stop-only shortcut, off by default, set in General with a conflict message. It never resumes or unmutes.
  2. Same, but on by default.
  3. No shortcut. Rely on the menu bar extra and the Dock menu (B4).
- Known: a Carbon hotkey registered with status 0 and a duplicate returned -9878, so conflicts are detectable. Not proven: that it fires without Accessibility permission, and behavior under a full-screen game.

### C2. Lower the 864-point minimum width?

- Why ask: half of a 14-inch MacBook Pro default screen is 756 points, so EchoPaw cannot tile beside OBS. The minimum sits on the whole split view (`Views/Dashboard/DashboardView.swift:112-113`).
- Options:
  1. Recommended: one lower fixed minimum (about 740) and collapse the Character inspector automatically below a width threshold.
  2. A minimum that follows the visible panes. This resizes the window on toggles, which is the jump the sidebar workaround exists to prevent.
  3. Keep 864.
- Effort: M to L. Risk: medium. Touches the sidebar workaround, layout tests and the minimum-size shots.

### C3. Sidebar width: 176 as designed, or 144 as it looks today? (closes B1's open item)

- Cause found: `.toolbar(removing: .sidebarToggle)` placed after `.navigationSplitViewColumnWidth(176)` drops the width (`Views/Dashboard/DashboardView.swift:67-68`). Probe on macOS 27.0.1: the app's order draws 144 with no maximum. Swapped, it draws 176, the system toggle stays removed, and the window width survives a collapse.
- Options:
  1. Recommended: swap the two lines, keep 176, add a comment that order matters. The Character stage with the inspector loses about 32 points at minimum size.
  2. Set the token to 9rem (144) so the token and the screen agree, and still swap so the width is fixed.
- Either way: confirm on the macOS 26 tour, then update the B1 paragraph in the design system. If C2 is approved, decide them together.

### C4. Start listening from the Dashboard, with one shared state line?

- Why ask: listening is the daily start-of-stream action, and it lives only on a settings page. Try Talk... on the Dashboard is a test used rarely. This changes the control row the design pass settled.
- Options:
  1. Recommended: add Start or Stop listening to the Dashboard row, and one compact line under the name: Mascot window (Open or Hidden), Microphone (Listening or Off), Speech (On or Muted). Each is text plus a symbol and a control. Reuse it in the menu bar (B17) and the after-stop row (B2). Listening still starts off at launch.
  2. Only add Start Microphone Listening to the menus.
  3. Leave as is.
- Not recommended: a saved "OBS check confirmed" marker. It goes stale when a scene changes and reads as a ready signal.

### C5. Tint the Rehearsal stopped banner?

- Why ask: the banner fill is 1.06:1 against the window in light and 1.07:1 in dark, with a body-coloured icon. It reads as a neutral note.
- Options:
  1. Recommended: a stronger neutral fill with a filled stop icon and a visible border under Increase Contrast. Stopped is a safe state the streamer chose, not a failure.
  2. The error pair from `design-system/tokens.css` (#F8E2E7 with #802033 in light, #4C2636 with #FFB4BD in dark; 7.84:1 and 7.64:1 for text). Needs the generator to emit adaptive colour sets.
  3. Leave as is.
- Fixed either way: the words stay, the toolbar Emergency stop stays untinted, Resume stays in the banner.

### C6. Show the stopped banner on every page?

- Options:
  1. Recommended: keep B2 as written (Dashboard and Character) and ship A1 and A2, which give every page a reason.
  2. Render one banner at the top of the detail column on all seven pages and remove the two per-page copies. Extends B2. Effort: M.
- Related: Try Talk... stays enabled while stopped and opens the dimmed Microphone page. With A2 it lands on a page that explains itself. Say if you would rather disable it with "Resume preview first."

### C7. Menu bar extra layout

Three yes or no questions. All touch the layout recorded as a B2 deviation in round 1.

1. Move Emergency Stop to the first slot? Recommended: no for now. Fixing the shifting slot (B17) solves the strongest part, and a first-slot safety item has a mis-click cost.
2. List Emergency Stop and Resume Preview as two fixed items, each dimmed when it does not apply, to match the Session menu? Recommended: yes. Small, and it matches the HIG preference for dimming over swapping.
3. Let people remove the extra? Recommended: no. It is a safety path.

### C8. Ask before quitting while the mascot window is open?

- Why ask: Command-Q on the wrong app mid-stream removes the mascot. Hide is already guarded. It goes against the Mac habit of quitting without questions.
- Options:
  1. Recommended: ask only while the mascot window is open or the mic is listening. Cancel is the Return and Escape choice. Never during Reset, logout, restart or shutdown.
  2. No question.
- Effort: S to M.

### C9. A macOS 15 CI job?

- Why ask: the app targets 15.0, and every test and screenshot is macOS 26. The toolbar without `ToolbarSpacer`, the sidebar toggle and the accent have never been seen on 15.
- Options:
  1. Recommended: a non-blocking macos-15 job that runs EchoPawTests and one light tour, with shots suffixed `-macos15`. The hosted image lists Xcode 26.0.1 to 26.3 (runner images readme, fetched 2026-12-16). Check the project compiles there first.
  2. A manual check on a macOS 15 machine before each release.
- Cost: wall time and flakiness.

### C10. Mouth hold time

- Why ask: a 400 ms hold in the replay kept the mouth open for the whole clip (1 change, 100% open). That is a look, not only a fix.
- Options:
  1. Recommended: ship B3 first, measure on a real mic, then pick a default together.
  2. Add a Hold slider now, defaulting to about 300 ms.

### C11. Microphone page: one name and one box per feature?

- Why ask: one feature has five names (Listening, Local microphone, Microphone activity, microphone activity reactions, voice activity listening). The switch and the button it gates sit in different boxes. This changes A1 copy approved today.
- Options:
  1. Recommended: one name (for example "Mouth movement"). Box 1 holds input, the switch and the status row with Start listening. Box 2 is Talk rehearsal. Button titles stay. Use the name on the Dashboard status and in the docs.
  2. Only rename the repeated row labels: "Microphone listening" on Microphone and "Theme" on General. Headers stay, per A1.
  3. Leave as is.
- Also: is the switch still needed? With it off, Start listening can never do anything.

### C12. Twitch waiting state: may rows 4 and 5 share one row?

- Why ask: Cancel sign-in is the only left-aligned button on the settings pages (`05-twitch-waiting`, x 202 to 313). C1 fixed the order.
- Options:
  1. Recommended: the "Approve in your browser by..." sentence becomes the label, with Cancel sign-in on the right. Order, link and code row unchanged.
  2. Only move Cancel sign-in to the trailing edge of its own row.
  3. Leave as is.

### C13. Help link targets (for B12)

- Options:
  1. Recommended: the docs folder on GitHub until the docs domain is live, then the site.
  2. Wait for the site.

### C14. Small wording calls

| Question | Recommendation |
| --- | --- |
| Does B4's Title Case cover the Change character pull-down items? | Yes. B4 says "menu and menu bar items". Four renames and three docs pages. |
| After copying, should the button keep the title "Copy code" and show the result another way? | No. Keep C1. If yes, change the visible title and the accessible name together. |
| Reword the provider key button names so the visible words lead ("Add key for OpenAI", same for Replace and Remove)? | Yes. About 17 UI test references change. |
| Move Play Sample Line from the Character menu to Session? | No. It churns a documented path. |
| Should informational secondary text exceed the system default contrast? | No. It is the system label and it adapts under Increase Contrast. |
| "Resume preview" or "Resume rehearsal"? The banner says rehearsal. | Owner taste. No recommendation. |
| Three smaller ideas: Command-Comma reopening the last settings page, a Brain page as it grows, and an in-place device pop-up on the Dashboard output row. | Defer all three. |

### C15. "Offline rehearsal" while the mascot is on a real stream

- Question: is the local mascot meant to be used on a real stream before live arming exists?
- Options:
  1. Recommended: answer the question first. No string changes until then.
  2. If yes: name what is off ("no chat, no AI") instead of rehearsal. B2's banner title, the menu bar label, tests and docs change together.

### C16. A line above the Character title?

- Options:
  1. Recommended: add "Starter wolf" or "Imported character" above the title. Both titles then sit at the same height, and it says which character is live.
  2. Keep "Offline rehearsal" as a Dashboard-only label and accept a small offset.

### C17. Optional features

| Idea | Recommendation |
| --- | --- |
| A brand tint on the dark stage. It is neutral grey today (30,30,30, same as the window), per B5 option 2. | No for now. Any navy trades outline contrast for fur contrast. Add one sentence to `design-system/README.md` saying the dark stage is neutral on purpose. |
| "Bounce when talking" switch, off by default. | Later, after B3. A flapping gate would make it worse. |
| Should a Talk rehearsal move the mouth? Today it does not (`Services/Microphone/LocalMicrophone.swift:87`). | Later. It changes the microphone path and needs tests. |
| Rename... in Change character. | Yes, when the P2 New character sheet lands. |
| "Repeat until stopped" for the Quick Start sample. | No. Try the A19 copy first. |

### C18. Announce Talk results to VoiceOver?

- Round 1 dropped speaking the words, because VoiceOver audio can reach a captured track.
- Options:
  1. Recommended: announce only that words were heard, not the words.
  2. Announce nothing (today).

## Keep as is

- Emergency stop never turns into Resume. It is disabled while stopped, Resume lives in the banner and the Session menu, and focus does not jump to Resume.
- Speech stays muted after Resume. Nothing restores itself.
- PackGuard order: pending picks show a generic icon and nothing is decoded before the check.
- The mascot panel: borderless, no chrome, cannot be hidden with the app, position remembered, one window ID through hide and reshow.
- The Twitch code row: hidden by default, fixed width, Copy code works while hidden, measured as static text with the value "Hidden".
- The A1 row shape on settings pages, and the disabled-reason pattern on Twitch Connect and Apply images.
- Dashboard alignment: one left edge within 2 points and even 16-point gaps.
- The light paper stage (237,244,251) with quiet tiles. No pure white.
- Montserrat only for the character name and Quick Start titles.
- Window titles name the page. Title Case in menus, sentence case in windows.
- The key sheet (focused field, Escape cancels, Return saves) and the Reset flow with no Return key.
- The View menu pane commands and the AppKit sidebar toggle that keeps the window width.
- Every control has a name and every page has headings (measured on 11 page states, 2026-12-16). Every state also appears as text.
- Dark mode text contrast: secondary 5.65 to 5.92:1, links 5.42 to 5.89:1.
- Hold to Talk hidden from accessibility, with Start Talk as the keyboard path.
- Quick Start: "About 2 minutes. Skip any step.", offline sample, no microphone prompt.
- Narrow observation, generation tokens in the microphone code, and the layout tests built on `sizeThatFits`.
- No em dashes in Swift or docs content.

## Dropped, with reasons

- Hide the Character "Stopped" label while the banner shows. It is the reason beside the dimmed buttons.
- Flip the Mute speech icon to show the action. Showing the current state is the common convention, and a slashed icon on an unmuted button would look muted.
- Swap the Twitch sidebar icon. Measured: every sidebar icon is centred on the same axis.
- Open Try Talk in a popover so the stage stays visible. Talk does not move the mouth, so the character would stand still.
- Put the stopped banner where the transport row sits. It would hide Try Talk and the status, and trade one jump for another.
- Promote all secondary status text to primary. It would flatten the form hierarchy. Only the banner body and blocking Playback states change (A4).
- Make Reset and quit answer to Return. The friction is deliberate.
- Place the mascot window on another display automatically. A chromeless window on a second screen is easy to lose.
- Move Open Twitch to approve to the trailing edge of the status row. It shrinks the main action in that state.
- A generic `StageColumn` container. Two call sites with different rules do not need it. A shared constant does the job (B10).
- Crop pose thumbnails to the changed area. It depends on registered frames. Press to preview works for any art (B15).
- Scroll edge effect to remove the line under the toolbar. The line looks system-drawn (it is the same on scrolling and non-scrolling pages). Compare with a first-party app before touching it.
- "No way back if the mascot window is lost". Not measured, and AppKit normally fits a saved frame to a screen.
- A saved "OBS check confirmed" status on the Dashboard. A stale self-report can give false confidence.
- Suggest green screen for opaque art. The image is drawn over the green, so the box stays.
- Hide the Auto-blink note from accessibility. Hiding visible text is the riskier change.
- Calibrate button and per-device mic settings. Wait until the meter is used on real hardware.
- Cancel button for imports. Only if the iCloud measurement shows multi-second waits.

## Suggested order

1. B1 as an experiment: tint the workspace root, run the tour, sample the button. It is the most visible fix.
2. A1 to A6 with B2: the whole after-stop story in one change. Retake the stopped shots.
3. A7 to A22 in two or three small changes (accessibility, copy, docs).
4. B5 and B4: the mascot window and the Dock menu. Both need a short hand check.
5. B6, B7 and B8: reasons, announcements, device names.
6. Owner answers C1 to C18. C3 is quick. C1, C2 and C4 shape later work. C9 decides how the macOS 15 gap is covered.
7. B3, then C10 on a real mic.
8. B9 to B19 as capacity allows. B11 and B13 share the lifted importer state, so do them together.
9. B21 whenever OBS is at hand. Its result decides whether the stop behavior needs a new question.
10. Re-run the screenshot tour after each step and compare against this review.