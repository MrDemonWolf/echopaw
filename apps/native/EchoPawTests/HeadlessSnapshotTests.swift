//
//  HeadlessSnapshotTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI
import Testing
import os
@testable import EchoPaw

/// Where the snapshots go. Unset in CI and in normal runs, so the suite reports as skipped there.
/// xcodebuild passes TEST_RUNNER_ECHOPAW_SNAPSHOT_DIR to the test process as ECHOPAW_SNAPSHOT_DIR.
private enum SnapshotOutput {
    static var directory: URL? {
        guard let path = ProcessInfo.processInfo.environment["ECHOPAW_SNAPSHOT_DIR"], !path.isEmpty else { return nil }
        return URL(filePath: path, directoryHint: .isDirectory)
    }
}

/// Renders every workspace page, each Quick Start step and the Quick Start finish screen, before and during a
/// practice stop, into windows that are never ordered on screen, so a design review can look at the app without
/// XCUITest taking over the pointer and the screen. Each screen is drawn in light and dark, at the default and
/// minimum window sizes, at 2x, from the starter wolf and throwaway storage.
@MainActor
@Suite("Headless snapshots", .enabled(if: SnapshotOutput.directory != nil, "Set ECHOPAW_SNAPSHOT_DIR to render them"))
struct HeadlessSnapshotTests {
    enum Appearance: String, CaseIterable {
        case light, dark

        var name: NSAppearance.Name { self == .dark ? .darkAqua : .aqua }
        var scheme: ColorScheme { self == .dark ? .dark : .light }
    }

    enum Screen: CaseIterable {
        case dashboard, dashboardStopped, dashboardResumed
        case character, characterStopped, characterResumed
        case output, microphone
        case twitch, twitchWaiting
        case apiKeys, general
        case quickStartWelcome, quickStartHearYourCharacter, quickStartCheckOBS
        case quickStartFinish, quickStartFinishStopped

        /// Numbered in sidebar order like the CI tour, so the two sets line up page by page.
        var slug: String {
            switch self {
            case .dashboard: "01-dashboard"
            case .dashboardStopped: "01-dashboard-stopped"
            case .dashboardResumed: "01-dashboard-resumed"
            case .character: "02-character"
            case .characterStopped: "02-character-stopped"
            case .characterResumed: "02-character-resumed"
            case .output: "03-output"
            case .microphone: "04-microphone"
            case .twitch: "05-twitch"
            case .twitchWaiting: "05-twitch-waiting"
            case .apiKeys: "06-api-keys"
            case .general: "07-general"
            case .quickStartWelcome: "08-quick-start-welcome"
            case .quickStartHearYourCharacter: "08-quick-start-hear-your-character"
            case .quickStartCheckOBS: "08-quick-start-check-obs"
            case .quickStartFinish: "08-quick-start-finish"
            case .quickStartFinishStopped: "08-quick-start-finish-stopped"
            }
        }

        var page: WorkspacePage? {
            switch self {
            case .dashboard, .dashboardStopped, .dashboardResumed: .dashboard
            case .character, .characterStopped, .characterResumed: .character
            case .output: .audio
            case .microphone: .microphone
            case .twitch, .twitchWaiting: .twitch
            case .apiKeys: .apiKeys
            case .general: .general
            case .quickStartWelcome, .quickStartHearYourCharacter, .quickStartCheckOBS: nil
            case .quickStartFinish, .quickStartFinishStopped: nil
            }
        }

        /// The first screen of each sidebar page. The switch makes a new page fail to compile until it has a screen.
        static func first(for page: WorkspacePage) -> Screen {
            switch page {
            case .dashboard: .dashboard
            case .character: .character
            case .audio: .output
            case .microphone: .microphone
            case .twitch: .twitch
            case .apiKeys: .apiKeys
            case .general: .general
            }
        }

        /// The raw value of the Quick Start step that `onboardingStep` stores.
        var quickStartStep: Int? {
            switch self {
            case .quickStartWelcome: 0
            case .quickStartHearYourCharacter: 1
            case .quickStartCheckOBS: 2
            default: nil
            }
        }
    }

    struct Entry: Codable {
        let fileName: String
        let page: String
        let appearance: String
        let size: String
        let pixelWidth: Int
        let pixelHeight: Int
    }

