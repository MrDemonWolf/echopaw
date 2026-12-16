//
//  StopShortcutTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Carbon.HIToolbox
import Foundation
import Testing
@testable import EchoPaw

@MainActor
@Suite("Emergency stop shortcut")
struct StopShortcutTests {
    @Test("It starts off and registers nothing until the streamer turns it on")
    func offByDefault() throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        let registrar = FakeRegistrar()
        let shortcut = StopShortcut(preferences: preferences.defaults, registrar: registrar) {}
        shortcut.start()

        #expect(!shortcut.isEnabled)
        #expect(shortcut.choice == .controlShiftCommandK)
        #expect(shortcut.status == .off)
        #expect(registrar.registered == nil)
        #expect(shortcut.problem == nil)
    }

    @Test("Turning it on registers the chosen chord exclusively, and turning it off unregisters it")
    func turnOnAndOff() throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        let registrar = FakeRegistrar()
        let shortcut = StopShortcut(preferences: preferences.defaults, registrar: registrar) {}
        shortcut.start()

        shortcut.isEnabled = true
        #expect(shortcut.status == .active)
        #expect(registrar.registered?.keyCode == UInt32(kVK_ANSI_K))
        #expect(registrar.registered?.modifiers == UInt32(controlKey | shiftKey | cmdKey))
        #expect(preferences.defaults.bool(forKey: StopShortcut.enabledKey))

        let unregistered = registrar.unregisterCount
        shortcut.choice = .controlShiftCommandPeriod
        #expect(registrar.registered?.keyCode == UInt32(kVK_ANSI_Period))
        #expect(registrar.unregisterCount == unregistered + 1, "The old chord goes before the new one registers")

        shortcut.isEnabled = false
        #expect(shortcut.status == .off)
        #expect(registrar.registered == nil)
    }

    @Test("Every chord holds Control, Shift and Command, so typing and Shift-Command shortcuts cannot set it off")
    func everyChoiceUsesThreeModifiers() {
        #expect(StopShortcut.Choice.modifiers == UInt32(controlKey | shiftKey | cmdKey))
        #expect(Set(StopShortcut.Choice.allCases.map(\.keyCode)).count == StopShortcut.Choice.allCases.count)
        for choice in StopShortcut.Choice.allCases {
            #expect(choice.title.hasPrefix("Control-Shift-Command-"))
        }
    }

    /// Control and Option together are the default VoiceOver modifier, so a chord holding both would take a
    /// VoiceOver command. Apple's Mac shortcuts list, read on 2026-12-16, has only T with Control-Shift-Command.
    @Test("No chord holds the VoiceOver modifier or a known macOS shortcut")
    func noChoiceTakesVoiceOverOrSystemShortcuts() {
        let voiceOver = UInt32(controlKey | optionKey)
        #expect(StopShortcut.Choice.modifiers & voiceOver != voiceOver)
        #expect(!StopShortcut.Choice.allCases.map(\.keyCode).contains(UInt32(kVK_ANSI_T)))
    }

    @Test("A press runs only the stop, and a stale press after turning it off does nothing")
    func pressOnlyStops() throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        let registrar = FakeRegistrar()
        var stops = 0
        let shortcut = StopShortcut(preferences: preferences.defaults, registrar: registrar) { stops += 1 }
        shortcut.start()
        shortcut.isEnabled = true
        let press = try #require(registrar.pressed)

        press()
        press()
        #expect(stops == 2, "Each press calls the stop. The stop itself ignores a second press while stopped.")

        shortcut.isEnabled = false
        press()
        #expect(stops == 2)
    }

    @Test("A press stops the session and never resumes or unmutes it")
    func pressNeverResumes() throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        preferences.defaults.set(true, forKey: "useSampleCharacter")
        let session = PreviewSession(preferences: preferences.defaults,
                                     characterStorage: preferences.folder.appending(path: "Characters"))
        let registrar = FakeRegistrar()
        let shortcut = StopShortcut(preferences: preferences.defaults, registrar: registrar) { [weak session] in
            session?.emergencyStop()
        }
        shortcut.start()
        shortcut.isEnabled = true
        let press = try #require(registrar.pressed)

        press()
        #expect(session.isStopped)
        #expect(session.isMuted)
        press()
        #expect(session.isStopped, "A second press leaves the session stopped")
        session.resume()
        #expect(!session.isStopped)
        #expect(session.isMuted, "Resume leaves speech muted, and the shortcut has no unmute")
    }

    @Test("A chord another app holds reads as taken, with a message, and registers nothing")
    func takenChord() throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        let registrar = FakeRegistrar()
        registrar.result = OSStatus(eventHotKeyExistsErr)
        var stops = 0
        let shortcut = StopShortcut(preferences: preferences.defaults, registrar: registrar) { stops += 1 }
        shortcut.start()
        shortcut.isEnabled = true

        #expect(shortcut.status == .taken)
        #expect(shortcut.problem == "Another app already uses Control-Shift-Command-K, so this shortcut is off. "
            + "Choose another shortcut.")
        #expect(registrar.registered == nil)
        registrar.pressed?()
        #expect(stops == 0)

        registrar.result = OSStatus(paramErr)
        shortcut.choice = .controlShiftCommandS
        #expect(shortcut.status == .failed(OSStatus(paramErr)))
        #expect(shortcut.problem?.contains("Control-Shift-Command-S") == true)

        registrar.result = noErr
        shortcut.choice = .controlShiftCommandPeriod
        #expect(shortcut.status == .active)
        #expect(shortcut.problem == nil)
    }

    @Test("A saved shortcut waits for launch to finish, then registers")
    func savedShortcutRegistersOnStart() throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        preferences.defaults.set(true, forKey: StopShortcut.enabledKey)
        preferences.defaults.set(StopShortcut.Choice.controlShiftCommandS.rawValue, forKey: StopShortcut.choiceKey)
        let registrar = FakeRegistrar()
        let shortcut = StopShortcut(preferences: preferences.defaults, registrar: registrar) {}

        #expect(shortcut.isEnabled)
        #expect(shortcut.choice == .controlShiftCommandS)
        #expect(registrar.registered == nil)
        #expect(shortcut.status == .off)
        shortcut.start()
        #expect(shortcut.status == .active)
        #expect(registrar.registered?.keyCode == UInt32(kVK_ANSI_S))
    }

    /// Uses the real Carbon registrar with an unusual chord: a second exclusive registration of the same chord comes
    /// back as eventHotKeyExistsErr, which the General page reports as taken.
    @Test("The Carbon registrar reports a chord that is already registered")
    func carbonReportsTakenChord() throws {
        let first = CarbonHotKey()
        let second = CarbonHotKey()
        defer {
            first.unregister()
            second.unregister()
        }
        let chord = (keyCode: UInt32(kVK_F19), modifiers: StopShortcut.Choice.modifiers)
        try #require(first.register(keyCode: chord.keyCode, modifiers: chord.modifiers) {} == noErr)
        #expect(second.register(keyCode: chord.keyCode, modifiers: chord.modifiers) {}
            == OSStatus(eventHotKeyExistsErr))
        first.unregister()
        #expect(second.register(keyCode: chord.keyCode, modifiers: chord.modifiers) {} == noErr)
    }
}

@MainActor
private final class FakeRegistrar: HotKeyRegistrar {
    var result = noErr
    private(set) var registered: (keyCode: UInt32, modifiers: UInt32)?
    private(set) var pressed: (@MainActor () -> Void)?
    private(set) var unregisterCount = 0

    func register(keyCode: UInt32, modifiers: UInt32, pressed: @escaping @MainActor () -> Void) -> OSStatus {
        guard result == noErr else { return result }
        registered = (keyCode, modifiers)
        self.pressed = pressed
        return noErr
    }

    func unregister() {
        unregisterCount += 1
        registered = nil
    }
}
