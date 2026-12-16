//
//  PreviewSessionTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI
import Testing
@testable import EchoPaw

@MainActor
struct PreviewSessionTests {
    @Test("The editor draws alternating transparency tiles behind the mascot")
    func previewShowsTransparencyGrid() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let renderer = ImageRenderer(content: PreviewSurface(session: fixture.session).frame(width: 360, height: 240))
        let bitmap = try NSBitmapImageRep(cgImage: #require(renderer.cgImage))
        let first = try #require(bitmap.colorAt(x: 8, y: 120))
        let adjacent = try #require(bitmap.colorAt(x: 24, y: 120))
        #expect(first != adjacent)
        #expect(first == bitmap.colorAt(x: 40, y: 120))
        let center = try #require(bitmap.colorAt(x: 180, y: 120))
        #expect(center != first && center != adjacent)
        #expect(center.alphaComponent > 0.9)
    }

    @Test("Eye and mouth states compose, even while speech is muted")
    func independentEyesAndMouth() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let clock = fixture.clock
        let pack = try #require(session.character)
        session.setPreviewVisible(true)
        let blink = try #require(clock.next)
        #expect(blink.delay == .seconds(4))
        session.toggleMute()
        session.setMicrophoneActivity(true)
        #expect(session.image === pack.talking)
        blink.fire()
        #expect(session.image === pack.talkingBlinking)
        let reopen = try #require(clock.next)
        #expect(reopen.delay == .milliseconds(150))
        session.setMicrophoneActivity(false)
        #expect(session.image === pack.blinking)
        reopen.fire()
        #expect(session.image === pack.idle)
    }

    @Test("Reduce Motion pauses automatic blinks in the in-app preview and keeps Preview blink")
    func reduceMotionAndManualPreview() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let pack = try #require(session.character)
        session.setPreviewVisible(true)
        let stale = try #require(fixture.clock.next)
        session.reducesMotion = true
        #expect(stale.task.isCancelled)
        stale.fire()
        #expect(!session.isBlinking)
        session.previewBlink()
        #expect(session.isBlinking)
        #expect(session.image === pack.blinking)
        let reopen = try #require(fixture.clock.next)
        #expect(reopen.delay == .milliseconds(300))
        reopen.fire()
        #expect(!session.isBlinking)
        #expect(session.image === pack.idle)
        #expect(reopen.task.isCancelled)
        #expect(fixture.clock.scheduled == 2)

        session.reducesMotion = false
        #expect(fixture.clock.next?.delay == .seconds(4))
        #expect(fixture.clock.scheduled == 3)
    }

    @Test("Under Reduce Motion the OBS mascot window still follows the Auto-blink switch")
    func reduceMotionKeepsCaptureBlinking() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let pack = try #require(session.character)
        session.reducesMotion = true
        let mascot = try showCapture(session)
        let blink = try #require(fixture.clock.next)
        #expect(blink.delay == .seconds(4))
        blink.fire()
        #expect(session.isBlinking)
        #expect(mascot.image === pack.blinking)
        let reopen = try #require(fixture.clock.next)
        #expect(reopen.delay == .milliseconds(150))
        reopen.fire()
        #expect(mascot.image === pack.idle)
        #expect(fixture.clock.next?.delay == .seconds(4))
        #expect(fixture.clock.scheduled == 3)

        let next = try #require(fixture.clock.next)
        session.blinksAutomatically = false
        #expect(next.task.isCancelled)
        #expect(fixture.clock.scheduled == 3)
    }

    @Test("Under Reduce Motion the in-app preview keeps its eyes open while the OBS mascot window blinks")
    func reduceMotionSplitsPreviewAndCapture() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let pack = try #require(session.character)
        session.reducesMotion = true
        session.setPreviewVisible(true)
        #expect(fixture.clock.scheduled == 0)
        let mascot = try showCapture(session)
        #expect(fixture.clock.scheduled == 1)
        try #require(fixture.clock.next).fire()
        #expect(session.isBlinking)
        #expect(session.image === pack.idle)
        #expect(mascot.image === pack.blinking)

        // Changing Reduce Motion while the OBS window shows changes only the preview, so its blink carries on.
        let reopen = try #require(fixture.clock.next)
        session.reducesMotion = false
        #expect(session.image === pack.blinking)
        session.reducesMotion = true
        #expect(!reopen.task.isCancelled)
        #expect(session.image === pack.idle)
        reopen.fire()
        #expect(mascot.image === pack.idle)

        session.previewBlink()
        #expect(session.image === pack.blinking)
        #expect(mascot.image === pack.blinking)

        // Hiding the OBS window leaves only the paused preview, so blinking stops there.
        let scheduled = fixture.clock.scheduled
        let pending = try #require(fixture.clock.next)
        session.toggleCapture()
        #expect(!session.isCaptureVisible)
        #expect(pending.task.isCancelled)
        #expect(!session.isBlinking)
        #expect(session.image === pack.idle)
        #expect(fixture.clock.scheduled == scheduled)
    }

    @Test("Changing packs supersedes old callbacks and reopening the same view does not start extra timers")
    func lifecycleCancelsStaleWork() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        session.setPreviewVisible(true)
        session.setPreviewVisible(true)
        #expect(fixture.clock.scheduled == 1)
        let oldPack = try #require(fixture.clock.next)
        session.useSample()
        let currentPack = try #require(fixture.clock.next)
        #expect(oldPack.task.isCancelled)
        oldPack.fire()
        #expect(!session.isBlinking)
        currentPack.fire()
        #expect(session.isBlinking)
        let stale = try #require(fixture.clock.next)
        session.setPreviewVisible(false)
        #expect(stale.task.isCancelled)
        stale.fire()
        #expect(!session.isBlinking)
        #expect(!session.canPreviewBlink)
        #expect(fixture.clock.scheduled == 3)
    }

    @Test("Closing the main preview keeps an open output panel blinking")
    func captureContinuesWhenPreviewCloses() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        session.setPreviewVisible(true)
        let blink = try #require(fixture.clock.next)
        session.toggleCapture()
        try #require(session.isCaptureVisible)
        session.setPreviewVisible(false)
        #expect(!blink.task.isCancelled)
        blink.fire()
        #expect(session.isBlinking)
        let reopen = try #require(fixture.clock.next)
        session.toggleCapture()
        #expect(!session.isCaptureVisible)
        #expect(reopen.task.isCancelled)
        #expect(!session.isBlinking)
    }

    @Test("A missing selected route survives relaunch, with its volume and capture preference")
    func unavailableOutputStaysSelected() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let missingDevice = UUID().uuidString
        session.audio.selectOutput(missingDevice)
        session.audio.volume = 0.7
        session.usesChromaKey = true

        let restored = PreviewSession(preferences: fixture.preferences, characterStorage: fixture.characterStorage)
        let audio = restored.audio
        #expect(restored.usesChromaKey)
        #expect(audio.volume == 0.7)
        audio.playTest()
        #expect(audio.selectedDeviceUID == missingDevice)
        #expect(!audio.isSelectedOutputAvailable)
        #expect(!audio.isPlaying)
        #expect(audio.lastError != nil)
        audio.selectOutput(nil)
        #expect(audio.isSelectedOutputAvailable)
        #expect(audio.lastError == nil)
        #expect(fixture.preferences.string(forKey: "outputDeviceUID") == nil)
    }

    @Test("Sample playback stays blocked while Talk owns the microphone")
    func talkBlocksPlayback() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        #expect(session.canTestOutput)
        #expect(session.prepareTalk() == .zero)
        #expect(session.prepareTalk() == nil)
        #expect(!session.canControlTestOutput)
        session.toggleTestOutput()
        #expect(!session.audio.isPlaying)
        session.releaseTalk()
        #expect(session.canTestOutput)
        session.emergencyStop()
        #expect(session.prepareTalk() == nil)
    }

    @Test("Emergency stop rejects late activity, and resuming leaves speech muted")
    func emergencyStopLatches() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        #expect(session.recentActivity.isEmpty)
        session.setPreviewVisible(true)
        #expect(!session.isMuted)
        #expect(session.canTestOutput)
        session.setMicrophoneActivity(true)
        var shutDown = false
        session.onEmergencyStop = { shutDown = true }
        let staleBlink = try #require(fixture.clock.next)

        session.toggleCapture()
        #expect(session.isCaptureVisible)
        session.emergencyStop()
        session.toggleCapture()
        #expect(!session.isCaptureVisible)
        session.toggleMute()
        session.toggleTestOutput()
        session.setMicrophoneActivity(true)
        staleBlink.fire()
        #expect(shutDown)
        #expect(session.isStopped)
        #expect(session.isMuted)
        #expect(!session.audio.isPlaying)
        #expect(!session.isTalking)
        #expect(!session.isBlinking)
        #expect(!session.canTestOutput)
        #expect(session.recentActivity.first == "Emergency stop pressed")

        session.resume()
        #expect(!session.isStopped)
        #expect(session.isMuted)
        #expect(!session.canTestOutput)
        #expect(!session.isCaptureVisible)
        #expect(session.stillOffAfterResume == [.mascotWindow, .listening, .speech])
        session.toggleMute()
        #expect(session.canTestOutput)
        #expect(session.stillOffAfterResume == [.mascotWindow, .listening])
        session.toggleCapture()
        #expect(session.isCaptureVisible)
        #expect(session.stillOffAfterResume == [.listening])
    }

    @Test("After Resume the still-off list shrinks only as the streamer turns parts back on, and never turns one on")
    func stillOffAfterResume() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        #expect(session.stillOffAfterResume.isEmpty)
        session.emergencyStop()
        #expect(session.stillOffAfterResume.isEmpty, "The stopped banner covers the stop itself")
        session.resume()
        #expect(session.stillOffAfterResume == [.mascotWindow, .listening, .speech])
        #expect(session.isMuted)
        #expect(!session.isCaptureVisible)

        session.markBackOn(.listening)
        #expect(session.stillOffAfterResume == [.mascotWindow, .speech])
        session.toggleMute()
        session.toggleMute()
        #expect(session.isMuted)
        #expect(session.stillOffAfterResume == [.mascotWindow], "Muting again is a choice, so speech stays off the list")

        #expect(session.stillOffSlots == [.mascotWindow, .listening, .speech], "Every part keeps its place")

        session.dismissStillOff()
        #expect(session.stillOffAfterResume.isEmpty)
        #expect(session.stillOffSlots.isEmpty)
        #expect(session.isMuted)
        #expect(!session.isCaptureVisible)

        session.emergencyStop()
        session.resume()
        #expect(session.stillOffAfterResume.count == 3)
        session.emergencyStop()
        #expect(session.stillOffAfterResume.isEmpty, "A new stop replaces the list with the banner")
        #expect(session.stillOffSlots.isEmpty)
    }

    /// A part that comes back on keeps its place, so the second press of a fast double click lands on its note and
    /// never on the next button (Show mascot window then Start listening, or Start listening then Unmute speech).
    @Test("The still-off row keeps each part in its place until every part is back on")
    func stillOffRowKeepsPlaces() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { false }) { _ in }
        let all: [PreviewSession.SessionPart] = [.mascotWindow, .listening, .speech]
        session.emergencyStop()
        session.resume()
        #expect(StillOffRow.slots(session: session, mic: mic, followsVoice: true) == all)

        session.toggleCapture()
        try #require(session.isCaptureVisible)
        #expect(StillOffRow.slots(session: session, mic: mic, followsVoice: true) == all)
        #expect(StillOffRow.parts(session: session, mic: mic, followsVoice: true) == [.listening, .speech])

        session.toggleMute()
        #expect(StillOffRow.slots(session: session, mic: mic, followsVoice: true) == all)
        #expect(StillOffRow.parts(session: session, mic: mic, followsVoice: true) == [.listening])

        session.toggleCapture()
        #expect(StillOffRow.slots(session: session, mic: mic, followsVoice: true) == all, "Hiding it again moves nothing")
        #expect(StillOffRow.parts(session: session, mic: mic, followsVoice: true) == [.listening])

        session.markBackOn(.listening)
        #expect(StillOffRow.slots(session: session, mic: mic, followsVoice: true).isEmpty, "The row goes once all are on")
        #expect(StillOffRow.backOnTitle(for: .mascotWindow, namesPart: true) == "Mascot window back on")
    }

    /// Talk also sets the microphone to Listening locally, but only mouth movement takes listening off the list,
    /// from any control and with or without the workspace window, through the hook EchoPawApp sets.
    @Test("A Talk turn leaves listening on the still-off list, and mouth movement takes it off")
    func talkLeavesListeningStillOff() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, permissions: { .unknown },
                                  discoverInputs: { [] }, preferences: fixture.preferences,
                                  worker: ScriptedCapture([.ready])) { _ in }
        defer { mic.stop() }
        mic.onMouthListening = { [weak session] in session?.markBackOn(.listening) }
        session.emergencyStop()
        session.resume()

        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { mic.state == .listening }
        #expect(session.stillOffAfterResume.contains(.listening), "A Talk turn is not mouth movement")
        mic.endTalk()
        #expect(mic.state == .off)
        #expect(StillOffRow.parts(session: session, mic: mic, followsVoice: true).contains(.listening))

        mic.startListening(followsVoice: true)
        try await waitUntil { mic.state == .listening }
        #expect(!session.stillOffAfterResume.contains(.listening))
        mic.stop()
        #expect(!session.stillOffAfterResume.contains(.listening), "Stopping again is a choice")
    }

    @Test("The still-off row lists listening only while Start listening could run")
    func stillOffRowParts() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let session = fixture.session
        let mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { false }) { _ in }
        session.emergencyStop()
        session.resume()
        #expect(StillOffRow.parts(session: session, mic: mic, followsVoice: true) == [.mascotWindow, .listening, .speech])
        #expect(StillOffRow.parts(session: session, mic: mic, followsVoice: false) == [.mascotWindow, .speech])
        #expect(StillOffRow.parts(session: session, mic: nil, followsVoice: true) == [.mascotWindow, .speech])
        // The list follows the Mac's locale, so check the parts rather than the punctuation.
        let announcement = StillOffRow.announcement(for: [.mascotWindow, .listening, .speech])
        #expect(announcement.hasPrefix("Resumed. Still off: Mascot window, Microphone"))
        #expect(announcement.hasSuffix(" Speech."))
        #expect(StillOffRow.announcement(for: []) == "Resumed.")
        session.toggleMute()
        #expect(StillOffRow.parts(session: session, mic: mic, followsVoice: true) == [.mascotWindow, .listening])
    }

    @Test("Recent activity keeps the last five actions in memory, newest first, each with its time")
    func recentActivityKeepsTimes() throws {
        let start = Date(timeIntervalSinceReferenceDate: 819_000_000)
        let clock = ActivityClock(date: start)
        let fixture = try Fixture(now: { clock.date })
        defer { fixture.cleanUp() }
        let session = fixture.session
        #expect(session.activityLog.isEmpty)

        for minute in 0..<6 {
            clock.date = start.addingTimeInterval(Double(minute) * 60)
            session.toggleMute()
        }
        #expect(session.activityLog.count == 5)
        #expect(session.recentActivity == ["Unmuted speech", "Muted speech", "Unmuted speech", "Muted speech",
                                           "Unmuted speech"])
        #expect(session.activityLog.map(\.date) == (1..<6).reversed().map { start.addingTimeInterval(Double($0) * 60) })

        clock.date = start.addingTimeInterval(600)
        session.emergencyStop()
        #expect(session.activityLog.first?.event == "Emergency stop pressed")
        #expect(session.activityLog.first?.date == clock.date)
        #expect(session.activityLog.count == 5)
    }

    /// Shows the OBS mascot window and returns its image view, so a test reads what viewers see.
    private func showCapture(_ session: PreviewSession) throws -> NSImageView {
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        session.toggleCapture()
        try #require(session.isCaptureVisible)
        let panel = try #require(NSApp.windows.first {
            !before.contains(ObjectIdentifier($0)) && $0.title == MascotWindow.title
        })
        return try #require(panel.contentView as? NSImageView)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let limit = ContinuousClock.now.advanced(by: .seconds(2))
        while !condition(), ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(2))
        }
        try #require(condition())
    }

    @MainActor
    private struct Fixture {
        let testPreferences: TestPreferences
        let preferences: UserDefaults
        let characterStorage: URL
        let clock = BlinkClock()
        let session: PreviewSession

        init(now: @escaping () -> Date = Date.init) throws {
            testPreferences = try TestPreferences()
            preferences = testPreferences.defaults
            characterStorage = testPreferences.folder.appending(path: "Characters", directoryHint: .isDirectory)
            preferences.set(true, forKey: "useSampleCharacter")
            session = PreviewSession(preferences: preferences, characterStorage: characterStorage,
                                     schedule: clock.schedule, blinkInterval: { .seconds(4) }, now: now)
            session.reducesMotion = false
        }

        func cleanUp() {
            session.setPreviewVisible(false)
            if session.isCaptureVisible { session.toggleCapture() }
            testPreferences.remove()
        }
    }

    /// A wall clock the test moves by hand.
    @MainActor
    private final class ActivityClock {
        var date: Date
        init(date: Date) { self.date = date }
    }

    @MainActor
    private final class BlinkClock {
        struct Alarm {
            let delay: Duration
            let fire: @MainActor () -> Void
            let task: Task<Void, Never>
        }

        var next: Alarm?
        var scheduled = 0

        func schedule(_ delay: Duration, fire: @escaping @MainActor () -> Void) -> Task<Void, Never> {
            let task = Task {}
            next = Alarm(delay: delay, fire: fire, task: task)
            scheduled += 1
            return task
        }
    }
}