    @Test("Every workspace page and Quick Start step renders without a window on screen")
    func renderEveryScreen() async throws {
        for page in [WorkspacePage.dashboard, .character] + WorkspacePage.settings {
            #expect(Screen.first(for: page).page == page)
        }

        let directory = try #require(SnapshotOutput.directory)
        try prepare(directory)
        let workspace = try [
            "default": Self.defaultSize(ofWindow: "EchoPaw"),
            "minimum": CGSize(width: EP.workspaceMinWidth, height: EP.workspaceMinHeight),
        ]
        let quickStart = try [
            "default": Self.defaultSize(ofWindow: "Quick Start"),
            "minimum": quickStartMinimum(),
        ]

        var entries = [Entry]()
        for appearance in Appearance.allCases {
            for sizeName in ["default", "minimum"] {
                for screen in Screen.allCases {
                    let size = try #require(screen.page == nil ? quickStart[sizeName] : workspace[sizeName])
                    let image = try await render(screen, appearance: appearance, size: size)
                    let fileName = "headless-\(appearance.rawValue)-\(sizeName)-\(screen.slug).png"
                    let png = try #require(image.representation(using: .png, properties: [:]))
                    try png.write(to: directory.appending(path: fileName))
                    entries.append(Entry(fileName: fileName, page: String(screen.slug.dropFirst(3)),
                                         appearance: appearance.rawValue, size: sizeName,
                                         pixelWidth: image.pixelsWide, pixelHeight: image.pixelsHigh))
                }
            }
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(entries.sorted { $0.fileName < $1.fileName })
            .write(to: directory.appending(path: "manifest.json"))
    }

    /// Clears an earlier run's snapshots, so a renamed screen cannot leave a stale picture behind.
    private func prepare(_ directory: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in try files.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
        where name == "manifest.json" || (name.hasPrefix("headless-") && name.hasSuffix(".png")) {
            try files.removeItem(at: directory.appending(path: name))
        }
    }

    /// Builds the screen's state, draws it in a window that stays off screen, and returns a 2x sRGB bitmap.
    private func render(_ screen: Screen, appearance: Appearance, size: CGSize) async throws -> NSBitmapImageRep {
        let fixture = try await SnapshotFixture(waitingForTwitch: screen == .twitchWaiting)
        defer { fixture.remove() }
        if [.dashboardStopped, .characterStopped, .dashboardResumed, .characterResumed, .quickStartFinishStopped]
            .contains(screen) {
            fixture.session.emergencyStop()
            try #require(fixture.session.isStopped)
        }
        if screen == .dashboardResumed || screen == .characterResumed {
            // Resume leaves the mascot window, listening and speech off, so the still-off row lists all three.
            fixture.session.resume()
            try #require(fixture.session.stillOffAfterResume.count == 3)
        }
        if let step = screen.quickStartStep {
            fixture.preferences.set(step, forKey: "onboardingStep")
        }

        // The workspace scene has a unified toolbar over full-size content. Quick Start has a plain title bar.
        // The window is created now but never ordered in. A deferred window drew the sidebar text without vibrancy
        // filters to find, so the label recolor below missed it.
        let window = SnapshotWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: screen.page == nil
                ? [.titled, .closable, .miniaturizable, .resizable]
                : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance.name)
        window.colorSpace = .sRGB
        window.title = screen.page?.rawValue ?? "Quick Start"
        let root: AnyView
        if let page = screen.page {
            window.toolbarStyle = .unified
            root = AnyView(
                DashboardView(session: fixture.session, mic: fixture.mic, destination: .constant(page),
                              isResetting: false, resetApp: {})
                    .environment(fixture.keys)
                    .environment(fixture.twitch)
                    // Never started, so it registers no system-wide shortcut. It only draws the General section.
                    .environment(StopShortcut(preferences: fixture.preferences) {})
            )
        } else if screen == .quickStartFinish || screen == .quickStartFinishStopped {
            // One step done and one skipped, so the finish screen shows both result symbols.
            let finished = OnboardingView.Completion(wolfPlayed: true, obsChecked: false, skippedSetup: false)
            root = AnyView(OnboardingView(session: fixture.session, destination: .constant(.dashboard),
                                          finished: finished))
        } else {
            root = AnyView(OnboardingView(session: fixture.session, destination: .constant(.dashboard)))
        }
        // An off-screen window never becomes key, so tell SwiftUI it looks active, as the focused app does.
        let controller = NSHostingController(rootView: AnyView(
            root
                .defaultAppStorage(fixture.preferences)
                .preferredColorScheme(appearance.scheme)
                .environment(\.appearsActive, true)
        ))
        controller.sizingOptions = []
        // SwiftUI fills the window title and toolbar from navigationTitle and toolbar, as the app scene does.
        controller.sceneBridgingOptions = .all
        window.contentViewController = controller
        defer {
            window.contentViewController = nil
            window.close()
        }

        // The minimum and default sizes are for the SwiftUI content, so add the title bar and any toolbar.
        try await settle(window)
        let chrome = window.frame.height - window.contentLayoutRect.height
        window.setContentSize(CGSize(width: size.width, height: size.height + (screen.page == nil ? 0 : chrome)))
        try await settle(window)
        let frameView = try #require(window.contentView?.superview, "The window has no frame view")
        #expect(abs(window.contentLayoutRect.width - size.width) < 1, "\(screen.slug) width")
        #expect(abs(window.contentLayoutRect.height - size.height) < 1, "\(screen.slug) height")

        // The frame view holds the title bar and toolbar as well as the content.
        let image = try Self.capture(frameView, appearance: appearance)
        #expect(window.isVisible == false, "\(screen.slug) must render without showing a window")
        #expect(image.pixelsWide == Int(frameView.bounds.width * 2))
        #expect(image.pixelsHigh == Int(frameView.bounds.height * 2))
        return image
    }

