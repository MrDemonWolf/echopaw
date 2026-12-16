# EchoPaw design review, 2026-12-16

Status: Approved by the owner on December 16, 2026 with every recommendation; built in `2345b31` (C1 and A2), `07d8afa` (A1), `2c97d0c` (A3), `bce2191` (A4 and B5), `4dcfadf` (A5), `c06463a`, `acd19cd`, `1ead207`, `6f1fd7f`, `24aab52`, `2abfbeb` and `3bf9e4c` (A6), `405c01a` (B1), `9cc1f40` (B2), `9e75882` and `c682c09` (B3), `bcd8af5`, `be79086`, `bda27a7`, `1883e58` and `ff045af` (B4, with the A6 menu bar divider), and `6536288` with `f48e8c1` (B6). The tour gained a Twitch waiting shot (`dadb577`) and two stopped shots per appearance (`9cc1f40`). The owner decisions are in the [decision register](../product/decisions.md).

Deviations from the text below:

- C1: a shown code reaches VoiceOver as spaced characters, such as "T E S T C O D E", instead of a spell-out speech attribute, because a plain string reads the same in VoiceOver and XCUITest.
- A1: the General reset box has the header "Saved data", which the review did not name.
- A2: the Twitch application box is a plain section. The `DisclosureGroup` is gone.
- A2, superseded December 16, 2026: the Twitch application box, Client ID row, Save client ID and the console link are gone because the client ID is now built in ([decisions](../product/decisions.md)). The Connect reason line stays.
- A3: Control-Command-S and Control-Command-I belong to the new View menu items. The toolbar buttons keep them in their help text.
- A4 with B5: one 0.04 tile opacity serves both appearances, about 1.08:1 on paper in light and 1.10:1 in dark, so dark sits near the B5 light target rather than at 1.13:1.
- B1: the 176-point sidebar draws about 148 points on the hosted macOS 26 runner. The cause is not confirmed and the token is unchanged ([design system](../product/design-system.md)).
- B2: the menu bar extra still shows Emergency Stop or Resume Preview in one slot, now after a divider. A menu closes after each choice, so one double click cannot reach both.

Scope: main at `126cd2b`. Evidence is the 26 tour screenshots from CI run 49732677810 (hosted macOS 26, 1x, default window 940 x 674) and the Swift sources. Screens that were not captured are judged from code only: menu bar extra, sheets, dialogs, other onboarding steps, Twitch waiting state, stopped state.

Method: five review lenses (HIG, SwiftUI, brand, accessibility and copy, polish) produced findings. Each was rechecked against the screenshots and the code. Every Apple quote below was confirmed on 2026-12-16 against the page's own data (the HIG pages render with JavaScript, so the text was read from Apple's JSON for the same URL).

Screenshot names are shortened: `05-twitch` means `tour-<light|dark>-default-05-twitch.png`. Code paths are under `apps/native/EchoPaw/`.

## Summary

- The app is already structurally sound. Most of the gain is consistency, not redesign.
- Biggest wins for effort: one row shape on settings pages (A1), the Twitch page (A2 plus C1), and the toolbar grouping (A3).
- Two of the earlier notes were wrong and are dropped: the toolbar does not mix custom styles, and the light checkerboard is not the loud one.
- Seven items need an owner call before work starts (section B).

## A. Safe polish

Ranked by impact for effort.

### A1. One row shape on every settings page

- Effort: M. Risk: low. Button titles stay the same, so UI tests keep matching.
- Before:
  - `04-microphone`: "Listening status / Off" is one row, then "Start listening" sits alone on a second left-aligned row (y 183 to 264). "Play sample line" and "Allow microphone and speech access..." are bare left-aligned buttons with no label (y 320 to 409). The middle box has no header.
  - `07-general`: the Appearance row has no section header (y 72 to 110). "Reset EchoPaw..." is a bare left-aligned button (y 120 to 164).
  - `03-audio-capture`: the note "Choose EchoPaw Mascot in OBS Window Capture." is a row inside the box (y 266 to 300). Other pages put notes in footers.
  - `06-api-keys` already does it right: "OpenAI / No key saved ... Add key..." (y 222 to 258).
