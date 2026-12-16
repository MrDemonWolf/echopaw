# EchoPaw design system

See the [light appearance screenshot](../onboarding/screenshots/design-system-light.png) for the palette and component examples in the docs.

The [shared stylesheet](../../design-system/tokens.css) is the source for the docs and generated native tokens. See the [native component catalog and generation commands](../../design-system/README.md). Native menus and form controls use platform styling. The [public examples](../../apps/docs/src/content/docs/reference/design-system.mdx) use the same palette.

## Foundations

| Foundation | Use |
| --- | --- |
| Color | Navy 900 `#0A1633`, Navy 800 `#0D2A56`, Navy 700 `#0D4D8C`, Blue 600 `#1178B8`, Blue 500 `#1795D2`, Blue 400 `#3AAEE3`. Use darker navy for copy, bright blue as an accent, and off-white surfaces in light appearance. The native control accent is Blue 600: white labels on it measure 4.77:1, against 3.35:1 on Blue 500 and 2.52:1 on Blue 400. Status colors are functional and carry text labels. |
| Typography | Montserrat 600–700 for branded headings. In the docs and on the web, Roboto 400–700 sets branded reading and examples. The native app uses Montserrat only for display headings, such as the character name and setup step titles, and the system font for everything else: body copy, menus, controls, status items and settings forms. The app bundles no Roboto. The owner chose this on December 16, 2026, following [Apple branding guidance](https://developer.apple.com/design/human-interface-guidelines/branding) to pair a custom headline font with system body text. Use tabular numerals for time and costs without changing body font. |
| Spacing | Base scale 4, 8, 12, 16 and 24. Prefer 8–12 between related controls and 16–24 between sections. Measure native UI in points and the docs in rem relative to the user's base size. Let labels wrap. |
| Corners | Approximate 8 for controls, 16 for panels and 24 for feature surfaces in branded custom UI. In SwiftUI, use the platform control style for standard controls. |
| Motion | Use a 150 ms transition where movement explains a change. With Reduce Motion, use an instant change and keep the same state label. Reduce Motion also pauses automatic blinks in the in-app preview, and Preview blink still works. The OBS mascot window is broadcast content, so it follows only the Auto-blink switch. Stop and mute apply immediately irrespective of animation. |
| Icon and art | Use SF Symbols for familiar native actions with readable labels. The [app icon and transparent logo](../../assets/icons/README.md) share a howling wolf profile and blue speech bubble. A character pack preview reflects the user's own artwork or a clearly identified demo. |

## Native semantic roles

| Role | Mapping and behavior |
| --- | --- |
| Window, raised surface | Use window and control background roles in ordinary native regions. Apply `--ep-surface` and `--ep-surface-raised` direction to branded content or when a custom view needs controlled contrast. |
| Text, secondary text | Use primary and secondary system labels for common scenes. For branded surfaces, pair `--ep-text` and `--ep-text-secondary` with the intended surface in each appearance. |
| Accent, link and focus | The app sets Blue 600 as its global accent with the `AccentColor` asset, which the token generator writes, so native controls and selection carry it without `.tint` calls. macOS applies an app accent only while the person's accent setting is Multicolor, so their own choice still wins ([Apple color guidance](https://developer.apple.com/design/human-interface-guidelines/color), checked December 16, 2026). Keep visible system focus rings. In custom areas, use `--ep-action-bg` with `--ep-action-text` and `--ep-action-border`; links use `--ep-link` and an underline in prose. Use `--ep-focus` with clear separation from the adjacent surface. |
| Boundary and state | Use `--ep-border` for essential custom control boundaries. Use `--ep-ready-*`, `--ep-pending-*`, and `--ep-error-*` in text-labelled outcomes. Add icons only when they improve scanning. |
| Emergency action | Use `--ep-stop-*` in custom branded views. Native app supplies a labelled **Emergency stop** command with a command-menu and optional menu bar path. Keep it separate from ordinary deletion, mute, and AI pause. |

## Component states

| State | Criterion | Treatment |
| --- | --- | --- |
| Resting | Control can run now | One primary action per task. Use a secondary action for deliberate alternatives such as changing output. |
| Hover, pressed, focus | pointer, activation or keyboard focus | Keep native feedback in native controls. Custom controls preserve fill or outline contrast and add a visible focus ring. Focus never depends on hover. |
| Selected or enabled | Current persisted choice | Use persistent selection text, native checkmarks or an accessible pressed/checked value. Pending changes remain distinguishable from saved choices. |
| Verifying | Work in progress | Name the check, retain prior settings, and give Cancel where it can safely stop. Treat provider timeouts as an explicit state. |
| Ready | The relevant check passed | Report what passed, such as **Audio output verified**. Keep Preview, role authorization and actual broadcast status explicit. |
| Needs attention | User action can unblock work | Give a concise cause and one nearby action such as **Choose another output**. Offer Retry only when meaningful. Keep previously valid settings. |
| Unavailable | Required permission, information or device is absent | Give a reason next to the disabled control and link to its recovery if available. Maintain readable labels at every contrast setting. |
| Stopped | Emergency action has latched | Confirm current output state with **Stopped** text and announce one change. Discard queued work. Resume is a separate action requiring safe current conditions. |

## Contrast and verification

Static sRGB contrast ratios are rounded to two decimal places. Native materials, actual font weight and system accent selections need independent validation.

| Pair | Light | Dark |
| --- | ---: | ---: |
| Main text on page background | 16.77:1 | 14.50:1 |
| Secondary text on page background | 7.03:1 | 9.40:1 |
| Link on page background | 8.02:1 | 12.22:1 |
| Primary button text on bright blue | 7.10:1 | 7.10:1 |
| Required control border against raised background | 4.20:1 | 4.39:1 |
| Primary button boundary against raised background | 7.71:1 | 6.68:1 |
| Focus ring against raised background | 7.71:1 | 6.68:1 |
| Ready label on Ready fill | 7.06:1 | 8.01:1 |
| Verifying label on Verifying fill | 7.02:1 | 7.58:1 |
| Error label on Error fill | 7.84:1 | 7.64:1 |
| Emergency stop text on button fill | 8.72:1 | 10.65:1 |

- [ ] For custom views, meet WCAG AA equivalents for text and significant control boundaries. Check focus indicators against both the adjacent surface and selected control.
- [ ] Use macOS keyboard traversal, VoiceOver and Voice Control for all settings, menus, emergency commands and alternate numerical character placement controls.
- [ ] Test light/dark, Increase Contrast, Reduce Motion, zoomed text, and a narrow window. Try recovery states and stop while a fixture reaction is active.
- [ ] Confirm status, error, and selection meaning without color, sound, or animation. Rate-limit spoken status announcements and avoid announcing every meter tick.

[Apple accessibility guidance](https://developer.apple.com/design/human-interface-guidelines/accessibility) · [Apple macOS design guidance](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos) · [W3C contrast minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) · [W3C non-text contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html) · [Screen map](../onboarding/screen-map.md)

## Rehearsal dashboard

The Dashboard keeps the OBS window action beside the character name. The rounded, inset checkerboard identifies the editor preview. Updated December 16, 2026: in light appearance it sits on the off-white `EP.paper` base, not pure white, and its 16-point tiles stay quiet at about 1.08:1 in light and 1.10:1 in dark. Playback, speech mute and the microphone rehearsal sit below it. The output row opens device settings and exposes the selected device to VoiceOver. Recent activity opens on request, so new events do not change the height of the preview.

Reviewed December 1, 2026. EchoPaw follows WolfWave’s grouped native sidebar and its practice of keeping a setting beside its current state. The audio row also follows SoundSource’s practice of showing the selected output alongside its controls. Character artwork and poses live in the inspector, following the distinction between character and application settings in veadotube mini. [WolfWave sidebar](https://github.com/MrDemonWolf/wolfwave/blob/5842393bab1604d892c173a44aeabb766c2b802f/apps/native/WolfWave/Views/SettingsSidebarView.swift) · [Apple sidebar guidance](https://developer.apple.com/design/human-interface-guidelines/sidebars) · [Apple toolbar guidance](https://developer.apple.com/design/human-interface-guidelines/toolbars) · [SwiftUI adaptive layouts](https://developer.apple.com/documentation/swiftui/viewthatfits) · [SoundSource device controls](https://www.rogueamoeba.com/support/manuals/soundsource/?page=system-devices) · [veadotube mini](https://veado.tube/docs/usage/mini/)

The November 20, 2026 pass used the preview and transport placement in [Riverside](https://mobbin.com/screens/5f2ce98e-e3ac-4746-a64f-b1bc76d4f1cc) and [VEED](https://mobbin.com/screens/ed45c8a5-f3a0-4fe0-a1ce-9f625a0be353), alongside the [OBS rehearsal workflow](https://obsproject.com/kb/quick-start-guide). See the [running EchoPaw dashboard](../onboarding/screenshots/rehearsal-dashboard.png).

EchoPaw follows WolfWave’s grouped native list and fixed-width sidebar. One toolbar control shows and hides the list while the active page fills the available space. Command-Comma opens settings in the same window. [WolfWave settings source](https://github.com/MrDemonWolf/wolfwave/blob/2a9629d497b12b14ee4a357b6b4519749f95143d/apps/native/WolfWave/Views/SettingsView.swift) · [Apple sidebar guidance](https://developer.apple.com/design/human-interface-guidelines/sidebars)

Reviewed December 2, 2026 at `7641109`. The workspace is a `NavigationSplitView` with a 176-point sidebar column (`EP.sidebarWidth`) and a detail column, in a window with the unified toolbar style. The system sidebar button is removed. EchoPaw’s own sidebar button sits in the detail toolbar, as in WolfWave Settings, so it stays in place while the sidebar is hidden. Control-Command-S runs the same action. The workspace keeps sidebar visibility separate from the selected page. Measured December 16, 2026 in the tour screenshots from the hosted macOS 26 runner: the column drew about 148 points wide at both the 940-point default and the 864-point minimum window, so the 176-point width was not applied. Updated December 16, 2026: the cause is modifier order. With `.navigationSplitViewColumnWidth` before `.toolbar(removing: .sidebarToggle)`, an offscreen probe on macOS 27.0.1 drew 144 points with no maximum. With the toolbar removal first, it drew 176 points, the system toggle stayed removed and the window kept its width through a collapse. The sidebar now uses that order, with a comment that the order matters, and the token stays 176 points (owner decision C3 in [design review round 2](../research/design-review-round-2-2026-12-16.md)). At the minimum window this gives the Character stage about 32 fewer points beside the inspector. The width on the macOS 26 runner still needs a check in the next tour.

On macOS 27.0.1, reopening the leading column through `columnVisibility` grew a 760-point test window to 937 points. To stop that sidebar jump, the button finds the window’s AppKit `NSSplitViewController`, sets the sidebar item’s `collapseBehavior` to `.useConstraints` and toggles `isCollapsed`. The detail pane then resizes inside the same window. If the controller is not found, the button falls back to `columnVisibility`. The workspace UI test checks that the window stays 864 points wide across toggles. [Dashboard source](../../apps/native/EchoPaw/Views/Dashboard/DashboardView.swift) · [SwiftUI navigation](https://developer.apple.com/documentation/swiftui/navigationsplitview) · [AppKit split view item](https://developer.apple.com/documentation/appkit/nssplitviewitem)

Updated December 15, 2026. The sidebar button’s title, help and accessibility label say Show Sidebar or Hide Sidebar. The button sets that state when it toggles the sidebar, and the view also syncs it from `columnVisibility`, which SwiftUI updates when AppKit collapses or expands the sidebar item, as on a divider drag. The view only reads `columnVisibility` on the AppKit path, so the window does not resize. Offscreen probes on macOS 27.0.1 showed `columnVisibility` change to `.detailOnly` after a direct `isCollapsed` toggle and after a divider drag, and back to `.all` when the item expanded. The workspace UI test asserts the label after each button and shortcut toggle. It passed on the hosted macOS 26 runner in run 49714834046 (`b4afee7`, December 15, 2026). No UI test drags the divider.

Updated December 16, 2026. **Emergency stop** shares a toolbar group only with the microphone stop button, and it never turns into Resume. While stopped it stays in place, disabled, and a **Rehearsal stopped** banner on Dashboard and Character carries **Resume preview**, so a fast double click cannot stop and then resume. On Character the inspector button is a separate trailing item after a fixed `ToolbarSpacer` on macOS 26 and later, so a layout toggle does not share a capsule with the safety action. The View menu lists **Show Sidebar** or **Hide Sidebar** (Control-Command-S) and **Show Inspector** or **Hide Inspector** (Control-Command-I). Both read the focused workspace through `focusedSceneValue` and run the toolbar actions, including the AppKit sidebar path above, so EchoPaw does not add the stock `SidebarCommands`. Menu bar and menu bar extra items use Title Case, and in-window buttons keep sentence case. [Apple toolbar guidance](https://developer.apple.com/design/human-interface-guidelines/toolbars) · [Apple menu guidance](https://developer.apple.com/design/human-interface-guidelines/menus) · [SwiftUI focused scene values](https://developer.apple.com/documentation/swiftui/view/focusedscenevalue(_:_:))

Character does not use SwiftUI’s `.inspector`. That modifier clipped the title bar and its controls, so it was removed on December 1, 2026. Character is an `HStack`: the preview fills the width, then a `Divider` and the settings form sit in a fixed 272-point pane (`EP.inspectorWidth`). An `HSplitView` was tried next, but its pane did not keep a stable width. The inspector toolbar button, titled **Show Inspector** or **Hide Inspector**, the matching View menu item and Control-Command-I show and hide the pane, and the window remembers the choice. Do not bring back `.inspector`, `HSplitView` or a plain `columnVisibility` toggle without rechecking the title bar and the window width. [Character source](../../apps/native/EchoPaw/Views/Character/CharacterView.swift)

Updated December 16, 2026. The Character inspector lists four image rows in pose order: Idle and Talking, then the optional Idle blink and Talking blink. Rows were chosen over a 2 × 2 grid because the 272-point pane cannot fit two columns of thumbnails, Choose buttons and filename lines. Each row keeps its role visible after a file is chosen, a footer says blink images are optional, and a disabled Apply images states its reason below it. A pending filename sits on a secondary line under the pose label, with the full filename available in help. Cancel and a prominent Apply images sit on the trailing side. Settings forms scroll. Twitch sign-in puts **Open Twitch to approve** first and keeps the device code hidden until **Show code**. [Apple’s layout guidance](https://developer.apple.com/documentation/SwiftUI/composing-custom-layouts-with-swiftui)
