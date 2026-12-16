//
//  WorkspaceLayoutTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-15.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI
import Testing
import os
@testable import EchoPaw

/// The workspace window sizes to its content, and its split view takes each column's minimum from a zero size proposal.
/// In CI run 49719650693 (2026-12-15) the saved character notice measured one character per line there, so the
/// dashboard was laid out 1801 pt tall and its header and Open Character button sat above the screen.
@MainActor
@Suite("Workspace minimum size")
struct WorkspaceLayoutTests {
    enum Notice: String, CaseIterable, Sendable {
        case savedCharacter, audioError, both
    }

    /// The detail column's width at the minimum window size with the sidebar shown. The Character inspector is
    /// collapsed there, so a page with the inspector only has to fit `CharacterView.inspectorMinimumPageWidth`.
    private static let detailWidth = EP.workspaceMinWidth - EP.sidebarWidth

    /// The narrowest page a Character layout gets: the threshold with the inspector, the minimum window without it.
    private static func characterPageWidth(inspector: Bool) -> CGFloat {
        inspector ? CharacterView.inspectorMinimumPageWidth : detailWidth
    }

    @Test("Dashboard notices fit the minimum window", arguments: Notice.allCases)
    func dashboardNoticesFit(_ notice: Notice) throws {
        let fixture = try Fixture(unreadableCharacter: notice != .audioError, missingOutput: notice != .savedCharacter)
        defer { fixture.remove() }
        let session = fixture.session
        try #require(session.savedCharacterFailedToLoad == (notice != .audioError))
        try #require((session.audio.lastError != nil) == (notice != .savedCharacter))

        let minimum = Self.minimumSize(of: SessionDashboard(session: session, chooseOutput: {}, tryTalk: {},
                                                            openCharacter: {}), in: fixture)
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.detailWidth)
    }

    @Test("The Character header error fits the minimum window", arguments: [true, false])
    func characterErrorFits(inspector: Bool) throws {
        let fixture = try Fixture(unreadableCharacter: true, missingOutput: false)
        defer { fixture.remove() }
        try #require(fixture.session.characterError != nil)

        let minimum = Self.minimumSize(of: CharacterView(session: fixture.session, inspector: .constant(inspector)),
                                       in: fixture)
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.characterPageWidth(inspector: inspector))
    }

    enum StoppedPage: String, CaseIterable, Sendable {
        case dashboard, characterWithInspector, characterWithoutInspector
    }

    /// The banner's message wraps, so it must not repeat the one character per line measurement above.
    @Test("The stopped banner fits the minimum window", arguments: StoppedPage.allCases)
    func stoppedBannerFits(_ page: StoppedPage) throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let session = fixture.session
        session.emergencyStop()
        try #require(session.isStopped)

        let minimum = switch page {
        case .dashboard:
            Self.minimumSize(of: SessionDashboard(session: session, chooseOutput: {}, tryTalk: {}, openCharacter: {}),
                             in: fixture)
        case .characterWithInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(true)), in: fixture)
        case .characterWithoutInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(false)), in: fixture)
        }
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.characterPageWidth(inspector: page == .characterWithInspector))
    }

    /// After Resume the still-off row lists all three parts, each with a button, and the OBS hint wraps. It takes the
    /// banner's place, so it must fit the minimum window too. Beside the inspector it is the widest content, and it
    /// sets `CharacterView.inspectorMinimumPageWidth`.
    @Test("The still-off row fits the minimum window", arguments: StoppedPage.allCases)
    func stillOffRowFits(_ page: StoppedPage) throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let session = fixture.session
        session.emergencyStop()
        session.resume()
        try #require(session.stillOffAfterResume == PreviewSession.SessionPart.allCases)

        let minimum = switch page {
        case .dashboard:
            Self.minimumSize(of: SessionDashboard(session: session, chooseOutput: {}, tryTalk: {}, openCharacter: {}),
                             in: fixture)
        case .characterWithInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(true)), in: fixture)
        case .characterWithoutInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(false)), in: fixture)
        }
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.characterPageWidth(inspector: page == .characterWithInspector))
    }

    /// Dashboard fills the eyebrow and detail lines and Character leaves them empty, so the shared header must keep its
    /// height either way, or the heading and the stage top move between the two pages (design review round 2, B10).
    @Test("The stage header keeps its height when its eyebrow and detail lines are empty")
    func stageHeaderKeepsEmptyLines() throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let filled = StageHeader(title: "Blue wolf") {
            Label(PreviewSession.modeLabel, systemImage: "bubble.left.and.bubble.right")
        } trailing: {
            Button("Show mascot window", systemImage: "macwindow.on.rectangle") {}
        } detail: {
            SessionStateLine(session: fixture.session)
        }
        let empty = StageHeader(title: "Blue wolf") {
            EmptyView()
        } trailing: {
            Menu("Change character") { Button("Import folder…") {} }.fixedSize()
        } detail: {
            EmptyView()
        }
        let width = Self.detailWidth - 2 * StageLayout.margin
        let filledHeight = Self.height(of: filled, width: width, in: fixture)
        #expect(filledHeight > 0)
        #expect(abs(filledHeight - Self.height(of: empty, width: width, in: fixture)) < 0.5)
    }

    /// Renders both pages at the detail size of the minimum window, then finds the heading, the first row of primary
    /// text, and the stage top, the first row of the light paper stage. Both must match across the two pages.
    @Test("The heading and the stage top sit at the same height on Dashboard and Character")
    func headingAndStageTopMatch() throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let session = fixture.session
        let size = CGSize(width: Self.detailWidth, height: EP.workspaceMinHeight)
        let dashboard = try Self.render(SessionDashboard(session: session, chooseOutput: {}, tryTalk: {},
                                                         openCharacter: {}), size: size, in: fixture)
        let character = try Self.render(CharacterView(session: session, inspector: .constant(false)), size: size,
                                        in: fixture)

        let margin = Int(StageLayout.margin)
        let dashboardHeading = try #require(Self.firstRow(in: dashboard, columns: margin..<(margin + 60), where: Self.isInk))
        let characterHeading = try #require(Self.firstRow(in: character, columns: margin..<(margin + 60), where: Self.isInk))
        #expect(dashboardHeading == characterHeading)
        let dashboardStage = try #require(Self.firstRow(in: dashboard, columns: 60..<61, where: Self.isPaper))
        let characterStage = try #require(Self.firstRow(in: character, columns: 60..<61, where: Self.isPaper))
        #expect(dashboardStage == characterStage)
        #expect(dashboardStage > dashboardHeading)
    }

    /// Final check, 2026-12-16: at the minimum window the Dashboard control row moved up 24 points when the Playback
    /// status went from Idle to Mouth movement, and back down when it returned, so Mute speech and Stop listening moved
    /// under the pointer while the streamer spoke. The row lays out once per width now, whatever the status says.
    @Test("The control row buttons stay put as the Playback status changes",
          arguments: [EP.workspaceMinWidth, 940])
    func controlRowIgnoresStatus(windowWidth: CGFloat) async throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let width = windowWidth - EP.sidebarWidth - 2 * StageLayout.margin
        var frames = [String: CGRect]()
        for status in ["Idle", MicrophonePreferences.featureName, "Playing sample line"] {
            try #require(PreviewSession.playbackLabels.contains(status))
            frames[status] = try await Self.buttonFrame(status: status, width: width, in: fixture)
        }
        let idle = try #require(frames["Idle"])
        for (status, frame) in frames {
            #expect(frame == idle, "Buttons with \(status) at a \(windowWidth)-point window")
        }
    }

    @Test("The control row keeps room for every Playback status")
    func playbackLabelsListEveryStatus() {
        let flags = [false, true]
        for stopped in flags {
            for available in flags {
                for muted in flags {
                    for playing in flags {
                        for mouthMoving in flags {
                            let label = PreviewSession.playbackLabel(isStopped: stopped, outputAvailable: available,
                                                                     isMuted: muted, isPlaying: playing,
                                                                     mouthMoving: mouthMoving)
                            #expect(PreviewSession.playbackLabels.contains(label), "\(label)")
                        }
                    }
                }
            }
        }
    }

    /// A streamer reaches for Emergency stop by habit, so it must not move between pages. Until the final check on
    /// 2026-12-16 the Character inspector toggle came after it and took its place at the trailing end. SwiftUI fills
    /// the toolbar of a window that is never shown, as it does the app's, so this measures the real toolbar items. At
    /// the minimum window the Character inspector is collapsed, so its toggle offers Show Inspector there.
    @Test("Emergency stop is the last toolbar item, in one place, on every workspace page",
          arguments: [(EP.workspaceMinWidth, "Show Inspector"), (940, "Hide Inspector")])
    func emergencyStopKeepsItsPlace(windowWidth: CGFloat, inspectorTitle: String) async throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        var places = [WorkspacePage: CGRect]()
        for page in [WorkspacePage.dashboard, .character] + WorkspacePage.settings {
            // The inspector toggle settles once the page has measured its width.
            let items = try await Self.toolbarItems(on: page, width: windowWidth, in: fixture) { items in
                page != .character || items.contains { $0.label == inspectorTitle }
            }
            guard !items.isEmpty else {
                withKnownIssue("SwiftUI filled no toolbar in a window that is never shown on this macOS") {
                    Issue.record("No toolbar items on \(page.rawValue)")
                }
                return
            }
            let stop = try #require(items.last, "\(page.rawValue) has toolbar items")
            #expect(stop.label == "Emergency stop", "The last item on \(page.rawValue) is \(stop.label)")
            places[page] = stop.frame
            if page == .character {
                #expect(items.contains { $0.label == inspectorTitle }, "Character offers \(inspectorTitle)")
            }
        }
        let dashboard = try #require(places[.dashboard])
        for (page, frame) in places {
            #expect(frame == dashboard, "Emergency stop on \(page.rawValue) at \(frame), on Dashboard at \(dashboard)")
        }
    }

    /// Before 2026-12-16 the inspector toggle sat just before the microphone stop, so when listening stopped, the
    /// toggle slid into the stop's place under the second click of a double click. A control that comes and goes now
    /// leads the trailing group, so the items after it stay put (design review round 2, C2).
    @Test("The microphone stop comes and goes without moving the toolbar items after it", arguments: [true, false])
    func microphoneStopMovesNothing(onCharacter: Bool) async throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let page = onCharacter ? WorkspacePage.character : .dashboard
        let quiet = try await Self.toolbarItems(on: page, width: 940, in: fixture)
        guard !quiet.isEmpty else {
            withKnownIssue("SwiftUI filled no toolbar in a window that is never shown on this macOS") {
                Issue.record("No toolbar items on \(page.rawValue)")
            }
            return
        }
        // Starting, held there by an access request that never answers, which is enough to show the stop button.
        let mic = LocalMicrophone(authorize: { await Self.neverAnswers() }, authorizeSpeech: { false },
                                  permissions: { .unknown }, discoverInputs: { [] }, preferences: fixture.preferences,
                                  worker: NoCapture()) { _ in }
        mic.startListening(followsVoice: true)
        defer { mic.stop() }
        try #require(mic.state == .starting)
        let stopTitle = ListeningButton.variant(for: mic.state).title
        let listening = try await Self.toolbarItems(on: page, width: 940, mic: mic, in: fixture) { items in
            items.contains { $0.label == stopTitle }
        }

        // Toolbar spacers carry no label.
        let primary = listening.filter { !$0.label.isEmpty && $0.label != "Hide Sidebar" }
        #expect(primary.first?.label == stopTitle, "The microphone stop leads the trailing items: \(primary.map(\.label))")
        for item in quiet where !item.label.isEmpty && item.label != "Hide Sidebar" {
            let moved = listening.first { $0.label == item.label }
            #expect(moved?.frame == item.frame, "\(item.label) moved from \(item.frame) to \(String(describing: moved?.frame))")
        }
    }

    /// The inspector collapses by itself where the page is narrower than its threshold and comes back where it is
    /// wider, and the window keeps its size through every change. The hosting controller here reports its minimum
    /// size, as the app's content-sized window does, so a page that needed more width than the window has would grow
    /// the window, as an offscreen probe of a 600-point window showed on 2026-12-16. The sidebar collapses the way the
    /// sidebar button does it, through AppKit. The still-off row is the widest content beside the inspector.
    @Test("The inspector collapses below its threshold without resizing the window")
    func inspectorCollapsesWithoutResizing() async throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        #expect(CharacterView.inspectorMinimumPageWidth > Self.detailWidth,
                "At the minimum window the inspector is collapsed beside the sidebar")
        #expect(CharacterView.inspectorMinimumPageWidth <= EP.workspaceMinWidth,
                "Hiding the sidebar always makes room for the inspector")

        try await Self.withWorkspace(on: .character, width: EP.workspaceMinWidth, reportsMinimumSize: true,
                                     in: fixture) { window, frameView in
            try await Self.waitForToolbar(of: window, in: frameView) { $0.contains("Show Inspector") }
            try await Self.settle(frameView)
            // The window takes the content's minimum size, so the workspace minimum is the token.
            let size = window.frame.size
            #expect(size.width == EP.workspaceMinWidth)
            let sidebar = try #require(Self.sidebarItem(in: frameView), "The workspace has an AppKit sidebar item")
            sidebar.collapseBehavior = .useConstraints
            sidebar.isCollapsed = true
            try await Self.waitForToolbar(of: window, in: frameView) { $0.contains("Hide Inspector") }
            #expect(window.frame.size == size, "Hiding the sidebar kept the window size")

            fixture.session.emergencyStop()
            fixture.session.resume()
            try await Self.settle(frameView)
            #expect(window.frame.size == size, "The still-off row beside the inspector kept the window size")
            #expect(window.contentMinSize.width == EP.workspaceMinWidth)

            sidebar.isCollapsed = false
            try await Self.waitForToolbar(of: window, in: frameView) { $0.contains("Show Inspector") }
            #expect(window.frame.size == size, "Showing the sidebar collapsed the inspector and kept the window size")
            #expect(window.contentMinSize.width == EP.workspaceMinWidth)
        }
        try await Self.withWorkspace(on: .character, width: 940, in: fixture) { window, view in
            try await Self.waitForToolbar(of: window, in: view) { $0.contains("Hide Inspector") }
        }
    }

    /// Every toolbar item that has a view, in toolbar order, once `ready` accepts them. Each frame is measured from the
    /// window's top trailing corner, where the trailing items are pinned, because the toolbar can arrive after the
    /// window takes its size and make one window 52 points taller than another (2026-12-16).
    private static func toolbarItems(on page: WorkspacePage, width: CGFloat, mic: LocalMicrophone? = nil,
                                     in fixture: Fixture,
                                     until ready: @escaping ([(label: String, frame: CGRect)]) -> Bool = { _ in true })
        async throws -> [(label: String, frame: CGRect)] {
        try await withWorkspace(on: page, width: width, mic: mic, in: fixture) { window, frameView in
            var items = [(label: String, frame: CGRect)]()
            for _ in 0..<50 {
                frameView.layoutSubtreeIfNeeded()
                let corner = CGPoint(x: frameView.bounds.maxX, y: frameView.bounds.maxY)
                items = (window.toolbar?.items ?? []).compactMap { item in
                    item.view.map { view in
                        let frame = frameView.convert(view.bounds, from: view)
                        return (item.label, CGRect(x: corner.x - frame.maxX, y: corner.y - frame.maxY,
                                                   width: frame.width, height: frame.height))
                    }
                }
                if items.contains(where: { $0.label == "Emergency stop" && $0.frame.width > 0 }), ready(items) { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            return items
        }
    }

    /// The workspace in a window that is never shown, with services that refuse the network and the microphone. The
    /// window carries the workspace identifier, so the sidebar button would find it as it finds the app's.
    private static func withWorkspace<Result>(on page: WorkspacePage, width: CGFloat, mic: LocalMicrophone? = nil,
                                              reportsMinimumSize: Bool = false, in fixture: Fixture,
                                              _ body: (NSWindow, NSView) async throws -> Result) async throws -> Result {
        let store = OfflineSecretStore()
        let offline: @Sendable (URLRequest) async throws -> Int = { _ in throw URLError(.notConnectedToInternet) }
        let mic = mic ?? LocalMicrophone(authorize: { false }, authorizeSpeech: { false }, permissions: { .unknown },
                                         discoverInputs: { [] }, preferences: fixture.preferences) { _ in }
        let keys = ProviderKeys(store: store, verification: ProviderKeyVerification(perform: offline),
                                rehearsal: BrainRehearsal { _ in throw URLError(.notConnectedToInternet) })
        let twitch = TwitchConnections(store: store, clientID: "eptestclient", defaults: fixture.preferences,
                                       api: TwitchOAuth { _ in throw URLError(.notConnectedToInternet) },
                                       pollSleep: { _ in try await Task.sleep(for: .seconds(3600)) })
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: EP.workspaceMinHeight),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier(DashboardView.windowID)
        window.toolbarStyle = .unified
        let controller = NSHostingController(rootView: DashboardView(
            session: fixture.session, mic: mic, destination: .constant(page), isResetting: false, resetApp: {}
        )
            .environment(keys)
            .environment(twitch)
            // Never started, so it registers no system-wide shortcut.
            .environment(StopShortcut(preferences: fixture.preferences) {})
            .defaultAppStorage(fixture.preferences))
        controller.sizingOptions = reportsMinimumSize ? .minSize : []
        controller.sceneBridgingOptions = .all
        window.contentViewController = controller
        // Setting the controller sizes the window to the view, so set the width again.
        window.setContentSize(CGSize(width: width, height: EP.workspaceMinHeight))
        defer {
            window.contentViewController = nil
            window.close()
        }
        let frameView = try #require(window.contentView?.superview, "The window has no frame view")
        return try await body(window, frameView)
    }

    /// Waits for the toolbar labels to satisfy `ready`, and fails if they never do.
    private static func waitForToolbar(of window: NSWindow, in frameView: NSView,
                                       until ready: ([String]) -> Bool) async throws {
        for _ in 0..<100 {
            frameView.layoutSubtreeIfNeeded()
            if ready((window.toolbar?.items ?? []).map(\.label)) { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("The toolbar reads \((window.toolbar?.items ?? []).map(\.label))")
    }

    /// A few layout passes and run loop turns, for observation and late layout.
    private static func settle(_ frameView: NSView) async throws {
        for _ in 0..<10 {
            frameView.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    /// The workspace's AppKit sidebar item, as the sidebar button finds it.
    private static func sidebarItem(in view: NSView) -> NSSplitViewItem? {
        if let split = view as? NSSplitView, let controller = split.delegate as? NSSplitViewController,
           controller.splitViewItems.first?.behavior == .sidebar {
            return controller.splitViewItems.first
        }
        return view.subviews.lazy.compactMap(sidebarItem).first
    }

    /// An access request that stays open until the test stops the microphone.
    private static func neverAnswers() async -> Bool {
        try? await Task.sleep(for: .seconds(3600))
        return false
    }

    /// Lays out the real control row buttons under a stage that takes the height left over, as the Dashboard does, in
    /// a window that is never shown, and returns where the buttons landed.
    private static func buttonFrame(status: String, width: CGFloat, in fixture: Fixture) async throws -> CGRect {
        let probe = FrameProbe()
        let page = VStack(spacing: StageLayout.spacing) {
            Color.clear.frame(maxHeight: .infinity)
            PlaybackControlRow(status: status, isBlocked: false) {
                SessionPlaybackButtons(session: fixture.session, tryTalk: {})
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("page")) } action: { probe.frame = $0 }
            }
        }
        .frame(width: width, height: 240)
        .coordinateSpace(.named("page"))
        .environment(fixture.mic)
        .defaultAppStorage(fixture.preferences)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 240), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }
        window.contentView = NSHostingView(rootView: page)
        for _ in 0..<100 where probe.frame == nil {
            window.contentView?.layoutSubtreeIfNeeded()
            if probe.frame == nil { try await Task.sleep(for: .milliseconds(10)) }
        }
        return try #require(probe.frame, "The buttons were never laid out")
    }

    private static func render(_ view: some View, size: CGSize, in fixture: Fixture) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light)
            .environment(fixture.mic)
            .defaultAppStorage(fixture.preferences))
        renderer.scale = 1
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    /// The first row, from the top, with a pixel in `columns` that matches.
    private static func firstRow(in bitmap: NSBitmapImageRep, columns: Range<Int>,
                                 where matches: (NSColor) -> Bool) -> Int? {
        (0..<bitmap.pixelsHigh).first { y in
            columns.contains { x in bitmap.colorAt(x: x, y: y).map(matches) ?? false }
        }
    }

    /// Primary label text in light appearance: nearly opaque and nearly black. Secondary text, such as the eyebrow
    /// line, draws at about half opacity and does not match.
    private static func isInk(_ color: NSColor) -> Bool {
        guard let rgb = color.usingColorSpace(.sRGB) else { return false }
        return rgb.alphaComponent > 0.7 && max(rgb.redComponent, rgb.greenComponent, rgb.blueComponent) < 0.3
    }

    /// The light stage: `EP.paper` and its quiet tiles, both opaque and blue-tinted.
    private static func isPaper(_ color: NSColor) -> Bool {
        guard let rgb = color.usingColorSpace(.sRGB) else { return false }
        return rgb.alphaComponent > 0.9 && rgb.blueComponent > 0.92 && rgb.blueComponent - rgb.redComponent > 0.03
    }

    private static func height(of view: some View, width: CGFloat, in fixture: Fixture) -> CGFloat {
        NSHostingController(rootView: view.environment(fixture.mic).defaultAppStorage(fixture.preferences))
            .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    /// Measures with the microphone and throwaway preferences the workspace window provides, so the Dashboard shows
    /// its state line, Start listening and the still-off row's listening part as in the app.
    private static func minimumSize(of view: some View, in fixture: Fixture) -> CGSize {
        NSHostingController(rootView: view.environment(fixture.mic).defaultAppStorage(fixture.preferences))
            .sizeThatFits(in: .zero)
    }
}