- After: every action row is a `LabeledContent`. Title on the left, optional secondary status line under it, button on the right. Notes move to section footers. Every box gets a header.
  - Microphone: one row "Listening" with "Off" under it and "Start listening" on the right. Header "Listening". Rows "Sample line" and "Microphone access" with their buttons on the right.
  - General: `Section("Appearance")` around the picker. Reset row reads "Reset EchoPaw" with "Reset EchoPaw..." on the right. The footer stays.
  - Audio: the OBS note becomes the section footer.
  - `mic.message` stays a row but uses secondary style only when it is not a blocker.
- Why:
  - HIG Layout: "Align elements to make them easier to scan". https://developer.apple.com/design/human-interface-guidelines/layout (fetched 2026-12-16)
  - SwiftUI `LabeledContent` "automatically adapts to its container, like a form". https://developer.apple.com/documentation/swiftui/labeledcontent (fetched 2026-12-16)
  - HIG Writing: "If the setting label isn't enough, add an explanation". https://developer.apple.com/design/human-interface-guidelines/writing (fetched 2026-12-16)
- Files: `Views/Settings/MicrophonePreferences.swift:36-45, 48-50, 77-81`, `Views/Settings/PreferencesView.swift:25-29, 44-62`. Model to copy: `Views/Settings/ProviderPreferences.swift:117-135`.
- Screenshots that change: `03-audio-capture`, `04-microphone`, `07-general`.

### A2. Twitch page: normal section, leading alignment, a reason beside disabled Connect

- Effort: S to M. Risk: low. Ship in the same change as C1.
- Before (`05-twitch`):
  - The top box has no header. "Twitch application" is a disclosure label inside it (y 94).
  - "Public client ID" is left. The field is a separate rounded box with a right-aligned placeholder (x 457 to 772). The link "Twitch developer console" (y 146) and the caption (y 166) are centered. One box, three alignments.
  - "Connect broadcaster" (y 299) and "Connect bot" (y 460) are disabled. Nothing says why. The cause is in code: `canConnect` needs a saved client ID (`Services/Connections/TwitchConnections.swift:70-71`).
  - "Not connected" is a loose row above each button.
- After:
  - Header "Twitch application" above the box. One row: "Client ID" label, plain form field, "Save client ID" button.
  - The console link and the "Both accounts use..." sentence move under the box, left-aligned. Link text becomes "Open Twitch developer console".
  - Each account is one row: status on the left ("Not connected"), button on the right. Button titles stay "Connect broadcaster" and "Connect bot".
  - While Connect is disabled, a secondary line under the status gives the reason: "Save a client ID above to connect." or "Finish or cancel the other sign-in first." The same text is the VoiceOver hint.
  - Simplest safe build: keep the `DisclosureGroup` if the owner wants it collapsible, but wrap its content in a leading-aligned `VStack`. That alone fixes the centering.
  - Dialog title gains the missing word: "Disconnect the Twitch broadcaster account?"
- Why:
  - Project rule, `docs/product/design-system.md:38`: "Give a reason next to the disabled control and link to its recovery if available."
  - HIG Writing: show a message "as close to the problem as possible". https://developer.apple.com/design/human-interface-guidelines/writing (fetched 2026-12-16)
  - HIG Text fields: include "a separate label describing the field". https://developer.apple.com/design/human-interface-guidelines/text-fields (fetched 2026-12-16)
- Files: `Views/Settings/TwitchPreferences.swift:32-58, 80, 118, 124-127`.
- Screenshots that change: `05-twitch`.

### A3. Toolbar: give Emergency stop its own capsule, and put both pane toggles in the View menu