    /// Lays the window out and gives SwiftUI a few run loop turns for tasks, observation and late layout.
    private func settle(_ window: NSWindow) async throws {
        for _ in 0..<4 {
            window.contentView?.superview?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
        }
        window.contentView?.superview?.layoutSubtreeIfNeeded()
    }

    /// Draws the frame view at 2x with `cacheDisplay`, which renders the layer tree in this process. Glass, materials
    /// and vibrancy need the window server, so this works around the parts that would otherwise come out wrong.
    private static func capture(_ frameView: NSView, appearance: Appearance) throws -> NSBitmapImageRep {
        let root = try #require(frameView.layer, "The frame view has no layer")
        var colors = (background: CGColor.black, label: CGColor.black, selection: CGColor.black)
        try #require(NSAppearance(named: appearance.name)).performAsCurrentDrawingAppearance {
            colors = (NSColor.windowBackgroundColor.cgColor, NSColor.labelColor.cgColor,
                      NSColor.unemphasizedSelectedContentBackgroundColor.cgColor)
        }
        hideMasks(in: root)
        let selection = selectedRows(in: frameView, scale: 2)
        // Vibrant text and symbols, such as the sidebar rows, draw through a color matrix that only the window server
        // applies. Without it they draw black, so capture once without them and once with them, and paint the label
        // color wherever they darkened the first capture.
        let vibrant = vibrantLayers(in: root)
        vibrant.forEach { $0.isHidden = true }
        let base = try flattened(frameView, background: colors.background)
        for layer in vibrant {
            layer.isHidden = false
            layer.filters = layer.filters?.filter { !isVibrant($0) }
            if let filter = layer.compositingFilter, isVibrant(filter) { layer.compositingFilter = nil }
        }
        let full = try flattened(frameView, background: colors.background)
        return try recolor(base, from: full, label: colors.label, selection: selection,
                           selectionColor: colors.selection)
    }

    private static func isVibrant(_ filter: Any) -> Bool { String(describing: filter).hasPrefix("vibrant") }

    /// Layers with content that draw through a vibrancy filter.
    private static func vibrantLayers(in layer: CALayer) -> [CALayer] {
        let own = layer.contents != nil && (layer.filters?.contains(where: isVibrant) == true
            || layer.compositingFilter.map(isVibrant) == true)
        return (own ? [layer] : []) + (layer.sublayers ?? []).flatMap(vibrantLayers)
    }

    /// Scroll edge effects fade content with a destination-in mask. Drawn here, the mask erases the whole scroll view,
    /// which left the sidebar empty, so hide it. The faded strip sits under the toolbar and holds no content at rest.
    private static func hideMasks(in layer: CALayer) {
        if let filter = layer.compositingFilter, String(describing: filter) == "destIn" { layer.isHidden = true }
        layer.sublayers?.forEach(hideMasks)
    }

    /// The selected sidebar row is a vibrant selection material, which draws as a black bar here, and AppKit restores
    /// it whenever it draws. Hide it and return its shape in pixels, so the capture can paint the system's unfocused
    /// selection color there, which is how AppKit draws a selection in a window without focus.
    private static func selectedRows(in frameView: NSView, scale: CGFloat) -> [CGPath] {
        var paths = [CGPath]()
        func visit(_ view: NSView) {
            if let effect = view as? NSVisualEffectView, effect.material == .selection, !effect.isHidden {
                let radius = (effect.layer?.sublayers ?? []).map(\.cornerRadius).max() ?? 0
                var rect = frameView.convert(effect.bounds, from: effect)
                if frameView.isFlipped { rect.origin.y = frameView.bounds.height - rect.maxY }
                let pixels = CGRect(x: rect.minX * scale, y: rect.minY * scale,
                                    width: rect.width * scale, height: rect.height * scale)
                let corner = min(radius * scale, pixels.width / 2, pixels.height / 2)
                paths.append(CGPath(roundedRect: pixels, cornerWidth: corner, cornerHeight: corner, transform: nil))
                effect.isHidden = true
            }
            view.subviews.forEach(visit)
        }
        visit(frameView)
        return paths
    }

    /// Draws the view and flattens it onto the window background, since glass and materials come out transparent.
    private static func flattened(_ view: NSView, background: CGColor) throws -> CGContext {
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let drawn = try #require(rep.cgImage)
        let sRGB = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: rep.pixelsWide, height: rep.pixelsHigh, bitsPerComponent: 8,
            bytesPerRow: rep.pixelsWide * 4, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let bounds = CGRect(x: 0, y: 0, width: rep.pixelsWide, height: rep.pixelsHigh)
        context.setFillColor(background)
        context.fill(bounds)
        context.draw(drawn, in: bounds)
        return context
    }

    /// Measures where the vibrant layers darkened `base`, paints the selected rows, then blends in the label color by
    /// the measured coverage, so the row text sits on top of its selection.
    private static func recolor(_ base: CGContext, from full: CGContext, label: CGColor, selection: [CGPath],
                                selectionColor: CGColor) throws -> NSBitmapImageRep {
        let count = base.width * base.height * 4
        let target = try #require(base.data).bindMemory(to: UInt8.self, capacity: count)
        let source = try #require(full.data).bindMemory(to: UInt8.self, capacity: count)
        let sRGB = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        // Doubles, so the blend below never mixes CGFloat and Double. Swift 6.2 in Xcode 26.3 found `*` ambiguous
        // there (CI run 49902097891, 2026-12-16).
        let ink = try #require(label.converted(to: sRGB, intent: .defaultIntent, options: nil)?.components)
            .map(Double.init)
        // Both captures are opaque, so the alpha byte of `full` can hold the coverage.
        var pixel = 0
        while pixel < count {
            // Measure on the brightest background channel, which loses the least to rounding.
            var channel = pixel
            if target[pixel + 1] > target[channel] { channel = pixel + 1 }
            if target[pixel + 2] > target[channel] { channel = pixel + 2 }
            let before = Double(target[channel])
            let after = Double(source[channel])
            source[pixel + 3] = before >= 16 && after < before ? UInt8((255 * (1 - after / before)).rounded()) : 0
            pixel += 4
        }
        base.setFillColor(selectionColor)
        selection.forEach { base.addPath($0) }
        base.fillPath()
        pixel = 0
        while pixel < count {
            if source[pixel + 3] > 0 {
                let coverage = Double(source[pixel + 3]) / 255 * ink[3]
                for offset in 0..<3 {
                    let blended = Double(target[pixel + offset]) * (1 - coverage) + ink[offset] * 255 * coverage
                    target[pixel + offset] = UInt8(min(255, max(0, blended.rounded())))
                }
            }
            pixel += 4
        }
        return NSBitmapImageRep(cgImage: try #require(base.makeImage()))
    }

    /// Quick Start's minimum comes from its own frame, so measure it instead of copying the numbers.
    private func quickStartMinimum() throws -> CGSize {
        let fixture = try SnapshotFixture.unconnected()
        defer { fixture.remove() }
        let minimum = NSHostingController(rootView: OnboardingView(session: fixture.session,
                                                                   destination: .constant(.dashboard))
            .defaultAppStorage(fixture.preferences)).sizeThatFits(in: .zero)
        try #require(minimum.width > 0 && minimum.height > 0)
        return minimum
    }

    /// The default window sizes exist only in the scene declarations, so read them from the app source rather than
    /// copy them here, where they could drift from what a fresh launch opens at.
    private static func defaultSize(ofWindow title: String) throws -> CGSize {
        let app = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "EchoPaw/EchoPawApp.swift")
        let source = try String(contentsOf: app, encoding: .utf8)
        let start = try #require(source.range(of: "Window(\"\(title)\""), "No \(title) window in EchoPawApp.swift")
        let scene = source[start.upperBound...]
        let end = scene.range(of: "Window(")?.lowerBound ?? scene.endIndex
        let match = try #require(scene[..<end].firstMatch(of: /\.defaultSize\(width: (\d+), height: (\d+)\)/),
                                 "The \(title) window has no default size")
        return CGSize(width: try #require(Double(match.1)), height: try #require(Double(match.2)))
    }
}

