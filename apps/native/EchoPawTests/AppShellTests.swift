//
//  AppShellTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Carbon.HIToolbox
import Testing
@testable import EchoPaw

@MainActor
@Suite("Dock menu and quit question")
struct AppShellTests {
    @Test("The Dock menu stops, and while stopped it dims its controls and offers no Resume")
    func dockMenuStopsAndNeverResumes() throws {
        let fixture = try ShellFixture()
        defer { fixture.remove() }
        let dock = DockMenu(shell: fixture.shell)

        let running = dock.make()
        #expect(running.items.filter { !$0.isSeparatorItem }.map(\.title)
            == ["Emergency Stop", "Show Mascot Window", "Mute Speech", "Open EchoPaw"])
        #expect(running.items.filter { !$0.isSeparatorItem && !$0.isEnabled }.isEmpty)
        #expect(!running.autoenablesItems, "Dimming must follow the session, not the responder chain")

        try perform("Mute Speech", in: running)
        #expect(fixture.session.isMuted)
        #expect(dock.make().items.contains { $0.title == "Unmute Speech" })

        try perform("Emergency Stop", in: dock.make())
        #expect(fixture.session.isStopped)

        let stopped = dock.make()
        let titles = stopped.items.map(\.title)
        #expect(!titles.contains { $0.localizedCaseInsensitiveContains("resume") })
        #expect(stopped.items.first { $0.title == "Emergency Stop" }?.isEnabled == false)
        #expect(stopped.items.first { $0.title == "Show Mascot Window" }?.isEnabled == false)
        #expect(stopped.items.first { $0.title == "Unmute Speech" }?.isEnabled == false)
        #expect(stopped.items.first { $0.title == "Open EchoPaw" }?.isEnabled == true)
    }

    @Test("Open EchoPaw in the Dock menu uses the scene's open action")
    func dockMenuOpensWorkspace() throws {
        let fixture = try ShellFixture()
        defer { fixture.remove() }
        var opened = 0
        fixture.shell.openWorkspace = { opened += 1 }
        // Menu items hold their target weakly, as the Dock does, so keep the DockMenu alive like the delegate does.
        let dock = DockMenu(shell: fixture.shell)
        let menu = dock.make()
        let index = try #require(menu.items.firstIndex { $0.title == "Open EchoPaw" })
        menu.performActionForItem(at: index)
        #expect(opened == 1)
    }

    @Test("Quitting asks only while the mascot window is open or the microphone listens")
    func quitQuestionOnlyWhenLive() {
        #expect(!QuitQuestion(mascotVisible: false, listening: false).isNeeded)
        #expect(QuitQuestion(mascotVisible: true, listening: false).isNeeded)
        #expect(QuitQuestion(mascotVisible: false, listening: true).isNeeded)
        #expect(QuitQuestion(mascotVisible: true, listening: true).isNeeded)
        for (mascot, listening) in [(true, false), (false, true), (true, true)] {
            let message = QuitQuestion(mascotVisible: mascot, listening: listening).message
            #expect(message.contains("mascot window") == mascot)
            #expect(message.contains("listening") == listening)
            #expect(!message.contains("\u{2014}"))
        }
    }

    @Test("Cancel is the default button, so Return cancels, and Quit has no key")
    func quitQuestionDefaultsToCancel() throws {
        let alert = QuitQuestion(mascotVisible: true, listening: false).makeAlert()
        #expect(alert.messageText == QuitQuestion.title)
        #expect(alert.buttons.map(\.title) == [QuitQuestion.cancelTitle, QuitQuestion.quitTitle])
        #expect(alert.buttons.first?.keyEquivalent == "\r")
        #expect(alert.buttons.last?.keyEquivalent == "")

        // Without a window on screen, ask the alert's own window which button answers each key.
        alert.layout()
        var pressed = [String]()
        let recorder = ButtonRecorder { pressed.append($0) }
        for button in alert.buttons {
            button.target = recorder
            button.action = #selector(ButtonRecorder.press(_:))
        }
        #expect(alert.window.performKeyEquivalent(with: try key("\r", code: kVK_Return)))
        #expect(pressed == [QuitQuestion.cancelTitle])
        #expect(QuitQuestion.isEscape(try key("\u{1b}", code: kVK_Escape)))
        #expect(!QuitQuestion.isEscape(try key("\u{1b}", code: kVK_Escape, modifiers: .command)))
        #expect(!QuitQuestion.isEscape(try key("q", code: kVK_ANSI_Q)))
    }

    /// Quit from the Dock menu or the menu bar item arrives while OBS is in front, and `runModal` alone leaves the
    /// question behind it.
    @Test("The question brings EchoPaw forward before it waits for an answer")
    func quitQuestionComesForward() {
        let question = QuitQuestion(mascotVisible: true, listening: false)
        var steps = [String]()
        let quit = question.ask(activate: { steps.append("activate") }, run: { alert in
            steps.append("run " + alert.messageText)
            return .alertSecondButtonReturn
        })
        #expect(steps == ["activate", "run " + QuitQuestion.title])
        #expect(quit, "The second button is Quit")
        #expect(!question.ask(activate: {}, run: { _ in .alertFirstButtonReturn }), "Cancel keeps EchoPaw open")
    }

    @Test("Logout, restart, shutdown and Quit All never wait on the question, and Command-Q still does")
    func systemQuitsSkipTheQuestion() {
        func quit(reason: OSType?, asAttribute: Bool = true) -> NSAppleEventDescriptor {
            let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass),
                                               eventID: AEEventID(kAEQuitApplication),
                                               targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                               transactionID: AETransactionID(kAnyTransactionID))
            if let reason {
                let value = NSAppleEventDescriptor(enumCode: reason)
                if asAttribute {
                    event.setAttribute(value, forKeyword: AEKeyword(kAEQuitReason))
                } else {
                    event.setParam(value, forKeyword: AEKeyword(kAEQuitReason))
                }
            }
            return event
        }
        for reason in [kAEQuitAll, kAELogOut, kAEReallyLogOut, kAEShowRestartDialog, kAERestart,
                       kAEShowShutdownDialog, kAEShutDown].map({ OSType($0) }) {
            #expect(QuitQuestion.isSystemQuit(quit(reason: reason)))
            #expect(QuitQuestion.isSystemQuit(quit(reason: reason, asAttribute: false)))
        }
        #expect(!QuitQuestion.isSystemQuit(quit(reason: nil)), "A plain quit, such as Command-Q, still asks")
        #expect(!QuitQuestion.isSystemQuit(nil), "A quit with no Apple event, such as the menu item, still asks")
        let open = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass),
                                          eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil,
                                          returnID: AEReturnID(kAutoGenerateReturnID),
                                          transactionID: AETransactionID(kAnyTransactionID))
        #expect(!QuitQuestion.isSystemQuit(open))
    }

    @Test("Quitting asks while the mascot window is open, and never during Reset or a power off")
    func terminateReply() throws {
        let fixture = try ShellFixture()
        defer { fixture.remove() }
        let delegate = EchoPawAppDelegate()
        delegate.shell = fixture.shell
        var asked = 0
        let decline: (QuitQuestion) -> Bool = { _ in asked += 1; return false }
        let accept: (QuitQuestion) -> Bool = { _ in asked += 1; return true }

        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateNow, "Nothing is live")
        #expect(asked == 0)

        fixture.session.toggleCapture()
        try #require(fixture.session.isCaptureVisible)
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateCancel)
        #expect(delegate.terminateReply(for: nil, ask: accept) == .terminateNow)
        #expect(asked == 2)

        let logout = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass),
                                            eventID: AEEventID(kAEQuitApplication), targetDescriptor: nil,
                                            returnID: AEReturnID(kAutoGenerateReturnID),
                                            transactionID: AETransactionID(kAnyTransactionID))
        logout.setAttribute(NSAppleEventDescriptor(enumCode: OSType(kAEReallyLogOut)),
                            forKeyword: AEKeyword(kAEQuitReason))
        #expect(delegate.terminateReply(for: logout, ask: decline) == .terminateNow)

        fixture.shell.isResetting = true
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateNow)
        fixture.shell.isResetting = false

        delegate.systemWillPowerOff()
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateNow)
        #expect(asked == 2, "Logout, Reset and power off never asked")
    }

    /// The microphone counts as live from the moment it starts, since the streamer asked for it, and the question
    /// names only what is on. The capture worker is scripted, so no real microphone opens.
    @Test("Quitting asks while the microphone starts or listens, and Cancel keeps it listening")
    func terminateReplyWhileListening() async throws {
        let fixture = try ShellFixture(listens: true)
        defer { fixture.remove() }
        let delegate = EchoPawAppDelegate()
        delegate.shell = fixture.shell
        let mic = fixture.shell.mic
        var questions = [QuitQuestion]()
        let decline: (QuitQuestion) -> Bool = { questions.append($0); return false }

        mic.startListening(followsVoice: true)
        try #require(mic.state == .starting)
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateCancel, "Starting already counts")

        try await waitUntil { mic.state == .listening }
        #expect(!fixture.session.isCaptureVisible)
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateCancel)
        #expect(questions.count == 2)
        #expect(questions.allSatisfy { $0.listening && !$0.mascotVisible })
        #expect(questions.last?.message == "The microphone is listening. Quitting stops it.")
        #expect(mic.state == .listening, "Cancel leaves the microphone listening")
        #expect(delegate.terminateReply(for: nil, ask: { _ in true }) == .terminateNow, "Quit quits")

        mic.stop()
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateNow, "Nothing is live")
        #expect(questions.count == 2)
    }

    /// A cancelled logout posts no notice of its own, so before this fix the question never asked again in that run.
    @Test("A power-off notice lapses, so the question asks again after a cancelled logout")
    func powerOffNoticeLapses() throws {
        let fixture = try ShellFixture()
        defer { fixture.remove() }
        var clock = ContinuousClock.now
        let delegate = EchoPawAppDelegate(now: { clock })
        delegate.shell = fixture.shell
        var asked = 0
        let decline: (QuitQuestion) -> Bool = { _ in asked += 1; return false }
        fixture.session.toggleCapture()
        try #require(fixture.session.isCaptureVisible)

        delegate.systemWillPowerOff()
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateNow)
        clock = clock.advanced(by: EchoPawAppDelegate.powerOffGrace - .seconds(1))
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateNow, "Still inside the notice")
        #expect(asked == 0)

        clock = clock.advanced(by: .seconds(1))
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateCancel, "The logout was cancelled")
        #expect(asked == 1)
        let logout = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass),
                                            eventID: AEEventID(kAEQuitApplication), targetDescriptor: nil,
                                            returnID: AEReturnID(kAutoGenerateReturnID),
                                            transactionID: AETransactionID(kAnyTransactionID))
        logout.setAttribute(NSAppleEventDescriptor(enumCode: OSType(kAELogOut)), forKeyword: AEKeyword(kAEQuitReason))
        #expect(delegate.terminateReply(for: logout, ask: decline) == .terminateNow, "A later real logout never asks")
        #expect(asked == 1)

        delegate.systemWillPowerOff()
        #expect(delegate.terminateReply(for: nil, ask: decline) == .terminateNow, "A new notice starts over")
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let limit = ContinuousClock.now.advanced(by: .seconds(2))
        while !condition(), ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(2))
        }
        try #require(condition())
    }

    private func perform(_ title: String, in menu: NSMenu) throws {
        let index = try #require(menu.items.firstIndex { $0.title == title })
        menu.performActionForItem(at: index)
    }

    private func key(_ characters: String, code: Int, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                                      windowNumber: 0, context: nil, characters: characters,
                                      charactersIgnoringModifiers: characters, isARepeat: false,
                                      keyCode: UInt16(code)))
    }
}

