//
//  StopShortcut.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Carbon.HIToolbox
import Foundation
import Observation

/// Registers one system-wide key chord. `CarbonHotKey` is the real one, and tests use a fake.
@MainActor
protocol HotKeyRegistrar: AnyObject {
    /// Registers the chord for this app alone and calls `pressed` on each press. Returns the Carbon status, which is
    /// `eventHotKeyExistsErr` when another app already holds the chord.
    func register(keyCode: UInt32, modifiers: UInt32, pressed: @escaping @MainActor () -> Void) -> OSStatus
    func unregister()
}

/// A shortcut that runs Emergency stop while another app, such as OBS or a game, is in front.
///
/// It is off until the streamer turns it on in General, and a press only ever calls the stop. It never resumes,
/// unmutes or opens anything. Spike findings from 2026-12-16 are in docs/architecture/native.md.
@MainActor
@Observable
final class StopShortcut {
    /// The chords on offer. Each holds Control, Shift and Command: Control-Shift-Command-K adds Control to the in-app
    /// Emergency Stop, Shift-Command-K. Ordinary typing and the app's own Shift-Command shortcuts cannot set one off.
    ///
    /// None holds Control and Option together, the default VoiceOver modifier, so no choice takes a VoiceOver command
    /// from a streamer who uses one. The earlier Control-Option-Command chords did: VO-Command-K and VO-Command-S are
    /// VoiceOver search commands, and macOS uses Control-Option-Command-Period to increase contrast. None of the three
    /// is a macOS shortcut on Apple's list, whose only Control-Shift-Command entry is T. Sources read on 2026-12-16:
    /// https://support.apple.com/guide/voiceover/general-commands-cpvokys01/mac (the VO modifier),
    /// https://support.apple.com/guide/voiceover/search-commands-cpvokys08/mac (VO-Command-K and S) and
    /// https://support.apple.com/en-us/102650 (Mac keyboard shortcuts).
    ///
    /// A fixed list keeps every choice readable by VoiceOver and Full Keyboard Access.
    enum Choice: String, CaseIterable, Identifiable {
        case controlShiftCommandK
        case controlShiftCommandS
        case controlShiftCommandPeriod

        static let modifiers = UInt32(controlKey | shiftKey | cmdKey)

        var id: Self { self }

        /// The chord in words, as menus and VoiceOver say it.
        var title: String {
            switch self {
            case .controlShiftCommandK: "Control-Shift-Command-K"
            case .controlShiftCommandS: "Control-Shift-Command-S"
            case .controlShiftCommandPeriod: "Control-Shift-Command-Period"
            }
        }

        /// The key's position on an ANSI keyboard. Carbon matches the position, not the printed letter.
        var keyCode: UInt32 {
            switch self {
            case .controlShiftCommandK: UInt32(kVK_ANSI_K)
            case .controlShiftCommandS: UInt32(kVK_ANSI_S)
            case .controlShiftCommandPeriod: UInt32(kVK_ANSI_Period)
            }
        }
    }

    enum Status: Equatable {
        /// Turned off, or not started yet.
        case off
        /// Registered. A press runs Emergency stop.
        case active
        /// Another app already registered the same chord, so this one is not registered.
        case taken
        /// macOS refused the chord for another reason, so it is not registered.
        case failed(OSStatus)
    }

    static let enabledKey = "stopShortcutEnabled"
    static let choiceKey = "stopShortcutChoice"

    private(set) var status = Status.off

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            preferences.set(isEnabled, forKey: Self.enabledKey)
            apply()
        }
    }

    var choice: Choice {
        didSet {
            guard choice != oldValue else { return }
            preferences.set(choice.rawValue, forKey: Self.choiceKey)
            apply()
        }
    }

    @ObservationIgnored private let preferences: UserDefaults
    @ObservationIgnored private let registrar: any HotKeyRegistrar
    @ObservationIgnored private let stop: @MainActor () -> Void
    @ObservationIgnored private var started = false

    /// `stop` must be Emergency stop and nothing else.
    init(preferences: UserDefaults, registrar: (any HotKeyRegistrar)? = nil, stop: @escaping @MainActor () -> Void) {
        self.preferences = preferences
        self.registrar = registrar ?? CarbonHotKey()
        self.stop = stop
        isEnabled = preferences.bool(forKey: Self.enabledKey)
        choice = preferences.string(forKey: Self.choiceKey).flatMap(Choice.init(rawValue:)) ?? .controlShiftCommandK
    }

    /// Registers the saved shortcut when it is on. The app calls this once it has finished launching.
    func start() {
        started = true
        apply()
    }

    /// Why the shortcut is not working although it is turned on, or nil.
    var problem: String? {
        switch status {
        case .taken:
            "Another app already uses \(choice.title), so this shortcut is off. Choose another shortcut."
        case .failed(let code):
            "macOS did not accept \(choice.title) (error \(code)), so this shortcut is off. Choose another shortcut."
        case .off, .active:
            nil
        }
    }

    /// Drops any old registration first, so a failed change never leaves the previous chord working unseen.
    private func apply() {
        registrar.unregister()
        guard started, isEnabled else {
            status = .off
            return
        }
        let result = registrar.register(keyCode: choice.keyCode, modifiers: Choice.modifiers) { [weak self] in
            self?.pressed()
        }
        status = switch result {
        case noErr: .active
        case OSStatus(eventHotKeyExistsErr): .taken
        default: .failed(result)
        }
    }

    /// A press that arrives after the shortcut was turned off or changed does nothing.
    private func pressed() {
        guard isEnabled, status == .active else { return }
        stop()
    }
}
