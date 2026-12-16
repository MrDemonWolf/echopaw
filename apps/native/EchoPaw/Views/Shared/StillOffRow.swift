//
//  StillOffRow.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// What Dashboard and Character show between the header and the stage after Emergency stop: the stopped banner while
/// stopped, then the still-off row after Resume. Both pages place it with the same spacing.
struct StopNotices: View {
    let session: PreviewSession
    /// False on the Dashboard, where the state line above already says each state in words with a symbol.
    var showsStates = true

    var body: some View {
        if session.isStopped {
            StoppedBanner(session: session)
        } else {
            StillOffRow(session: session, showsStates: showsStates)
        }
    }
}

/// After Resume, lists what is still off, each with its own button, so the streamer turns each part back on by choice
/// (design review round 2, B2). Before this, the preview looked the same whether or not the OBS window was open, and
/// the streamer found out from chat. Nothing here turns anything on by itself. The row goes away once every part is
/// back on or the streamer dismisses it.
struct StillOffRow: View {
    typealias Part = PreviewSession.SessionPart

    let session: PreviewSession
    /// Shows each part's state beside its button. The Dashboard turns it off, because its state line sits just above,
    /// so the row stays one line of buttons there and leaves the stage its height.
    var showsStates = true
    @Environment(LocalMicrophone.self) private var mic: LocalMicrophone?
    @AppStorage(LocalMicrophone.Keys.followsVoice) private var followsVoice = true

    /// The parts to list now: what Resume left off that is still off. Listening needs the microphone and the mouth
    /// switch on Microphone, because Start listening cannot run without them.
    @MainActor static func parts(session: PreviewSession, mic: LocalMicrophone?, followsVoice: Bool) -> [Part] {
        session.stillOffAfterResume.filter { part in
            if part == .listening, mic == nil || !followsVoice { return false }
            return !part.status(session: session, mic: mic).isOn
        }
    }

    /// The one VoiceOver announcement after Resume.
    static func announcement(for parts: [Part]) -> String {
        parts.isEmpty ? "Resumed." : "Resumed. Still off: " + parts.map(\.name).formatted(.list(type: .and)) + "."
    }

    var body: some View {
        let parts = Self.parts(session: session, mic: mic, followsVoice: followsVoice)
        if !parts.isEmpty {
            VStack(alignment: .leading, spacing: EP.space2) {
                HStack(alignment: .firstTextBaseline, spacing: EP.space2) {
                    Text("Still off after the stop")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Button("Dismiss", systemImage: "xmark", action: session.dismissStillOff)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Hide this list. Nothing turns back on.")
                        .accessibilityIdentifier("stillOff.dismiss")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: showsStates ? EP.space4 : EP.space2) { items(parts) }
                    VStack(alignment: .leading, spacing: EP.space2) { items(parts) }
                }
                if parts.contains(.mascotWindow) {
                    // No vertical fixedSize beyond wrapsInFull, for the zero size proposal the split view measures.
                    Text("If OBS stays empty after you show the mascot window, choose EchoPaw Mascot again in Window Capture.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .wrapsInFull()
                }
            }
            .padding(EP.space3)
            .background(.fill.quaternary, in: .rect(cornerRadius: EP.radiusControl))
            // One container with the heading, each part and its button inside, like the stopped banner.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("session.stillOff")
        }
    }

    private func items(_ parts: [Part]) -> some View {
        ForEach(parts, id: \.self) { part in
            HStack(spacing: EP.space2) {
                if showsStates {
                    SessionStateLabel(part: part, status: part.status(session: session, mic: mic),
                                      identifierPrefix: "stillOff.state.")
                }
                button(for: part)
                    .fixedSize()
                    .accessibilityIdentifier("stillOff." + part.identifier)
            }
        }
    }

    @ViewBuilder private func button(for part: Part) -> some View {
        switch part {
        case .mascotWindow:
            Button(session.captureActionTitle, systemImage: "macwindow.on.rectangle", action: session.toggleCapture)
                .help("Show the separate mascot window for OBS (⇧⌘O)")
                .disabled(session.character == nil || session.isStopped)
        case .listening:
            if let mic {
                ListeningButton(mic: mic, session: session)
            }
        case .speech:
            MuteSpeechButton(session: session)
        }
    }
}
