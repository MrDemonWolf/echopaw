//
//  DashboardView.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

enum WorkspacePage: String {
    case dashboard = "Dashboard"
    case character = "Character"
    case audio = "Output"
    case microphone = "Microphone"
    case apiKeys = "API keys"
    case twitch = "Twitch"
    case general = "General"

    static let settings: [Self] = [.audio, .microphone, .apiKeys, .twitch, .general]

    var symbol: String {
        switch self {
        case .dashboard: "rectangle.grid.2x2"
        case .character: "pawprint"
        case .audio: "speaker.wave.2"
        case .microphone: "mic"
        case .apiKeys: "key"
        case .twitch: "bubble.left.and.bubble.right"
        case .general: "gearshape"
        }
    }
}

/// The workspace pane toggles. The View menu reads them while the workspace window is the focused scene, so its
/// commands run the same actions as the toolbar buttons, including the sidebar path that keeps the window size.
struct WorkspacePanes {
    let sidebarTitle: String
    /// Nil on pages without an inspector.
    let inspectorTitle: String?
    let toggleSidebar: @MainActor () -> Void
    let toggleInspector: @MainActor () -> Void
}

extension FocusedValues {
    @Entry var workspacePanes: WorkspacePanes?
}

struct DashboardView: View {
    static let windowID = "dashboard"

    @Bindable var session: PreviewSession
    let mic: LocalMicrophone
    @Binding var destination: WorkspacePage
    let isResetting: Bool
    let resetApp: () async throws -> Void
    /// The streamer's choice. The inspector shows only while the page also has room for it, see `showsInspector`.
    @SceneStorage("characterInspector") private var inspector = true
    @State private var columns: NavigationSplitViewVisibility = .all
    /// Set on toggle and synced from `columns`, which SwiftUI updates when AppKit collapses the item, as on a divider drag.
    /// Do not write `columns` on the AppKit path, because that resizes the window.
    @State private var sidebarCollapsed = false
    /// Whether the detail column is at least `CharacterView.inspectorMinimumPageWidth` wide, measured on every page so
    /// Character knows on arrival. False until the first layout, so the inspector never makes a page wider than the
    /// window it opens in. It changes only when the width crosses the threshold, so a live resize does not redraw the
    /// page on every frame.
    @State private var hasRoomForInspector = false

