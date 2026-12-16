//
//  SessionButtons.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// A button label that keeps the width of its widest title, so the controls after it stay put when the title changes.
/// On the 2026-12-16 tour, Try Talk… moved from x 460 to x 472 when Mute speech became Unmute speech (design review
/// round 2, A11). The other titles are drawn hidden, and the button sets its accessibility name to the shown title.
struct SteadyLabel: View {
    struct Variant: Equatable {
        let title: String
        let systemImage: String
    }

    let current: Variant
    let variants: [Variant]
    /// Plays the symbol Replace effect when the variant changes, while the title swaps at once (design review round 2,
    /// B9). Mute speech uses it.
    var replacesSymbol = false

    var body: some View {
        ZStack {
            ForEach(variants.indices, id: \.self) { index in
                Label(variants[index].title, systemImage: variants[index].systemImage)
                    .hidden()
                    .accessibilityHidden(true)
            }
            if replacesSymbol {
                Label { Text(current.title) } icon: { ReplacingSymbol(systemName: current.systemImage) }
            } else {
                Label(current.title, systemImage: current.systemImage)
            }
        }
    }
}

/// Mute speech or Unmute speech. The symbol shows the current state, the convention the design review kept. The title
/// swaps in place, so the second click of a double click is ignored and cannot unmute right after a mute.
struct MuteSpeechButton: View {
    static let mute = SteadyLabel.Variant(title: "Mute speech", systemImage: "speaker.wave.2")
    static let unmute = SteadyLabel.Variant(title: "Unmute speech", systemImage: "speaker.slash")

    let session: PreviewSession

    var body: some View {
        let current = session.isMuted ? Self.unmute : Self.mute
        Button(action: DoubleClickGuard.guarded(turnsOff: !session.isMuted, session.toggleMute)) {
            SteadyLabel(current: current, variants: [Self.mute, Self.unmute], replacesSymbol: true)
        }
        .accessibilityLabel(current.title)
        .disabled(session.isStopped)
    }
}

/// Start listening, Cancel listening or Stop listening, with the input and the mouth switch saved on Microphone. The
/// Dashboard control row, the still-off row and Microphone all use this one button, so the titles match everywhere.
/// Listening starts off at every launch and turns on only when a person chooses to start it, here or in a menu. The
/// first start asks macOS for microphone access. The title swaps in place, so the second click of a double click is ignored and cannot
/// start listening again right after a stop.
struct ListeningButton: View {
    static let start = SteadyLabel.Variant(title: "Start listening", systemImage: "waveform.slash")
    static let stop = SteadyLabel.Variant(title: "Stop listening", systemImage: "waveform")
    static let cancel = SteadyLabel.Variant(title: "Cancel listening", systemImage: "waveform")
    /// Help for a stop, shared with the toolbar microphone button.
    static let stopHelp = "Stop microphone listening"

    /// The title and symbol for a microphone state. The symbol shows the current state, as Mute speech does.
    static func variant(for state: LocalMicrophone.State) -> SteadyLabel.Variant {
        switch state {
        case .off: start
        case .starting: cancel
        case .listening: stop
        }
    }

    let mic: LocalMicrophone
    let session: PreviewSession
    @AppStorage(LocalMicrophone.Keys.followsVoice) private var followsVoice = true

    var body: some View {
        let current = Self.variant(for: mic.state)
        Button(action: DoubleClickGuard.guarded(turnsOff: mic.state != .off, toggle)) {
            SteadyLabel(current: current, variants: [Self.start, Self.stop, Self.cancel])
        }
        .accessibilityLabel(current.title)
        // Starting needs the checks Microphone explains; stopping or cancelling works unless stopped or in Talk.
        .disabled(mic.state == .off
                  ? !mic.canStartListening(followsVoice: followsVoice, isStopped: session.isStopped)
                  : session.isStopped || mic.isTalkActive || mic.requestingTalkAccess)
        .help(help)
    }

    private var help: String {
        if mic.state != .off { return ListeningButton.stopHelp }
        if session.isStopped { return "Stopped. Resume to start listening." }
        if mic.isTalkActive || mic.requestingTalkAccess { return "End Talk to start listening." }
        if mic.permissions.microphone == .denied { return PrivacyPane.turnOn([.microphone]) }
        if !followsVoice { return "On Microphone, turn on \(MicrophonePreferences.followsVoiceTitle) to start listening." }
        return "Moves your character’s mouth when you speak. Listening stays on this Mac."
    }

    private func toggle() {
        if mic.state != .off {
            mic.stop()
        } else {
            mic.startListening(followsVoice: followsVoice)
        }
    }
}