@MainActor
private final class ButtonRecorder: NSObject {
    let record: (String) -> Void
    init(record: @escaping (String) -> Void) { self.record = record }
    @objc func press(_ sender: NSButton) { record(sender.title) }
}

/// A shell around the starter wolf with throwaway preferences. The microphone never starts unless `listens` gives it
/// a scripted capture worker, and the shortcut never registers, because nothing calls `start()` on it.
@MainActor
private struct ShellFixture {
    let preferences: TestPreferences
    let session: PreviewSession
    let shell: AppShell

    init(listens: Bool = false) throws {
        preferences = try TestPreferences()
        preferences.defaults.set(true, forKey: "useSampleCharacter")
        session = PreviewSession(preferences: preferences.defaults,
                                 characterStorage: preferences.folder.appending(path: "Characters"))
        let mic = listens
            ? LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, permissions: { .unknown },
                              discoverInputs: { [] }, preferences: preferences.defaults,
                              worker: ScriptedCapture([.ready])) { _ in }
            : LocalMicrophone(authorize: { false }, authorizeSpeech: { false }, activity: { _ in })
        let session = session
        shell = AppShell(session: session, mic: mic,
                         stopShortcut: StopShortcut(preferences: preferences.defaults) { session.emergencyStop() })
    }

    func remove() {
        if session.isCaptureVisible { session.toggleCapture() }
        shell.mic.stop()
        preferences.remove()
    }
}

@Suite("UI test storage")
struct UITestStorageTests {
    @Test("A new UI test run forgets saved window frames and sidebar splits, and nothing else")
    func forgetsWindowLayout() throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        let defaults = preferences.defaults
        defaults.set("42 31 740 596 0 0 1024 768 ", forKey: "NSWindow Frame dashboard")
        let split = "NSSplitView Subview Frames dashboard, SidebarNavigationSplitView"
        defaults.set(["0, 0, 200, 596, NO, NO"], forKey: split)
        defaults.set(true, forKey: "useSampleCharacter")

        UITestStorage.forgetWindowLayout(in: defaults)

        #expect(defaults.object(forKey: "NSWindow Frame dashboard") == nil)
        #expect(defaults.object(forKey: split) == nil)
        #expect(defaults.bool(forKey: "useSampleCharacter"))
    }
}