    var body: some View {
        // Follow WolfWave Settings: keep the toggle in the detail toolbar during sidebar collapse.
        NavigationSplitView(columnVisibility: $columns) {
            // Order matters: the column width must come after the toolbar removal. With the width first, the 2026-12-16
            // tour drew the sidebar about 148 points wide, and an offscreen probe on macOS 27.0.1 drew 144 with no
            // maximum. In this order the probe drew 176, kept the system toggle removed and kept the window width
            // through a collapse (design review round 2, C3).
            sidebar
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(EP.sidebarWidth)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: Bool.self) { $0.size.width >= CharacterView.inspectorMinimumPageWidth } action: {
                    hasRoomForInspector = $0
                }
                .navigationTitle(destination.rawValue)
                .toolbar {
                    // The View menu owns Control-Command-S and Control-Command-I, so these buttons carry no shortcut.
                    ToolbarItem(placement: .navigation) {
                        Button(sidebarTitle, systemImage: "sidebar.leading", action: toggleSidebar)
                            .labelStyle(.iconOnly)
                            .help(sidebarTitle + " (⌃⌘S)")
                            .accessibilityLabel(sidebarTitle)
                            .accessibilityIdentifier("workspace.sidebarToggle")
                    }
                    // Primary action items line up in the order written at the trailing end (offscreen window, macOS
                    // 27.0.1, 2026-12-16), so Emergency stop is the last item, in one place, on every page, and a
                    // streamer who reaches for it by habit never presses another control. An item that comes and goes
                    // sits first: the others are pinned to the trailing end, so when it goes, nothing slides into its
                    // place. Until 2026-12-16 the inspector toggle sat just before the microphone stop, so when
                    // listening stopped it slid into the stop's place, under the second click of a double click
                    // (design review round 2, C2). Each item gets its own capsule, so a layout control does not share
                    // one with a safety action.
                    if mic.state != .off {
                        ToolbarItem(placement: .primaryAction) {
                            Button(ListeningButton.variant(for: mic.state).title, systemImage: "mic.fill", action: mic.stop)
                                .labelStyle(.iconOnly)
                                .help(ListeningButton.stopHelp)
                        }
                        if #available(macOS 26, *) {
                            ToolbarSpacer(.fixed, placement: .primaryAction)
                        }
                    }
                    if destination == .character {
                        ToolbarItem(placement: .primaryAction) {
                            Button(inspectorTitle, systemImage: "sidebar.trailing", action: toggleInspector)
                                .labelStyle(.iconOnly)
                                .help(inspectorHelp)
                                .accessibilityLabel(inspectorTitle)
                                .accessibilityIdentifier("workspace.inspectorToggle")
                        }
                        if #available(macOS 26, *) {
                            ToolbarSpacer(.fixed, placement: .primaryAction)
                        }
                    }
                    // Emergency stop never turns into Resume, so a fast double click cannot stop and then resume.
                    // Resume lives in the stopped banner and the Session menu.
                    ToolbarItem(placement: .primaryAction) {
                        Button("Emergency stop", systemImage: "stop.circle", action: session.emergencyStop)
                            .labelStyle(.titleAndIcon)
                            .disabled(session.isStopped)
                            // Only Dashboard and Character show the banner, so the help names every way back.
                            .help(session.isStopped
                                ? "Stopped. Resume from Dashboard, Character or Session > Resume."
                                : "Stop the session immediately (⇧⌘K)")
                    }
                }
        }
        // Experiment, design review round 2, B1: on the 2026-12-16 tour, switches and the sidebar selection drew Blue
        // 600 but Play sample line drew system blue (0,122,255) in light and dark. The control accent follows the
        // person's own accent choice, so this never forces Blue 600 on anyone. Two offscreen probes on macOS 27.0.1
        // disagreed on what it returns under Multicolor, so the next CI tour samples Play sample line at (190, 584)
        // before Quick Start and the gallery get the same tint. A headless render on macOS 27.0.1 (2026-12-16) also
        // drew every bordered button's label in Blue 600 on a tinted fill, 3.37:1 in dark, so check those as well.
        .tint(Color(nsColor: .controlAccentColor))
        .frame(minWidth: EP.workspaceMinWidth, maxWidth: EP.workspaceMaxWidth,
               minHeight: EP.workspaceMinHeight, maxHeight: EP.workspaceMaxHeight)
        .focusedSceneValue(\.workspacePanes, WorkspacePanes(
            sidebarTitle: sidebarTitle,
            inspectorTitle: destination == .character ? inspectorTitle : nil,
            toggleSidebar: toggleSidebar,
            toggleInspector: toggleInspector
        ))
        .onChange(of: columns) { _, visibility in sidebarCollapsed = visibility == .detailOnly }
        // One confirmation for both Change character and the Character menu, shown on any page.
        .confirmationDialog("Remove imported character?", isPresented: $session.isConfirmingCharacterRemoval) {
            Button("Remove character", role: .destructive, action: session.removeImportedCharacter)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("EchoPaw will delete the imported character and its art from this Mac, and the starter wolf takes its place. Your original files stay where they are.")
        }
    }

    private var sidebarTitle: String { sidebarCollapsed ? "Show Sidebar" : "Hide Sidebar" }

    /// Below `CharacterView.inspectorMinimumPageWidth` the inspector collapses by itself and the stage takes the page,
    /// without resizing the window. The streamer's choice stays saved, so the inspector comes back when the page grows.
    private var showsInspector: Bool { inspector && hasRoomForInspector }
    private var inspectorTitle: String { showsInspector ? "Hide Inspector" : "Show Inspector" }
    private var inspectorHelp: String {
        inspectorTitle + " (⌃⌘I)" + (showsInspector || hasRoomForInspector ? "" : ". " + Self.sidebarMakesRoom)
    }

    /// Help for Show Inspector on a page too narrow for it beside the sidebar.
    static let sidebarMakesRoom = "The sidebar hides to make room."

    /// Below the threshold the stage and the inspector do not both fit beside the sidebar, so showing the inspector
    /// hides the sidebar, through the same AppKit path as the sidebar button, which keeps the window size. Covering
    /// the stage was ruled out because the inspector would hide Change character and the stopped banner's Resume, and
    /// a narrower stage because the still-off row needs 296 points there and would get 283 at the minimum window on
    /// the macOS 26 runner (measured 2026-12-16). Showing the sidebar again collapses the inspector by the same rule.
    private func toggleInspector() {
        guard !showsInspector else {
            inspector = false
            return
        }
        inspector = true
        if !hasRoomForInspector { setSidebarCollapsed(true) }
    }

    private func toggleSidebar() {
        setSidebarCollapsed(!(sidebarItem?.isCollapsed ?? (columns == .detailOnly)))
    }

    private func setSidebarCollapsed(_ collapsed: Bool) {
        if let sidebar = sidebarItem {
            sidebar.collapseBehavior = .useConstraints
            sidebar.isCollapsed = collapsed
            sidebarCollapsed = sidebar.isCollapsed
        } else {
            columns = collapsed ? .detailOnly : .all
            sidebarCollapsed = collapsed
        }
    }

    /// The workspace window's AppKit sidebar item, which collapses inside the window without resizing it. Nil if
    /// SwiftUI stops hosting the split view this way, and then the toggles fall back to `columns`.
    private var sidebarItem: NSSplitViewItem? {
        func splitController(in view: NSView) -> NSSplitViewController? {
            if let split = view as? NSSplitView, let controller = split.delegate as? NSSplitViewController,
               controller.splitViewItems.first?.behavior == .sidebar { return controller }
            for child in view.subviews {
                if let controller = splitController(in: child) { return controller }
            }
            return nil
        }
        guard let view = NSApp.windows.first(where: { $0.identifier?.rawValue == Self.windowID })?.contentView
        else { return nil }
        return splitController(in: view)?.splitViewItems.first
    }

    private var sidebar: some View {
        List(selection: $destination) {
            Section {
                pageLink(.dashboard)
                pageLink(.character)
            }
            Section("Stream") {
                pageLink(.audio)
                pageLink(.microphone)
            }
            Section("Connections") {
                pageLink(.twitch)
                pageLink(.apiKeys)
            }
            Section("App") { pageLink(.general) }
        }
        .listStyle(.sidebar)
    }

    private var detail: some View {
        Group {
            switch destination {
            case .dashboard:
                SessionDashboard(session: session, chooseOutput: { destination = .audio },
                                 tryTalk: { destination = .microphone },
                                 openCharacter: { destination = .character })
            case .character:
                CharacterView(session: session, inspector: Binding(get: { showsInspector }, set: { inspector = $0 }),
                              chooseOutput: { destination = .audio })
            case .audio: AudioPreferences(session: session)
            case .microphone:
                Form { MicrophonePreferences(mic: mic, session: session, chooseOutput: { destination = .audio }) }
            case .apiKeys: ProviderPreferences(session: session)
            case .twitch: TwitchPreferences()
            case .general: GeneralPreferences(isResetting: isResetting, resetApp: resetApp)
            }
        }
        .formStyle(.grouped)
        // The Dashboard state line and listening button read the microphone from here.
        .environment(mic)
    }

    private func pageLink(_ page: WorkspacePage) -> some View {
        Label(page.rawValue, systemImage: page.symbol).tag(page)
    }
}

