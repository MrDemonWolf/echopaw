//
//  MicrophonePreferences.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI

struct MicrophonePreferences: View {
    /// One name for the feature that moves the character's mouth with the microphone (design review round 2, C11).
    /// Settled in the copy pass on 2026-12-16. The Playback status on Dashboard and Character reads it too, and the
    /// docs use the same two words.
    static let featureName = "Mouth movement"
    static let followsVoiceTitle = "Move your character’s mouth when you speak"
    static let stoppedReason = "Stopped. Resume to use the microphone."
    static let followsVoiceOffReason = "Turn on \(followsVoiceTitle) to start."
    static let inputLockedReason = "Stop listening to change the input."
    static let talkBlockedReason = "Stop listening to use Talk."
    /// VoiceOver hears that a Talk turn heard words, never the words, because its speech can reach a captured track
    /// (design review round 2, C18).
    static let wordsHeardAnnouncement = "Talk heard words. They show under Heard locally."

    let mic: LocalMicrophone
    let session: PreviewSession
    /// Opens the Output page when the selected output is missing.
    var chooseOutput: (() -> Void)? = nil
    @AppStorage(LocalMicrophone.Keys.followsVoice) private var followsVoice = true
    @Environment(\.appearsActive) private var windowIsActive
    @GestureState private var holdingTalk = false
    @State private var heldTurn: UUID?

    private var canUseTalk: Bool {
        windowIsActive && !session.isStopped && (mic.state == .off || mic.isTalkActive)
    }

    /// Listening that moves the mouth holds the microphone, so Talk waits for it to stop.
    private var listeningBlocksTalk: Bool { mic.state != .off && !mic.isTalkActive }

    private var talkStatus: String {
        guard mic.isTalkActive else { return "Up to eight seconds" }
        return mic.state == .listening ? "Listening locally. Speak now." : "Getting the microphone ready…"
    }

    private var microphoneBlocked: Bool { mic.permissions.microphone == .denied }

    /// Why Start listening is disabled. The stopped row above already explains a stop.
    private var listeningReason: String? {
        guard mic.state == .off, !session.isStopped else { return nil }
        if microphoneBlocked { return PrivacyPane.turnOn([.microphone]) }
        return followsVoice ? nil : Self.followsVoiceOffReason
    }

    var body: some View {
        if session.isStopped {
            Section {
                NoticeLabel(Self.stoppedReason, systemImage: "stop.circle")
                    .accessibilityIdentifier("microphone.stoppedReason")
            }
        }
        mouthMovement
        talkRehearsal
    }

    // MARK: Mouth movement

