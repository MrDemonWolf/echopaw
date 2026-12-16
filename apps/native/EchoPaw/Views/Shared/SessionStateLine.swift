//
//  SessionStateLine.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

extension PreviewSession.SessionPart {
    /// What a part is doing now, as words and a symbol.
    struct Status: Equatable {
        let state: String
        let symbol: String
        let isOn: Bool
    }

    /// The part's name. The Dashboard state line and the still-off row share these words.
    var name: String {
        switch self {
        case .mascotWindow: "Mascot window"
        case .listening: "Microphone"
        case .speech: "Speech"
        }
    }

    /// A stable name for accessibility identifiers.
    var identifier: String {
        switch self {
        case .mascotWindow: "mascotWindow"
        case .listening: "listening"
        case .speech: "speech"
        }
    }

    /// Reads the part's state from the session and the microphone. Without a microphone, listening reads Off.
    @MainActor func status(session: PreviewSession, mic: LocalMicrophone?) -> Status {
        switch self {
        case .mascotWindow: session.isCaptureVisible ? Self.windowOpen : Self.windowHidden
        case .listening: Self.listeningStatus(mic?.state ?? .off)
        case .speech: session.isMuted ? Self.speechMuted : Self.speechOn
        }
    }

    /// Every status the part can show, so the still-off row can hold a state label at its widest.
    var statuses: [Status] {
        switch self {
        case .mascotWindow: [Self.windowHidden, Self.windowOpen]
        case .listening: [LocalMicrophone.State.off, .starting, .listening].map(Self.listeningStatus)
        case .speech: [Self.speechMuted, Self.speechOn]
        }
    }

    private static let windowOpen = Status(state: "Open", symbol: "macwindow.on.rectangle", isOn: true)
    private static let windowHidden = Status(state: "Hidden", symbol: "macwindow", isOn: false)
    private static let speechOn = Status(state: "On", symbol: "speaker.wave.2", isOn: true)
    private static let speechMuted = Status(state: "Muted", symbol: "speaker.slash", isOn: false)

    /// The same words as the Listening row on Microphone: Off, Starting… or Listening locally.
    private static func listeningStatus(_ state: LocalMicrophone.State) -> Status {
        Status(state: state.rawValue, symbol: state == .off ? "waveform.slash" : "waveform", isOn: state != .off)
    }
}

/// One line under the character name that says, in words with a symbol, whether the mascot window is open, the
/// microphone is listening and speech is on (design review round 2, C4). Each state's control sits on the same page,
/// Show or Hide mascot window beside the name and Mute speech and Start listening in the control row, so no control
/// appears twice. Listening still starts off at every launch.
struct SessionStateLine: View {
    let session: PreviewSession
    @Environment(LocalMicrophone.self) private var mic: LocalMicrophone?

    var body: some View {
        HStack(spacing: EP.space4) {
            ForEach(PreviewSession.SessionPart.allCases, id: \.self) { part in
                SessionStateLabel(part: part, status: part.status(session: session, mic: mic))
            }
        }
    }
}

/// A part's name and state with its symbol, read as one element.
struct SessionStateLabel: View {
    let part: PreviewSession.SessionPart
    let status: PreviewSession.SessionPart.Status
    /// Keeps identifiers unique when the state line and the still-off row show at once.
    var identifierPrefix = "session.state."
    /// Takes the width of the part's widest state, so what follows stays put when the state changes.
    var holdsWidestState = false

    var body: some View {
        ZStack(alignment: .leading) {
            if holdsWidestState {
                ForEach(part.statuses, id: \.state) { label(for: $0).hidden() }
            }
            label(for: status)
        }
        .font(.callout)
        .fixedSize()
        // One element, named for the part, with the state as its value. A SwiftUI element that ignores its children
        // needs the static text trait, or macOS drops the value, as measured on the Twitch code row (2026-12-16).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(part.name)
        .accessibilityValue(status.state)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier(identifierPrefix + part.identifier)
    }

    private func label(for status: PreviewSession.SessionPart.Status) -> some View {
        Label {
            HStack(spacing: EP.space1) {
                Text(part.name)
                    .foregroundStyle(.secondary)
                Text(status.state)
                    .fontWeight(.medium)
            }
        } icon: {
            Image(systemName: status.symbol)
                .foregroundStyle(.secondary)
        }
    }
}