- Effort: S for the split. S to M for the menu commands. Risk: low to medium (see note).
- Before:
  - `02-character` and all three `minimum-02-character-*` shots: "Emergency stop" and the inspector icon share one glass capsule (default x 750 to 930, y 10 to 42). A safety action reads as one control with a layout toggle. From code, the mic stop icon joins the same capsule while listening.
  - The inspector button is always titled "Character inspector", open or closed (`Views/Dashboard/DashboardView.swift:84-87`). The sidebar button already follows its state (`:61-68`).
  - No View menu items exist for either toggle (`EchoPawApp.swift:113-149`). The shortcuts work but appear in no menu.
- After:
  - Mic stop and Emergency stop stay together. The inspector toggle becomes its own `ToolbarItem` at the far trailing edge. On macOS 26 a `ToolbarSpacer(.fixed)` sits between them, behind `if #available(macOS 26, *)`. The deployment target is 15.0.
  - Inspector title, help and VoiceOver label read "Show Inspector" or "Hide Inspector". Add an accessibility identifier and move the three tests that click "Character inspector" to it.
  - View menu gains "Hide Sidebar" (Control-Command-S) and "Hide Inspector" (Control-Command-I). They call the existing no-resize sidebar toggle. Do not add stock `SidebarCommands`. It would bypass the AppKit path that stops the window jump (`docs/product/design-system.md:78`).
  - Emergency stop keeps its text label and stays untinted.
- Why:
  - HIG Toolbars: "Keep actions with text labels separate" and "Add separation by inserting fixed space between the buttons". Also "Make every toolbar item available as a command in the menu bar". https://developer.apple.com/design/human-interface-guidelines/toolbars (fetched 2026-12-16)
  - HIG Sidebars: add "Show Sidebar and Hide Sidebar commands to your app's View menu". https://developer.apple.com/design/human-interface-guidelines/sidebars (fetched 2026-12-16)
  - `ToolbarSpacer` is macOS 26.0 and later. https://developer.apple.com/documentation/swiftui/toolbarspacer (fetched 2026-12-16)
- Risk note: confirm on CI that `if #available` compiles inside the toolbar builder with Xcode 26. If not, separate `ToolbarItem`s alone may still split the capsule. Check on the tour.
- Files: `Views/Dashboard/DashboardView.swift:59-90`, `EchoPawApp.swift:113-149`, `EchoPawUITests/WorkspaceTests.swift:98, 314, 399, 460`, `EchoPawUITests/ScreenshotTourTests.swift:176`.
- Screenshots that change: `02-character` and the three `minimum-02-character-*` shots.

### A4. Quiet the checkerboard in dark mode

- Effort: S. Risk: low.
- Before: sampled tile pairs at y 140 in `01-dashboard`. Light is about 1.13:1. Dark is about 1.28:1 (other lenses measured 1.18:1 with different colour handling). Dark is the loud one in every reading. `01-dashboard` dark shows a clear grid around the wolf across about 760 x 428 points.
- After: dark tile contrast comes down to match light, about 1.13:1. One line: use a lower fill opacity in dark, about 0.04 instead of 0.07. Leave light values, the 16 point radius and the Increase Contrast border alone.
- Tile size (8 point or 16 point) and the stage surface are taste. They are in B5.
- Why: measured, not a HIG rule. Project rule is `docs/product/design-system.md:68`, which keeps the checkerboard as the preview marker.
- Files: `Views/Shared/PreviewSurface.swift:41-50`.
- Screenshots that change: dark `01-dashboard`, dark `02-character`, dark minimum Dashboard and Character shots, dark `09-obs-mascot` background.

### A5. Character inspector tidy