    private var mouthMovement: some View {
        Section {
            Picker(selection: Binding(get: { mic.selectedInput }, set: { mic.selectInput($0) })) {
                Text("System Default").tag("")
                ForEach(mic.inputs) { Text($0.name).tag($0.id) }
                if let missing = mic.missingInputTitle {
                    Text(missing).tag(mic.selectedInput)
                }
            } label: {
                Text("Input device")
                // The streamer has to act on this reason, so it keeps full contrast.
                if mic.state != .off { Text(Self.inputLockedReason).foregroundStyle(.primary) }
            }
            .disabled(mic.state != .off || session.isStopped)
            Toggle(Self.followsVoiceTitle, isOn: $followsVoice)
                .disabled(mic.state != .off || session.isStopped)
            HStack(alignment: .top, spacing: EP.space4) {
                PreviewSurface(session: session)
                    .frame(width: 132, height: 152)
                VStack(alignment: .leading, spacing: EP.space3) {
                    sensitivity
                    InputLevelRow(mic: mic)
                    listeningRow
                    messages(for: .mouthMovement)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } header: {
            Text(Self.featureName)
        }
        .onAppear { mic.refreshInputs() }
    }

    /// Higher sensitivity lowers the level the mouth opens at, so the decibel number goes down as the slider goes up.
    /// The value beside the slider names what the number is, and VoiceOver hears a percentage that rises with the
    /// slider before it (copy pass, 2026-12-16).
    private var sensitivity: some View {
        LabeledContent {
            HStack(spacing: EP.space2) {
                // No step: on macOS a stepped slider draws a tick for each of the 48 decibels. The microphone rounds
                // to whole decibels instead.
                Slider(value: Binding(get: { -mic.opensAt }, set: { mic.setOpensAt(-$0) }),
                       in: -VoiceGate.thresholds.upperBound ... -VoiceGate.thresholds.lowerBound) {
                    Text("Sensitivity")
                }
                .labelsHidden()
                .frame(maxWidth: 200)
                .accessibilityValue(Self.sensitivitySpokenValue(mic.opensAt))
                .accessibilityHint("Higher sensitivity moves the mouth for quieter speech.")
                // One line, so the slider gives up the width instead. At the 740-point minimum window the value
                // wrapped onto two lines (headless render, 2026-12-16).
                Text(Self.opensAtValue(mic.opensAt))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        } label: {
            Text("Sensitivity")
        }
    }

    private var listeningRow: some View {
        let reason = listeningReason
        return LabeledContent {
            HStack(spacing: EP.space2) {
                if microphoneBlocked && mic.state == .off {
                    Button(PrivacyPane.openTitle) { NSWorkspace.shared.open(PrivacyPane.microphone.settingsURL) }
                }
                // The same button as the Dashboard and the still-off row, so its titles, its rule for when it works
                // and its double click guard match everywhere. Text only, like the other buttons on this page.
                ListeningButton(mic: mic, session: session)
                    .labelStyle(.titleOnly)
                    .accessibilityHint(reason ?? "")
            }
        } label: {
            Text("Microphone")
            Text(mic.state.rawValue)
            if let reason { Text(reason).foregroundStyle(.primary) }
        }
    }

    // MARK: Talk rehearsal

    private var talkRehearsal: some View {
        Section {
            LabeledContent("Sample line") {
                Button(session.testOutputActionTitle,
                       action: DoubleClickGuard.guarded(turnsOff: session.audio.isPlaying, session.toggleTestOutput))
                    .disabled(!session.canControlTestOutput)
            }
            // The stopped row at the top of the page already names a stop, so this row covers a missing
            // output, mute and errors. Resume stays on Dashboard, Character and the Session menu.
            if !session.isStopped {
                PlaybackReason(session: session, chooseOutput: chooseOutput)
            }
            if mic.hasTalkAccess {
                talkRow
                if let transcript = mic.rehearsalTranscript {
                    LabeledContent("Heard locally") { Text(transcript) }
                        .privacySensitive()
                }
            } else {
                accessRow
            }
            messages(for: .talk)
        } header: {
            Text("Talk rehearsal")
        } footer: {
            Text("Try the sample line, then Talk. Wait for Listening locally before speaking. The transcript stays on this Mac and clears after five seconds.")
        }
        .onChange(of: holdingTalk) { _, holding in
            Self.holdChanged(holding, turn: &heldTurn, begin: beginTalk) { mic.endTalk($0) }
        }
        .onChange(of: windowIsActive) { _, active in
            if active { mic.refreshInputs() } else { mic.cancelTalk() }
        }
        .onChange(of: mic.state) { _, state in
            if mic.isTalkActive && state == .listening {
                VoiceOverAnnouncer.shared.announce("Listening locally. Speak now.")
            }
        }
        .onChange(of: mic.rehearsalTranscript != nil) { _, heard in
            if heard { VoiceOverAnnouncer.shared.announce(Self.wordsHeardAnnouncement) }
        }
        .onDisappear { mic.cancelTalk() }
    }

    private var talkRow: some View {
        let reason = listeningBlocksTalk ? Self.talkBlockedReason : nil
        return LabeledContent {
            HStack {
                let held = Self.looksHeld(turn: heldTurn, isTalkActive: mic.isTalkActive)
                Label("Hold to Talk", systemImage: held ? "mic.fill" : "mic")
                    // A custom label does not dim itself, so match the disabled Start Talk beside it.
                    .foregroundStyle(canUseTalk ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                    .padding(.horizontal, EP.space3)
                    .padding(.vertical, EP.space2)
                    // A custom control needs its own press state, so the fill deepens while held.
                    .background(held ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.quaternary),
                                in: RoundedRectangle(cornerRadius: EP.radiusControl))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).updating($holdingTalk) { _, pressed, _ in
                        pressed = true
                    })
                    .accessibilityHidden(true)
                // End Talk turns back into Start Talk in place, so a double click cannot start a second turn.
                Button(mic.isTalkActive ? "End Talk" : "Start Talk",
                       action: DoubleClickGuard.guarded(turnsOff: mic.isTalkActive) {
                           if mic.isTalkActive { mic.endTalk() } else { beginTalk() }
                       })
                .help(reason ?? "")
                .accessibilityHint(reason ?? "Starts or ends a local microphone test that lasts up to eight seconds.")
            }
            .disabled(!canUseTalk)
        } label: {
            Text("Talk")
            if let reason { Text(reason).foregroundStyle(.primary) } else { Text(talkStatus) }
        }
    }

    /// Before the first ask, one button asks for both permissions. Once macOS has a denial on record it never asks
    /// again, so the row names the pane to change and opens Privacy & Security instead.
    @ViewBuilder
    private var accessRow: some View {
        let blocked = mic.permissions.blockedPanes
        if let pane = blocked.first {
            LabeledContent {
                Button(PrivacyPane.openTitle) { NSWorkspace.shared.open(pane.settingsURL) }
            } label: {
                Text("Permission needed")
                Text(PrivacyPane.turnOn(blocked)).foregroundStyle(.primary)
            }
        } else {
            let reason = listeningBlocksTalk ? Self.talkBlockedReason : nil
            LabeledContent {
                // At the minimum window a 3 to 7 point strip of the Dashboard's Try Talk… overlaps this button (final
                // check, 2026-12-16), so the second click of a double click there could open the permission prompt.
                Button(mic.requestingTalkAccess ? "Requesting access…" : "Allow microphone and speech access…",
                       action: DoubleClickGuard.guarded { Task { await mic.requestTalkAccess() } })
                .disabled(!canUseTalk || mic.requestingTalkAccess)
                .help(reason ?? "")
                .accessibilityHint(reason ?? "")
            } label: {
                Text("Microphone access")
                if let reason { Text(reason).foregroundStyle(.primary) } else { Text("Needed for Talk") }
            }
        }
    }

    // MARK: Shared

    /// A message under the feature it is about. A note asks for nothing, so it is dimmed. A blocker keeps full
    /// contrast and a warning symbol. A permission blocker that the status rows already explain is not repeated.
    @ViewBuilder
    private func messages(for feature: MicrophoneMessage.Feature) -> some View {
        if let message = mic.message, message.feature == feature,
           message.pane.map({ !mic.permissions.blockedPanes.contains($0) }) ?? true {
            NoticeLabel(message)
            if !message.isNote, let pane = message.pane {
                Button(PrivacyPane.openTitle) { NSWorkspace.shared.open(pane.settingsURL) }
            }
        }
    }

    static func decibels(_ value: Double) -> String { "\(Int(value.rounded())) dB" }

    /// The value beside the Sensitivity slider: the level the mouth opens at.
    static func opensAtValue(_ opensAt: Double) -> String { "Opens at " + decibels(opensAt) }

    /// What VoiceOver reads for the Sensitivity slider. The percentage goes up as the slider does, so an increment
    /// never sounds like a step down, and the level is spelled out so a minus sign is not skipped or read as a hyphen.
    /// Reasoned, not measured: no accessibility probe works on this page.
    static func sensitivitySpokenValue(_ opensAt: Double) -> String {
        let range = VoiceGate.thresholds
        let level = min(range.upperBound, max(range.lowerBound, opensAt.rounded()))
        let percent = Int(((range.upperBound - level) / (range.upperBound - range.lowerBound) * 100).rounded())
        let spokenLevel = level < 0 ? "minus \(Int(-level))" : "\(Int(level))"
        return "\(percent)%, mouth opens at \(spokenLevel) decibels"
    }

    /// What a press or release of Hold to Talk does. A press starts a turn on mouse down, so it goes through the double
    /// click guard like Start Talk. Navigation buttons are not guarded, and on 2026-12-16 a probe build at the minimum
    /// window, with speech muted and Talk access granted, put the Dashboard's Try Talk… center inside Hold to Talk, so
    /// the second click of a double click there started a Talk turn. A release always ends the turn its press started.
    static func holdChanged(_ holding: Bool, turn: inout UUID?, clickGuard: DoubleClickGuard = .shared,
                            begin: () -> UUID?, end: (UUID) -> Void) {
        if holding {
            clickGuard.run { turn = begin() }
        } else if let held = turn {
            turn = nil
            end(held)
        }
    }

    /// Whether Hold to Talk shows its pressed fill and filled microphone. The look follows the turn, not the pointer, so
    /// a press the double click guard ignored, or one that could not start a turn, never looks like the microphone is
    /// held, and a turn that times out or ends while the pointer is still down stops looking held.
    static func looksHeld(turn: UUID?, isTalkActive: Bool) -> Bool {
        turn != nil && isTalkActive
    }

    @discardableResult
    private func beginTalk() -> UUID? {
        guard canUseTalk, mic.hasTalkAccess else { return nil }
        let session = session
        return mic.beginTalk(deviceID: mic.selectedInput, preparePlayback: session.prepareTalk) { [weak session] in
            session?.releaseTalk()
        }
    }
}

/// The Input level row. It is the only view that reads the level, so each meter tick redraws this row alone and not the
/// whole Mouth movement section. Levels draw on screen only. VoiceOver reads whether the meter is live, never a
/// reading, so nothing is announced per tick and no level leaves the page.
private struct InputLevelRow: View {
    let mic: LocalMicrophone