struct SessionDashboard: View {
    let session: PreviewSession
    let chooseOutput: () -> Void
    let tryTalk: () -> Void
    let openCharacter: () -> Void
    @State private var showsActivity = false

    var body: some View {
        VStack(alignment: .leading, spacing: StageLayout.spacing) {
            StageHeader(title: session.character?.name ?? "Character preview") {
                // The stopped banner below reports a stop, so this line keeps naming what is off. The chat symbol is
                // the one the Twitch page uses; SF Symbols has no slashed chat bubble, so the words say off. The
                // system catalog lists it from macOS 10.15 (checked 2026-12-16). VoiceOver reads only the words.
                Label(PreviewSession.modeLabel, systemImage: "bubble.left.and.bubble.right")
            } trailing: {
                Button(session.captureActionTitle, systemImage: "macwindow.on.rectangle",
                       action: DoubleClickGuard.guarded(turnsOff: session.isCaptureVisible, session.toggleCapture))
                    .help("Show or hide the separate mascot window for OBS (⇧⌘O)")
                    .disabled(session.character == nil || session.isStopped)
            } detail: {
                SessionStateLine(session: session)
            }

            StopNotices(session: session, showsStates: false)

            if session.savedCharacterFailedToLoad {
                savedCharacterNotice
            }

            PreviewSurface(session: session)

            SessionControls(session: session, tryTalk: tryTalk)
                .padding(.vertical, EP.space1)

            Divider()
            HStack(spacing: EP.space3) {
                AudioDestination(audio: session.audio, chooseOutput: chooseOutput)
                Spacer(minLength: 0)
                if !session.activityLog.isEmpty {
                    Button("Recent activity", systemImage: "clock.arrow.circlepath") {
                        showsActivity.toggle()
                    }
                    .labelStyle(.iconOnly)
                    .help("Show the last five actions")
                    .popover(isPresented: $showsActivity) {
                        VStack(alignment: .leading, spacing: EP.space2) {
                            Text("Recent activity").font(.headline).accessibilityAddTraits(.isHeader)
                            // The time stays its own element, so VoiceOver and UI tests still find each action by name.
                            ForEach(session.activityLog) { entry in
                                HStack(spacing: EP.space3) {
                                    Text(entry.event)
                                    Spacer(minLength: EP.space3)
                                    Text(entry.date, style: .time)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(EP.space4)
                    }
                }
            }
            if let error = session.audio.lastError {
                NoticeLabel(error)
                    .wrapsInFull()
            }
        }
        .padding(StageLayout.margin)
        // Notices fade and the stage and controls slide (design review round 2, B9). Stop and mute stay instant, so
        // the stopped banner, and the still-off row that takes its place on Resume, appear at once.
        .withoutMotion(when: session.isStopped)
        .withoutMotion(when: session.isMuted)
        .motion(value: session.savedCharacterFailedToLoad)
        .motion(value: session.audio.lastError)
        .motion(value: session.stillOffAfterResume.isEmpty)
    }

    private var savedCharacterNotice: some View {
        HStack(spacing: EP.space3) {
            NoticeLabel("Your saved character could not be opened, so the starter wolf is filling in. Open Character to import it again or remove it.")
                .wrapsInFull()
                .accessibilityIdentifier("dashboard.characterError")
            Spacer(minLength: 0)
            Button("Open Character", action: openCharacter)
                .fixedSize()
                .help("Go to Character to fix the saved character")
        }
    }
}

/// The control row under the stage: Play sample line, Mute speech, Start listening when a microphone is in the
/// environment, and Try Talk… on the Dashboard, with the Playback status at the trailing edge.
struct SessionControls: View {
    let session: PreviewSession
    var tryTalk: (() -> Void)? = nil

    var body: some View {
        PlaybackControlRow(status: session.playbackLabel, isBlocked: session.playbackIsBlocked) {
            SessionPlaybackButtons(session: session, tryTalk: tryTalk)
        }
    }
}

/// Puts the Playback status on the buttons' line where the longest status fits, and on a line of its own where it does
/// not. The status keeps the width of the longest one, so the row picks one layout for a window width and keeps it as
/// the status changes. Before, at the minimum window the row moved up 24 points whenever Idle became Mouth movement,
/// so the buttons moved under the pointer as the streamer spoke, and the stage shrank (final check, 2026-12-16).
struct PlaybackControlRow<Buttons: View>: View {
    let status: String
    /// Stopped, Muted and Output not connected explain why the buttons beside them are dimmed, so they keep full
    /// contrast.
    let isBlocked: Bool
    @ViewBuilder var buttons: Buttons

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: EP.space3) {
                // Fixed, so the stack cannot squeeze the buttons onto two lines beside the status.
                buttons
                    .fixedSize()
                Spacer(minLength: EP.space2)
                statusLabel(alignment: .trailing)
            }
            // Here the buttons get the page width, and `ControlLines` wraps them where one line does not fit it.
            VStack(alignment: .leading, spacing: EP.space2) {
                buttons
                statusLabel(alignment: .leading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Every status is drawn hidden, as `SteadyLabel` does for titles, and only the shown one reaches VoiceOver.
    private func statusLabel(alignment: Alignment) -> some View {
        ZStack(alignment: alignment) {
            ForEach(PreviewSession.playbackLabels, id: \.self) { label in
                Text(label)
                    .hidden()
                    .accessibilityHidden(true)
            }
            Text(status)
                .foregroundStyle(isBlocked ? HierarchicalShapeStyle.primary : .secondary)
                .accessibilityLabel("Playback")
                .accessibilityValue(status)
        }
        .font(.callout)
        .fixedSize()
    }
}

/// The buttons of the control row.
struct SessionPlaybackButtons: View {
    let session: PreviewSession
    var tryTalk: (() -> Void)? = nil
    @Environment(LocalMicrophone.self) private var mic: LocalMicrophone?

    var body: some View {
        ControlLines(spacing: EP.space2) {
            TalkingButton(session: session)
            MuteSpeechButton(session: session)
            // Listening is the start-of-stream action, so it sits here as well as on Microphone (design review
            // round 2, C4).
            if let mic {
                ListeningButton(mic: mic, session: session)
            }
            if let tryTalk {
                // Microphone can open with Hold to Talk under the pointer, so the page change goes through the double
                // click guard too. Then Hold to Talk ignores a click made before the page change ran, and every later
                // click of a fast burst on Try Talk…, however late a busy main thread hands it over.
                Button("Try Talk…", systemImage: "mic", action: DoubleClickGuard.guarded(tryTalk))
                    .help("Open Microphone to try Talk")
            }
        }
        .controlSize(.large)
    }
}

/// Lays its buttons out on one line where they fit, and otherwise on two lines, the first half on top, each button at
/// its own width. At the 740-point minimum window the Dashboard's four buttons need 573 points on one line and the
/// page has 524 on the macOS 26 runner (design review round 2, C2), so they take two lines there: Play sample line
/// and Mute speech, then Start listening and Try Talk…. The buttons keep steady widths, so the row picks one layout
/// for a page width and keeps it. Never more than two lines, so the zero size proposal the split view measures gives
/// a known height rather than one button per line.
struct ControlLines: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let lines = lines(of: sizes, width: proposal.width)
        let width = lines.map { lineWidth(sizes[$0]) }.max() ?? 0
        let heights = lines.map { sizes[$0].map(\.height).max() ?? 0 }
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(lines.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY
        for line in lines(of: sizes, width: proposal.width) {
            let height = sizes[line].map(\.height).max() ?? 0
            var x = bounds.minX
            for index in line {
                subviews[index].place(at: CGPoint(x: x, y: y + (height - sizes[index].height) / 2),
                                      proposal: ProposedViewSize(sizes[index]))
                x += sizes[index].width + spacing
            }
            y += height + spacing
        }
    }

    /// One line when no width is given or one line fits it, otherwise two.
    private func lines(of sizes: [CGSize], width: CGFloat?) -> [Range<Int>] {
        guard sizes.count > 1, let width, lineWidth(sizes[...]) > width else { return [sizes.indices] }
        let split = (sizes.count + 1) / 2
        return [0..<split, split..<sizes.count]
    }

    private func lineWidth(_ sizes: ArraySlice<CGSize>) -> CGFloat {
        sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(sizes.count - 1, 0))
    }
}

private struct AudioDestination: View {
    let audio: PreviewAudio
    let chooseOutput: () -> Void

    private var deviceName: String { audio.selectedOutputLabel }

    var body: some View {
        Button(action: chooseOutput) {
            HStack(spacing: EP.space2) {
                Image(systemName: "hifispeaker")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Audio output").font(.caption).foregroundStyle(.secondary)
                    Text(deviceName)
                        .font(.body.weight(.medium))
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Choose output: " + deviceName)
        // The name matches the visible caption and the hint says where the button goes (design review round 2, A10).
        .accessibilityLabel("Audio output")
        .accessibilityValue(deviceName)
        .accessibilityHint("Opens Output")
        .accessibilityIdentifier("dashboard.audioOutput")
    }
}

#if DEBUG
// The Dashboard stage in each fixed state. The full window needs the provider keys, Twitch and the stop shortcut, so
// these draw the stage alone, at the default window's detail size.
#Preview("Dashboard") { DashboardStagePreview(.ready) }
#Preview("Dashboard, stopped") { DashboardStagePreview(.stopped) }
#Preview("Dashboard, after Resume") { DashboardStagePreview(.resumed) }
#Preview("Dashboard, muted") { DashboardStagePreview(.muted) }
#Preview("Dashboard, output missing") { DashboardStagePreview(.missingOutput) }

private struct DashboardStagePreview: View {
    let fixture: PreviewFixture

    init(_ state: PreviewFixture.State) { fixture = PreviewFixture(state) }

    var body: some View {
        SessionDashboard(session: fixture.session, chooseOutput: {}, tryTalk: {}, openCharacter: {})
            .previewFixture(fixture)
            .frame(width: 764, height: 620)
    }
}
#endif