- Effort: S. Risk: low.
- Before:
  - `minimum-02-character-images-pending`: "Apply images" then "Cancel" are two identical grey buttons, left-aligned (y 388 to 412). The file name "sample-pose.png" starts at the row edge, under the icon, not under the label.
  - `02-character`: "Reduce Motion pauses automatic blinking." is a separate full-weight row under a disabled Auto-blink switch (y 480 to 520).
  - "Speaking blink" wraps to two lines (y 268 to 298). It does not make the row taller: separators sit at y 150, 203, 256 and 309, an even 53 point pitch. So this is cosmetic only.
- After:
  - Pending pair is right-aligned as Cancel, then "Apply images" with the prominent style. The reason text stays below.
  - The file name sits under the pose label, in caption style.
  - The Reduce Motion note becomes the secondary line of the Auto-blink toggle label, so VoiceOver reads it with the switch.
  - Give the four "Choose..." buttons `.controlSize(.small)`. That should fit "Speaking blink" on one line. If it still wraps, leave it. The design system says "Let labels wrap" (`docs/product/design-system.md:13`).
- Why:
  - HIG Buttons: "use a button that has a prominent visual style for the most likely action in a view" and keep prominent buttons to "one or two per view". https://developer.apple.com/design/human-interface-guidelines/buttons (fetched 2026-12-16)
  - HIG Alerts: "Always place the default button on the trailing side of a row". https://developer.apple.com/design/human-interface-guidelines/alerts (fetched 2026-12-16)
- Keep the "Choose idle image" accessibility labels. Tests query them.
- Files: `Views/Character/CharacterView.swift:147-150, 171-193, 236-281`.
- Screenshots that change: `02-character`, `minimum-02-character-inspector-shown`, `minimum-02-character-images-pending`.

### A6. Small tidy, one change

- Effort: S to M in total. Risk: low. Each item is a few lines.
- Same transport size on both stage pages. `01-dashboard` shows large capsule buttons (y 571 to 598). `02-character` shows regular rounded rectangles for the same shared button (y 638 to 662). Add `.controlSize(.large)` at `Views/Character/CharacterView.swift:67`. HIG Buttons: "placing two buttons of different sizes near each other can make the interface look confusing and inconsistent" (URL above). Check the minimum shot with the inspector shown still fits one row.
- Onboarding welcome fits without scrolling. `08-onboarding-welcome` shows a scroll bar (x 546 to 556) and the last line is cut off below the step strip. Raise the default size from 560 x 420 to 560 x 480 at `EchoPawApp.swift:159`. Keep the scroll view for long steps.
- One name for the sample. The button says "Play sample line", then "Stop test". The status says "Playing test sound". The help says "local test sound". Use "sample line" everywhere: "Stop sample line", "Playing sample line", "Played sample line". Files: `Core/PreviewSession.swift:161, 172, 208, 504`, `Views/Shared/PreviewSurface.swift:98`. Update `WorkspaceTests.swift:228`. HIG Writing: "Create a list of common terms". https://developer.apple.com/design/human-interface-guidelines/writing (fetched 2026-12-16)
- Menu bar extra: add a divider before Emergency stop, as the Session menu already has (`EchoPawApp.swift:232-238` against `:139-145`). `docs/product/design-system.md:26` says to keep it separate from mute.
- Mascot window first position. `09-obs-mascot` shows the panel centred on top of the Dashboard stage, wolf over wolf. `Services/Capture/MascotWindow.swift:72` calls `panel.center()` and nothing saves its position. Place it beside the workspace on first show and set a frame autosave name. Add no chrome. OBS would capture it.
- Hold to Talk has no pressed look (`Views/Settings/MicrophonePreferences.swift:53-61`). Change its fill while `holdingTalk` is true. HIG Buttons: "Always include a press state for a custom button" (URL above).
- VoiceOver: label the Dashboard status as "Playback" with the state as its value (`Views/Dashboard/DashboardView.swift:287-291`). Mark the key sheet title as a header (`Views/Settings/ProviderPreferences.swift:166`).
- Screenshots that change: `02-character` and minimum Character shots (button size), `08-onboarding-welcome` (taller, no scroll bar), `09-obs-mascot` (position, if the tour captures the new spot).