    var body: some View {
        LabeledContent {
            InputLevelMeter(level: mic.inputLevel, opensAt: mic.opensAt)
                .frame(maxWidth: 240)
        } label: {
            Text("Input level")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("Input level")
        .accessibilityValue(mic.inputLevel == nil ? "Off" : "On. The level shows on screen and is not read aloud.")
    }
}

/// A coarse meter of 24 segments with a marker where the mouth opens. Lit segments past the marker take the accent,
/// so the streamer can see when speech is loud enough without reading a number.
private struct InputLevelMeter: View {
    let level: MicrophoneLevel?
    let opensAt: Double
    private static let segments = 24

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                HStack(spacing: 2) {
                    ForEach(0..<Self.segments, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 1.5).fill(fill(for: index))
                    }
                }
                .frame(height: EP.space2)
                Capsule()
                    .fill(.primary)
                    .frame(width: 2, height: EP.space4)
                    .offset(x: MicrophoneLevel.fraction(of: opensAt) * proxy.size.width - 1)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: EP.space4)
    }

    private func fill(for index: Int) -> AnyShapeStyle {
        let step = -MicrophoneLevel.floor / Double(Self.segments)
        let low = MicrophoneLevel.floor + Double(index) * step
        guard let level, level.decibels > low else { return AnyShapeStyle(.quaternary) }
        return low >= opensAt ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)
    }
}