@MainActor
private struct Fixture {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawLayout-" + UUID().uuidString, directoryHint: .isDirectory)
    /// Keeps the plist under `root` instead of ~/Library/Preferences. See TestPreferences.
    var suite: String { TestPreferences.domain(in: root) }
    let preferences: UserDefaults
    let session: PreviewSession
    /// Never started, and it refuses access if anything asks.
    let mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { false }) { _ in }

    init(unreadableCharacter: Bool, missingOutput: Bool) throws {
        preferences = try #require(UserDefaults(suiteName: TestPreferences.domain(in: root)))
        let storage = root.appending(path: "Characters", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        if unreadableCharacter {
            try Data("not a character".utf8).write(to: storage.appending(path: "character.plist"))
        }
        if missingOutput { preferences.set("ep-test-missing-output", forKey: "outputDeviceUID") }
        session = PreviewSession(preferences: preferences, characterStorage: storage)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
        preferences.removePersistentDomain(forName: suite)
    }
}

/// Keeps nothing past the test and never touches the keychain.
private actor OfflineSecretStore: ConnectionSecretStore {
    private var items = [String: Data]()
    func read(_ account: String) -> Data? { items[account] }
    func write(_ data: Data, account: String) { items[account] = data }
    func remove(_ account: String) { items.removeValue(forKey: account) }
}

/// Stands in for the capture session, so no test here can open the microphone.
private struct NoCapture: MicrophoneCapture {
    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {
        Issue.record("A layout test started microphone capture")
    }

    func stop() {}
    func setPlaying(_ value: Bool) {}
}

/// Holds the frame a view reported from `onGeometryChange`.
@MainActor
private final class FrameProbe {
    var frame: CGRect?
}