## B. Needs an owner decision

### B1. The sidebar label "Audio & ca..."

- Before: every workspace shot shows "Audio & ca..." (x 54 to 130, y 164). The label has about 76 points and needs about 97.
- Extra finding: the token asks for a 176 point sidebar (`Core/DesignSystem/Tokens.generated.swift:32`, `Views/Dashboard/DashboardView.swift:53`). On the macOS 26 runner the glass panel ends near x 148. The cause is not confirmed.
- Options:
  1. Rename the page to "Output". It covers Playback and the OBS window. Fits at any width.
  2. Rename to "Audio". Shorter, but hides the OBS half.
  3. Keep the name and widen `--ep-sidebar-width` to about 12.5rem (200 points). The Character stage loses about 24 points at minimum size.
- Recommendation: option 1. Also change "API Keys" to "API keys" so the sidebar uses one case style. Separately, spend ten minutes finding why 176 renders as 148 before touching the token.
- Why: HIG Sidebars: "To help keep labels short, omit unnecessary words." https://developer.apple.com/design/human-interface-guidelines/sidebars (fetched 2026-12-16). SwiftUI may also override a fixed column width: "SwiftUI may use a different width for your column". https://developer.apple.com/documentation/swiftui/view/navigationsplitviewcolumnwidth(_:) (fetched 2026-12-16)
- Files: `Views/Dashboard/DashboardView.swift:14, 16`, `EchoPawUITests/WorkspaceTests.swift:63-65`, `EchoPawUITests/ScreenshotTourTests.swift:21`, docs pages `stream/obs.md`, `stream/audio.md`, `start/five-minute-setup.mdx`.
- Effort: S. Risk: low, but it renames a page, a window title and screenshot file names.
- Screenshots that change: all 24 workspace shots (sidebar), and `03-audio-capture` gets a new name.

### B2. Emergency stop turns into Resume in the same spot

- Before (code only, stopped state not captured): one toolbar button swaps title and action on `session.isStopped` (`Views/Dashboard/DashboardView.swift:77-82`). A fast double click stops, then resumes. Speech stays muted, but the latched Stopped state is gone (`Core/PreviewSession.swift:527-544`). `docs/product/design-system.md:39` says "Resume is a separate action".
- Options:
  1. The toolbar always shows Emergency stop, disabled while stopped. A "Rehearsal stopped" banner on Dashboard and Character carries the Resume button. The Session menu item stays.
  2. Keep the swap, but ignore clicks for about one second after a stop.
  3. Keep as is.
- Recommendation: option 1. It matches the product rule and the Session menu, which already keeps the two apart.
- Why: HIG Toolbars groups "critical actions" in "dedicated, familiar, and visually distinct sections" (URL in A3).
- Effort: M. Risk: medium. It touches the safety path and its tests (`WorkspaceTests.swift:91`).
- Screenshots that change: none of the current 26. Add a stopped-state shot to the tour.

### B3. Brand in the native chrome: accent colour and body font

- Before:
  - No brand blue appears in any control. There is no `AccentColor` in `Resources/Assets.xcassets` and no global accent build setting. Play sample line, the selected sidebar row, toggles, the slider and the onboarding capsule are all system blue (`01-dashboard`, `03-audio-capture`, `08-onboarding-welcome`).
  - Roboto is used for six onboarding paragraphs only, mixed line by line with the system font (`Views/Onboarding/OnboardingView.swift:153-157`). In `08-onboarding-welcome` the line "EchoPaw brings a wolf mascot..." is Roboto and the next line is the system font.
- Decision 1, accent:
  - Option a: add an `AccentColor` set with Blue 600 `#1178B8`. White on it is 4.77:1. Blue 500 and Blue 400 fail with white labels (3.35:1 and 2.52:1), so do not use them. People who chose their own system accent keep it.
  - Option b: stay on system blue.
  - Recommendation: a. It is the native way to carry brand colour and needs no `.tint` calls.
