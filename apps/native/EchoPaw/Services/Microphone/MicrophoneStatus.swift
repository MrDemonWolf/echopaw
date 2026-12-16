//
//  MicrophoneStatus.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AVFoundation
import Speech

/// A message from the microphone and how much it matters. The Microphone page shows it beside the feature it is
/// about, and dims it only when it is a note.
struct MicrophoneMessage: Equatable, Sendable {
    enum Severity: Sendable {
        /// Asks for nothing, such as a Talk turn that heard no words.
        case note
        /// A reason the streamer must act on, such as a permission or capture failure.
        case blocker
    }

    /// The box on the Microphone page that shows the message.
    enum Feature: Sendable {
        case mouthMovement, talk
    }

    let text: String
    let severity: Severity
    let feature: Feature
    /// The Privacy & Security pane that fixes the problem, when macOS will not ask again.
    var pane: PrivacyPane?

    var isNote: Bool { severity == .note }
}

/// Every message the microphone writes itself lives here, so each one is worded in one place. Capture failures come
/// from the input worker and are always blockers.
extension MicrophoneMessage {
    static let noWordsRecognized = MicrophoneMessage(
        text: "No words recognized. Wait for Listening locally before speaking.", severity: .note, feature: .talk)
    static let talkTimedOut = MicrophoneMessage(
        text: "Talk timed out. Start a new rehearsal when ready.", severity: .note, feature: .talk)
    static let wakePhraseHeard = MicrophoneMessage(
        text: "Wake phrase heard locally.", severity: .note, feature: .mouthMovement)

    static func accessOff(_ pane: PrivacyPane, for feature: Feature) -> MicrophoneMessage {
        MicrophoneMessage(text: PrivacyPane.turnOn([pane]), severity: .blocker, feature: feature, pane: pane)
    }

    /// The input is unplugged or gone. The saved name lets the message say which one.
    static func inputNotConnected(named name: String?, for feature: Feature) -> MicrophoneMessage {
        let input = name ?? "The selected input"
        return MicrophoneMessage(text: "\(input) is not connected. Reconnect it or choose another input.",
                                 severity: .blocker, feature: feature)
    }

    static func failure(_ reason: String, for feature: Feature) -> MicrophoneMessage {
        MicrophoneMessage(text: reason, severity: .blocker, feature: feature)
    }
}

/// A System Settings pane that holds one of the permissions EchoPaw needs.
enum PrivacyPane: String, Sendable {
    case microphone = "Microphone"
    case speechRecognition = "Speech Recognition"

    static let openTitle = "Open Privacy & Security…"

    /// 2026-12-16, macOS 27.0.1: the Privacy & Security settings extension declares the legacy identifier
    /// com.apple.preference.security and carries the Privacy_Microphone and Privacy_SpeechRecognition anchors.
    /// Apple does not document these URLs, so check that each opens its pane on macOS 15 and 26.
    var settingsURL: URL {
        let anchor = switch self {
        case .microphone: "Privacy_Microphone"
        case .speechRecognition: "Privacy_SpeechRecognition"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?" + anchor)!
    }

    /// Names the panes the streamer has to change, for example under Microphone in Privacy & Security.
    static func turnOn(_ panes: [PrivacyPane]) -> String {
        let names = panes.map(\.rawValue).formatted(.list(type: .and))
        return "Turn on EchoPaw under \(names) in Privacy & Security."
    }
}

/// Whether macOS lets EchoPaw use one capability. Restricted counts as denied: neither prompts again.
enum PermissionStatus: Sendable, Equatable {
    case notDetermined, allowed, denied

    init(_ status: AVAuthorizationStatus) {
        switch status {
        case .authorized: self = .allowed
        case .notDetermined: self = .notDetermined
        case .denied, .restricted: self = .denied
        @unknown default: self = .denied
        }
    }

    init(_ status: SFSpeechRecognizerAuthorizationStatus) {
        switch status {
        case .authorized: self = .allowed
        case .notDetermined: self = .notDetermined
        case .denied, .restricted: self = .denied
        @unknown default: self = .denied
        }
    }
}

/// Talk needs both the microphone and on-device speech recognition. Mouth movement needs only the microphone.
struct TalkPermissions: Sendable, Equatable {
    var microphone: PermissionStatus
    var speech: PermissionStatus

    static let unknown = TalkPermissions(microphone: .notDetermined, speech: .notDetermined)

    var allowsTalk: Bool { microphone == .allowed && speech == .allowed }

    /// Panes macOS will not ask about again, so only System Settings can turn them on.
    var blockedPanes: [PrivacyPane] {
        (microphone == .denied ? [.microphone] : []) + (speech == .denied ? [.speechRecognition] : [])
    }

    /// Reads both statuses. Reading never shows a prompt.
    static func current() -> TalkPermissions {
        TalkPermissions(microphone: PermissionStatus(AVCaptureDevice.authorizationStatus(for: .audio)),
                        speech: PermissionStatus(SFSpeechRecognizer.authorizationStatus()))
    }
}

/// A connected audio input, by the ID EchoPaw saves and the name the streamer sees.
struct MicrophoneInput: Sendable, Equatable, Identifiable {
    let id: String
    let name: String

    static func connected() -> [MicrophoneInput] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio,
                                         position: .unspecified)
            .devices.map { MicrophoneInput(id: $0.uniqueID, name: $0.localizedName) }
    }

    /// Lists inputs off the main thread. On 2026-12-16 a standalone probe took 2.3, 1.1 and 0.96 seconds for the first
    /// listing in three of five processes, and Microphone listed on the main thread as it opened, so the app stalled
    /// while the streamer was clicking. `list` is for tests.
    @concurrent static func discover(_ list: @Sendable () -> [MicrophoneInput] = connected) async -> [MicrophoneInput] {
        list()
    }
}
