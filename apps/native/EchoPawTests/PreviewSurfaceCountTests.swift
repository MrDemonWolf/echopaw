//
//  PreviewSurfaceCountTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import os
import SwiftUI
import Testing
@testable import EchoPaw

extension PreviewSession {
    /// One stage on screen, as most tests need. The counting tests below pass their own surfaces.
    func setPreviewVisible(_ visible: Bool) {
        setPreviewSurface(testPreviewSurface, visible: visible)
    }
}

/// The surface `setPreviewVisible` reports.
private let testPreviewSurface = UUID()

/// Blinking and Preview blink follow the in-app previews on screen, counted one by one, instead of the workspace window
/// (design review round 2, B20). Before, Preview blink stayed enabled on pages with no character, and the Quick Start
/// preview never blinked with the workspace closed.
@MainActor
@Suite("Preview surfaces", .serialized, .timeLimit(.minutes(1)))
struct PreviewSurfaceCountTests {
    @Test("Blinking runs while any surface shows the character and keeps a blink when the character moves between them")
    func countsSurfaces() throws {
        let fixture = try SurfaceFixture()
        defer { fixture.remove() }
        let session = fixture.session
        let dashboard = UUID()
        let character = UUID()
        #expect(session.visiblePreviewSurfaces == 0)
        #expect(!session.canPreviewBlink)
        #expect(fixture.clock.scheduled == 0)

        session.setPreviewSurface(dashboard, visible: true)
        session.setPreviewSurface(dashboard, visible: true)
        #expect(session.visiblePreviewSurfaces == 1, "A surface reported twice counts once")
        #expect(session.canPreviewBlink)
        #expect(fixture.clock.scheduled == 1)
        let blink = try #require(fixture.clock.last)

        // Dashboard to Character: the new stage can appear before the old one goes. The blink in progress stays.
        session.setPreviewSurface(character, visible: true)
        session.setPreviewSurface(dashboard, visible: false)
        #expect(session.visiblePreviewSurfaces == 1)
        #expect(!blink.task.isCancelled)
        #expect(fixture.clock.scheduled == 1)
        blink.fire()
        #expect(session.isBlinking)

        // Character to Output, which has no character: Preview blink turns off and the timer stops.
        let reopen = try #require(fixture.clock.last)
        session.setPreviewSurface(character, visible: false)
        #expect(session.visiblePreviewSurfaces == 0)
        #expect(!session.canPreviewBlink)
        #expect(reopen.task.isCancelled)
        #expect(!session.isBlinking)
        session.previewBlink()
        #expect(!session.isBlinking)

        // A surface that goes away twice, or that never appeared, changes nothing.
        session.setPreviewSurface(character, visible: false)
        session.setPreviewSurface(UUID(), visible: false)
        #expect(fixture.clock.scheduled == 2)
    }

    @Test("Only the pages that show the character count, and Preview blink follows them",
          arguments: [WorkspacePage.dashboard, .character, .audio, .microphone, .apiKeys, .twitch, .general])
    func pagesWithACharacter(_ page: WorkspacePage) async throws {
        let fixture = try SurfaceFixture()
        defer { fixture.remove() }
        let shows = [WorkspacePage.dashboard, .character, .microphone].contains(page)
        try await fixture.host(
            DashboardView(session: fixture.session, mic: fixture.mic, destination: .constant(page),
                          isResetting: false, resetApp: {})
                .environment(fixture.keys)
                .environment(fixture.twitch)
                .environment(StopShortcut(preferences: fixture.preferences.defaults) {})
        ) {
            #expect(fixture.session.visiblePreviewSurfaces == (shows ? 1 : 0), "\(page.rawValue)")
            #expect(fixture.session.canPreviewBlink == shows, "Preview blink on \(page.rawValue)")
        }
        #expect(fixture.session.visiblePreviewSurfaces == 0, "Closing the window removes the surface")
        #expect(!fixture.session.canPreviewBlink)
    }

    @Test("The Quick Start preview blinks with the workspace closed")
    func quickStartBlinksAlone() async throws {
        let fixture = try SurfaceFixture()
        defer { fixture.remove() }
        // Hear your character, the step with the preview.
        fixture.preferences.defaults.set(1, forKey: "onboardingStep")
        try await fixture.host(OnboardingView(session: fixture.session, destination: .constant(.dashboard))) {
            #expect(fixture.session.visiblePreviewSurfaces == 1)
            #expect(fixture.session.canPreviewBlink)
            let blink = try #require(fixture.clock.last)
            #expect(blink.delay == .seconds(4))
            blink.fire()
            #expect(fixture.session.isBlinking)
        }
        #expect(!fixture.session.canPreviewBlink)
        #expect(!fixture.session.isBlinking)
    }
}

/// The starter wolf with throwaway preferences, services that never reach the network or the microphone, and a blink
/// clock the test moves by hand.
@MainActor
private final class SurfaceFixture {
    let preferences: TestPreferences
    let clock = ManualBlinkClock()
    let session: PreviewSession
    let mic: LocalMicrophone
    let keys: ProviderKeys
    let twitch: TwitchConnections

    init() throws {
        preferences = try TestPreferences()
        let defaults = preferences.defaults
        defaults.set(true, forKey: "useSampleCharacter")
        defaults.set(true, forKey: "onboardingCompleted")
        session = PreviewSession(preferences: defaults,
                                 characterStorage: preferences.folder.appending(path: "Characters"),
                                 schedule: clock.schedule, blinkInterval: { .seconds(4) })
        session.reducesMotion = false
        mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { false }, discoverInputs: { [] },
                              preferences: defaults, worker: QuietMicrophone(), activity: { _ in })
        let store = NoSecrets()
        keys = ProviderKeys(store: store, verification: ProviderKeyVerification { _ in 200 },
                            rehearsal: BrainRehearsal { _ in throw URLError(.notConnectedToInternet) })
        twitch = TwitchConnections(store: store, clientID: nil, defaults: defaults)
    }

    /// Draws `view` in a window that is never shown, runs `check` while it is there, then takes it down.
    func host(_ view: some View, check: () throws -> Void) async throws {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 940, height: 674),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: view.defaultAppStorage(preferences.defaults))
        try await settle(window)
        try check()
        window.contentViewController = nil
        window.close()
        try await settle(window)
        #expect(!window.isVisible)
    }

    func remove() {
        session.setPreviewVisible(false)
        preferences.remove()
    }

    private func settle(_ window: NSWindow) async throws {
        for _ in 0..<4 {
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
        }
    }
}

/// Records blink alarms so a test decides when each fires.
@MainActor
private final class ManualBlinkClock {
    struct Alarm {
        let delay: Duration
        let task: Task<Void, Never>
        let fire: @MainActor () -> Void
    }

    private(set) var scheduled = 0
    private(set) var last: Alarm?

    func schedule(_ delay: Duration, fire: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        scheduled += 1
        let task = Task<Void, Never> {}
        last = Alarm(delay: delay, task: task, fire: fire)
        return task
    }
}

private actor NoSecrets: ConnectionSecretStore {
    func read(_ account: String) -> Data? { nil }
    func write(_ data: Data, account: String) {}
    func remove(_ account: String) {}
}

/// Stands in for the capture session, so no test here can open the microphone.
private struct QuietMicrophone: MicrophoneCapture {
    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {
        Issue.record("A preview surface test started microphone capture")
    }

    func stop() {}
    func setPlaying(_ value: Bool) {}
}