- Decision 2, body font:
  - Option a: native rule becomes Montserrat for display headings, system font for everything else. Roboto stays the docs and web body face. Remove it from the app bundle.
  - Option b: keep Roboto but use it for every onboarding line, never alternating.
  - Recommendation: a. It needs a one-line amendment to the brand rule for native apps.
- Why:
  - HIG Color: "The system applies your accent color when the current value in General > Accent color settings is multicolor." https://developer.apple.com/design/human-interface-guidelines/color (fetched 2026-12-16)
  - HIG Branding: use "a custom font for headlines and subheadings while using system fonts for body copy and captions". https://developer.apple.com/design/human-interface-guidelines/branding (fetched 2026-12-16)
  - HIG Typography: "Minimize the number of typefaces you use". https://developer.apple.com/design/human-interface-guidelines/typography (fetched 2026-12-16)
- Files: `Resources/Assets.xcassets`, `EchoPaw.xcodeproj/project.pbxproj`, `Views/Shared/PreviewSurface.swift:12-23`, `Views/Onboarding/OnboardingView.swift`, `docs/product/design-system.md:12, 24`.
- Effort: S each. Risk: low. Accent changes every screenshot slightly.
- Screenshots that change: all 26 for accent. `08-onboarding-welcome` for the font.

### B4. Names and wording

Each line is a separate yes or no.

- "Onboarding" as a window title and Help item (`EchoPawApp.swift:151`, `Views/Onboarding/OnboardingView.swift:301`; `08-onboarding-welcome` title bar). The docs call it Quick Start. Options: "Quick Start", "Setup Guide", keep. Recommendation: "Quick Start", to match the docs. Tests look up `app.windows["Onboarding"]` in five places.
- The welcome strip shows "Wolf replies / Coming" on first launch (`OnboardingView.swift:15-19`; `08-onboarding-welcome` y 296 to 350). Options: relabel as "Ready now / Coming soon / You check it in OBS", drop the status line, or keep. Recommendation: relabel.
- Pose name. The inspector says "Speaking". Pack files are `talking.png` and VoiceOver says "Talking mascot" (`Views/Shared/PreviewSurface.swift:35`). Pick one. Recommendation: "Talking", because it matches the files people make and also shortens "Speaking blink".
- Menu items use sentence case ("Show mascot window") next to system Title Case items and the app's own "Show Sidebar". Recommendation: Title Case for menu and menu bar items only. In-window buttons stay sentence case. HIG Menus: "use title-style capitalization". https://developer.apple.com/design/human-interface-guidelines/menus (fetched 2026-12-16)
- "Appearance" names both a Character inspector section and the light or dark picker on General. Recommendation: rename the Character section to "Look".
- Last onboarding button "I saw and heard the mascot" has no default-key shortcut and is documented in `docs/onboarding/setup.md`. Recommendation: keep the wording, make it the default button.
- Effort: S to M with tests and docs. Risk: low, wide string churn.
- Screenshots that change: `08-onboarding-welcome`, `02-character`, minimum Character shots.

### B5. The preview stage surface

- Before: the stage paints the window background, pure white in light mode, with 16 point tiles across the whole stage (`Views/Shared/PreviewSurface.swift:41-50`). It is the largest surface in the app and the only authored one. The brand rule says no pure white.
- Options (A4 ships either way):
  1. Stop at A4.
  2. Off-white light base using the existing `EP.paper` token, tiles at about 1.08:1, keep 16 point tiles. Small change.
  3. Brand surface in both modes (light `#F5F8FC`, dark navy `#0A1633`). Needs the token generator to emit adaptive colours. Medium change.
  4. Draw the checkerboard only inside the square OBS canvas, on a flat panel. Changes what the checkerboard means in `docs/product/design-system.md:68`.