/// A window that is never ordered on screen. It reports a 2x backing, so layers draw at Retina scale on any display.
private final class SnapshotWindow: NSWindow {
    override var backingScaleFactor: CGFloat { 2 }
}

/// The app state for one snapshot: the starter wolf, throwaway preferences and character storage, in-memory
/// credentials, and services that refuse the network, the microphone and audio playback.
@MainActor
private final class SnapshotFixture {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawSnapshots-" + UUID().uuidString, directoryHint: .isDirectory)
    /// One fixed name, emptied before and after each screen, so reruns leave at most one empty file in
    /// ~/Library/Preferences instead of one per screen.
    let suite = "com.mrdemonwolf.echopaw.tests.snapshots"
    let preferences: UserDefaults
    let session: PreviewSession
    let mic: LocalMicrophone
    let keys: ProviderKeys
    let twitch: TwitchConnections

    private init(api: TwitchOAuth, now: @escaping () -> Date) throws {
        preferences = try #require(UserDefaults(suiteName: suite))
        preferences.removePersistentDomain(forName: suite)
        try #require((preferences.persistentDomain(forName: suite) ?? [:]).isEmpty, "An earlier screen left state")
        preferences.set(true, forKey: "useSampleCharacter")
        preferences.set(true, forKey: "onboardingCompleted")
        let storage = root.appending(path: "Characters", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        // Auto-blink keeps its default, on, but its timer never fires, so every shot shows open eyes.
        session = PreviewSession(preferences: preferences, characterStorage: storage, schedule: { _, _ in Task {} })
        mic = LocalMicrophone(
            authorize: {
                Issue.record("A snapshot asked for microphone access")
                return false
            },
            authorizeSpeech: {
                Issue.record("A snapshot asked for speech recognition access")
                return false
            },
            preferences: preferences,
            worker: SilentCapture(),
            activity: { _ in }
        )
        let store = MemorySecretStore()
        keys = ProviderKeys(store: store,
                            verification: ProviderKeyVerification { _ in throw URLError(.notConnectedToInternet) },
                            rehearsal: BrainRehearsal { _ in throw URLError(.notConnectedToInternet) })
        // A synthetic client ID, never TwitchClientID.bundled, so the Twitch page shows what a build with a built-in
        // ID shows: Connect on and no Client ID row.
        twitch = TwitchConnections(store: store, clientID: "eptestclient", defaults: preferences, api: api, now: now,
                                   pollSleep: { _ in try await Task.sleep(for: .seconds(3600)) })
    }

    /// A fixture whose Twitch sign-in never contacts Twitch.
    static func unconnected() throws -> SnapshotFixture {
        try SnapshotFixture(api: .offline, now: Date.init)
    }

    convenience init(waitingForTwitch: Bool) async throws {
        #if DEBUG
        let api = waitingForTwitch ? TwitchOAuth.waitingFixture : .offline
        #else
        let api = TwitchOAuth.offline
        #endif
        // A fixed clock keeps the approval deadline the same in every run.
        let start = Date(timeIntervalSinceReferenceDate: 819_000_000)
        try self.init(api: api, now: { start })
        twitch.restore()
        await keys.reload()
        try await waitUntil { TwitchRole.allCases.allSatisfy(self.twitch.canConnect) }
        #if DEBUG
        if waitingForTwitch {
            // The Debug fixture hands out a synthetic device code and answers every poll with authorization_pending.
            twitch.connect(.broadcaster)
            try await waitUntil {
                if case .waiting = self.twitch.state(for: .broadcaster) { true } else { false }
            }
        }
        #endif
    }

    func remove() {
        TwitchRole.allCases.forEach(twitch.cancel)
        try? FileManager.default.removeItem(at: root)
        preferences.removePersistentDomain(forName: suite)
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(1)) }
        try #require(predicate())
    }
}

private extension TwitchOAuth {
    /// Fails every request without contacting Twitch.
    static var offline: TwitchOAuth { TwitchOAuth { _ in throw URLError(.notConnectedToInternet) } }
}

private actor MemorySecretStore: ConnectionSecretStore {
    private var items = [String: Data]()
    func read(_ account: String) -> Data? { items[account] }
    func write(_ data: Data, account: String) { items[account] = data }
    func remove(_ account: String) { items.removeValue(forKey: account) }
}

/// Stands in for the capture session, so no snapshot can open the microphone.
private struct SilentCapture: MicrophoneCapture {
    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {
        Issue.record("A snapshot started microphone capture")
    }

    func stop() {}
    func setPlaying(_ value: Bool) {}
}
