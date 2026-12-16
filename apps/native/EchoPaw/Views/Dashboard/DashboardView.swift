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
    @SceneStorage("characterInspector") private var inspector = true
    @AppStorage(LocalMicrophone.Keys.followsVoice) private var followsVoice = true
    @State private var columns: NavigationSplitViewVisibility = .all
    /// Set on toggle and synced from `columns`, which SwiftUI updates when AppKit collapses the item, as on a divider drag.
    /// Do not write `columns` on the AppKit path, because that resizes the window.
    @State private var sidebarCollapsed = false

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
                    // Primary action items line up in the order written (offscreen window, macOS 27.0.1, 2026-12-16),
                    // so the inspector toggle comes first and Emergency stop is the last item, in one place, on every
                    // page. A streamer who reaches for the stop by habit never toggles the inspector instead. The
                    // toggle gets its own item, so a layout control does not share a capsule with the safety action.
                    if destination == .character {
                        ToolbarItem(placement: .primaryAction) {
                            Button(inspectorTitle, systemImage: "sidebar.trailing", action: toggleInspector)
                                .labelStyle(.iconOnly)
                                .help(inspectorTitle + " (⌃⌘I)")
                                .accessibilityLabel(inspectorTitle)
                                .accessibilityIdentifier("workspace.inspectorToggle")
                        }
                        if #available(macOS 26, *) {
                            ToolbarSpacer(.fixed, placement: .primaryAction)
                        }
                    }
                    // Emergency stop never turns into Resume, so a fast double click cannot stop and then resume.
                    // Resume lives in the stopped banner and the Session menu.
                    ToolbarItemGroup(placement: .primaryAction) {
                        if mic.state != .off {
                            Button(ListeningButton.variant(for: mic.state).title, systemImage: "mic.fill", action: mic.stop)
                                .labelStyle(.iconOnly)
                                .help(ListeningButton.stopHelp)
                        }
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
        .frame(minWidth: EP.workspaceMinWidth, maxWidth: EP.workspaceMaxWidth,
               minHeight: EP.workspaceMinHeight, maxHeight: EP.workspaceMaxHeight)
        .focusedSceneValue(\.workspacePanes, WorkspacePanes(
            sidebarTitle: sidebarTitle,
            inspectorTitle: destination == .character ? inspectorTitle : nil,
            toggleSidebar: toggleSidebar,
            toggleInspector: toggleInspector
        ))
        .onChange(of: columns) { _, visibility in sidebarCollapsed = visibility == .detailOnly }
        .onChange(of: session.isStopped) { _, stopped in
            if stopped {
                AccessibilityNotification.Announcement("Stopped. Resume when you are ready.").post()
            } else {
                // One announcement for Resume that names what is still off, here rather than in the row, which can
                // appear on two pages.
                let parts = StillOffRow.parts(session: session, mic: mic, followsVoice: followsVoice)
                AccessibilityNotification.Announcement(StillOffRow.announcement(for: parts)).post()
            }
        }
        // One confirmation for both Change character and the Character menu, shown on any page.
        .confirmationDialog("Remove imported character?", isPresented: $session.isConfirmingCharacterRemoval) {
            Button("Remove character", role: .destructive, action: session.removeImportedCharacter)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("EchoPaw will delete the imported character and its art from this Mac, and the starter wolf takes its place. Your original files stay where they are.")
        }
    }

    private var sidebarTitle: String { sidebarCollapsed ? "Show Sidebar" : "Hide Sidebar" }
    private var inspectorTitle: String { inspector ? "Hide Inspector" : "Show Inspector" }

    private func toggleInspector() {
        inspector.toggle()
    }

    private func toggleSidebar() {
        func splitController(in view: NSView) -> NSSplitViewController? {
            if let split = view as? NSSplitView, let controller = split.delegate as? NSSplitViewController,
               controller.splitViewItems.first?.behavior == .sidebar { return controller }
            for child in view.subviews {
                if let controller = splitController(in: child) { return controller }
            }
            return nil
        }
        if let view = NSApp.windows.first(where: { $0.identifier?.rawValue == Self.windowID })?.contentView,
           let sidebar = splitController(in: view)?.splitViewItems.first {
            sidebar.collapseBehavior = .useConstraints
            sidebar.isCollapsed.toggle()
            sidebarCollapsed = sidebar.isCollapsed
        } else {
            columns = columns == .detailOnly ? .all : .detailOnly
            sidebarCollapsed = columns == .detailOnly
        }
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
                CharacterView(session: session, inspector: $inspector, chooseOutput: { destination = .audio })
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
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .wrapsInFull()
            }
        }
        .padding(StageLayout.margin)
    }

    private var savedCharacterNotice: some View {
        HStack(spacing: EP.space3) {
            Label("Your saved character could not be opened, so the starter wolf is filling in. Open Character to import it again or remove it.",
                  systemImage: "exclamationmark.triangle")
                .font(.callout)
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
                buttons
                Spacer(minLength: EP.space2)
                statusLabel(alignment: .trailing)
            }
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
        HStack(spacing: EP.space2) {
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
        .fixedSize()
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