- Recommendation: option 2 now. Look at it on the tour before considering 3. Skip 4: on Character the stage is already close to square, so the gain is Dashboard only.
- Tile size: three lenses wanted 8 point tiles, two wanted to keep 16. Recommendation: keep 16 until option 2 is on screen.
- Why: HIG Branding supports brand colour in the content layer. https://developer.apple.com/design/human-interface-guidelines/branding (fetched 2026-12-16)
- Effort: S for option 2. Risk: low, but very visible.
- Screenshots that change: all Dashboard and Character shots.

### B6. Reduce Motion also stops blinking in the OBS window

- Before: `Core/PreviewSession.swift:565-566` skips auto-blink whenever Reduce Motion is on, for the in-app preview and the OBS mascot window alike. The streamer's own display setting changes what viewers see. The CI runner had Reduce Motion on, which is why `02-character` shows the switch dimmed.
- Options:
  1. The in-app preview pauses under Reduce Motion. The OBS window follows only the Auto-blink switch.
  2. Keep today's behaviour and say so: "Paused here and in the OBS window while Reduce Motion is on."
- Recommendation: option 1. The OBS window is broadcast content, not interface.
- Effort: S to M. Risk: medium, it is a behaviour change. Update `docs/product/design-system.md:15`.
- Screenshots that change: `02-character` (note text only).

## C. Approved: hide the Twitch device code

### C1. Final spec

- Approved by the owner on 2026-12-15. Effort: S. Risk: low.
- Before (code only, the waiting state was not captured): `Views/Settings/TwitchPreferences.swift:82-93` always shows the code in large monospaced text with text selection on. A viewer can read it from a display capture or screen share.
- After, in this order inside the account box while waiting:
  1. Status: "Waiting for approval".
  2. The existing link "Open Twitch to approve". It stays a link and stays first. It opens `verification_uri`, which already carries the code. `Services/Connections/TwitchOAuth.swift:89-95` validates host and path and keeps the query.
  3. Row "Sign-in code". The value shows one bullet per character in monospaced type, so the width does not jump. Buttons on the right: "Show code" (toggles to "Hide code") and "Copy code".
  4. The existing callout: "Approve in your browser by <time>. Check which Twitch account is signed in."
  5. "Cancel sign-in".
- Rules:
  - Every new code starts hidden. The code hides again when the state leaves waiting or the page is left. No timer.
  - Copy code works while hidden. After a copy the button reads "Copied" until a new code arrives. VoiceOver hears "Code copied".
  - Text selection is on only while the code is shown.
  - VoiceOver: the row is one element labelled "Sign-in code". Its value is "Hidden" while masked, never the code. When shown, the code is spelled out character by character.
  - Do not rely on `.privacySensitive()`. It does not redact in a captured window.
- Build note: put the row in its own small view with `@State showsCode`, keyed by the code (`.id(code)`), so state resets for each sign-in.
- Why: owner approval, plus HIG Accessibility: "Minimize use of time-boxed interface elements", which is why there is no auto-hide timer. https://developer.apple.com/design/human-interface-guidelines/accessibility (fetched 2026-12-16)
- Files: `Views/Settings/TwitchPreferences.swift:17, 82-93`. Docs: `apps/docs/src/content/docs/connect/twitch-broadcaster.md`, `apps/docs/src/content/docs/connect/twitch-bot.md:6` (say the code is hidden until Show code or Copy code).
- Tests: add a UI test for the hidden default if a waiting-state fixture exists. Keep the titles "Copy code" and "Open Twitch to approve".
- Screenshots that change: none of the current 26. Add a waiting-state shot with a synthetic code.

## Keep as is

- Sidebar: native grouped list (Stream, Connections, App), SF Symbols, and the custom no-resize toggle (`Views/Dashboard/DashboardView.swift:51-69, 109-146`). Do not swap in the stock toggle.
- Toolbar shapes. The round sidebar button and the capsule Emergency stop are how macOS 26 draws an icon-only item and a titled item. Keep the visible "Emergency stop" text, untinted.
- Session menu with separate Emergency stop (Shift-Command-K) and Resume preview items.
- Grouped native forms with system type on all settings pages. Do not restyle them with brand fonts or colours.
- The API Keys row pattern (`Views/Settings/ProviderPreferences.swift:117-135`). It is the model for A1.
- Dashboard layout: one prominent action, character name in Montserrat, Show mascot window beside it, output device row, activity in a popover.
- Montserrat only for the character name and onboarding titles. It renders correctly in all 26 shots.
- System backgrounds in native regions. The no-pure-white rule applies to authored surfaces, not system materials.
- No Liquid Glass on the stage or transport buttons. HIG Materials: "Don't use Liquid Glass in the content layer." https://developer.apple.com/design/human-interface-guidelines/materials (fetched 2026-12-16)
- OBS mascot window: borderless, transparent, no shadow, titled "EchoPaw Mascot". Only its first position changes (A6).
- Stage frame: 16 point radius and the border that strengthens under Increase Contrast.
- Character pane as an `HStack` with a divider. Do not bring back `.inspector`.
- Pose rows with thumbnails, the "Blink images are optional" footer, and the generic doc icon for pending picks (no decoding before PackGuard).
- Ellipsis use: Try Talk..., Choose..., Add key..., Preview..., Reset EchoPaw... all open another view or sheet.
- Destructive flows: confirmation dialogs, typed RESET, key sheet with default and cancel keys.
- General > Appearance picker. HIG Settings warns against "redundant versions" of system settings, but the tour and the reset tests depend on it and it is harmless. It only gains a header in A1.
- Settings pages living in the workspace sidebar, with Command-Comma jumping to General.
- Light and dark parity. Every pair has the same layout at both sizes.
- Copy hygiene: no em dashes and no `Color.white` in the Swift sources.

## Dropped, with reasons

- "Toolbar mixes styles". Refuted. The shapes are system defaults. The real defect is the shared capsule (A3).
- "Checkerboard is loud, especially in light". Half refuted. Dark has the higher tile contrast in every measurement (A4).
- "Speaking blink makes its row taller". Refuted. Row pitch is an even 53 points. The wrap is cosmetic (A5).
- Secondary text contrast "fix" (3.95:1 in light). This is the system secondary label colour and it adapts under Increase Contrast. Measured values also shift with colour-profile handling. Only the narrow part survives: reasons a person must act on are not dimmed (A2, A5).
- `.quinary` fill for the checkerboard. Resulting contrast is unmeasured. An explicit opacity is safer (A4).
- `Section(isExpanded:)` for the Twitch box. Chevron behaviour in a grouped macOS form is unverified. A plain section or a leading `VStack` does the job (A2).
- Flexible sidebar width (`min:ideal:max`). It contradicts the documented fixed width and the cause of the narrow column is unknown (B1).
- Swapping the Emergency stop symbol to `stop.fill`. It would collide with the Stop glyph on the sample button. Marginal gain.
- Moving the "Idle" status into the "Offline rehearsal" line. Churn. A trailing transport status is a normal pattern.
- Stage background menu (Checkerboard, Dark, Green). Feature creep.
- Masking the saved Twitch client ID behind "Change...". The client ID is public.
- Announcing "Heard: <words>" to VoiceOver. Speech could reach a captured audio track. Privacy risk outweighs the gain.
- Removing Escape from the onboarding Back button. No evidence of harm.
- A "native measured contrast" table in the design system doc. Values depend on the runner's colour handling. Not stable enough to publish.
- Restyling the key and reset sheets with `Form` and toolbar placements. They already behave correctly.

## Suggested order

1. C1 with A2 (one Twitch change).
2. A3, then A1.
3. A4, A5, A6.
4. Owner answers B1 to B6. B1 and B3 are quick. B2 and B6 change behaviour and need tests.
5. Re-run the screenshot tour after each step and compare against this review.
