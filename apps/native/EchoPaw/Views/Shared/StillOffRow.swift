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
/// the streamer found out from chat. Nothing here turns anything on by itself. A part that comes back on keeps its
/// place with a short note, so a button never slides under the pointer. The row appears where the stopped banner was,
/// under its Resume, so every button here ignores the second click of a double click (see `DoubleClickGuard`). The
/// row goes away once every part is back on or the streamer dismisses it.
struct StillOffRow: View {
    typealias Part = PreviewSession.SessionPart

    let session: PreviewSession
    /// Shows each part's state beside its button. The Dashboard turns it off, because its state line sits just above,
    /// so the row stays one line of buttons there and leaves the stage its height.
    var showsStates = true
    @Environment(LocalMicrophone.self) private var mic: LocalMicrophone?
    @AppStorage(LocalMicrophone.Keys.followsVoice) private var followsVoice = true

    /// The places to lay out: every part Resume listed, in order, until Dismiss or until all are back on. Listening
    /// needs the microphone and the mouth switch on Microphone, because Start listening cannot run without them.
    @MainActor static func slots(session: PreviewSession, mic: LocalMicrophone?, followsVoice: Bool) -> [Part] {
        session.stillOffSlots.filter { part in
            part != .listening || (mic != nil && followsVoice)
        }
    }

    /// The parts still off now, each offered with its button. The row shows while there is one.
    @MainActor static func parts(session: PreviewSession, mic: LocalMicrophone?, followsVoice: Bool) -> [Part] {
        slots(session: session, mic: mic, followsVoice: followsVoice).filter(session.stillOffAfterResume.contains)
    }

    /// What a place shows once its part is back on. The Dashboard row has no state labels, so there it names the part.
    static func backOnTitle(for part: Part, namesPart: Bool) -> String {
        namesPart ? part.name + " back on" : "Back on"
    }

    /// The one VoiceOver announcement after Resume.
    static func announcement(for parts: [Part]) -> String {
        parts.isEmpty ? "Resumed." : "Resumed. Still off: " + parts.map(\.name).formatted(.list(type: .and)) + "."
    }

    var body: some View {
        let slots = Self.slots(session: session, mic: mic, followsVoice: followsVoice)
        if slots.contains(where: session.stillOffAfterResume.contains) {
            VStack(alignment: .leading, spacing: EP.space2) {
                HStack(alignment: .firstTextBaseline, spacing: EP.space2) {
                    Text("Still off after the stop")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Button("Dismiss", systemImage: "xmark", action: DoubleClickGuard.guarded(session.dismissStillOff))
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Hide this list. Nothing turns back on.")
                        .accessibilityIdentifier("stillOff.dismiss")
                }
                ViewThatFits(in: .horizontal) {
                    // On one line, each state label holds its widest state, so a change from Off to Listening
                    // locally moves nothing after it and never tips the row onto three lines.
                    HStack(spacing: showsStates ? EP.space4 : EP.space2) { items(slots, holdsWidestState: true) }
                    // On three lines, a label only moves its own place.
                    VStack(alignment: .leading, spacing: EP.space2) { items(slots, holdsWidestState: false) }
                }
                // Stays after the window is shown, when an empty OBS source is most likely, and keeps the row's height.
                if slots.contains(.mascotWindow) {
                    // No vertical fixedSize beyond wrapsInFull, for the zero size proposal the split view measures.
                    Text("If OBS stays empty after you show the mascot window, choose EchoPaw Mascot again in Window Capture.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .wrapsInFull()
                }
            }
            // The same fill and Increase Contrast border as the stopped banner, whose place it takes.
            .sessionNoticePanel()
            // One container with the heading, each part and its button inside, like the stopped banner.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("session.stillOff")
        }
    }

    private func items(_ slots: [Part], holdsWidestState: Bool) -> some View {
        ForEach(slots, id: \.self) { part in
            HStack(spacing: EP.space2) {
                if showsStates {
                    SessionStateLabel(part: part, status: part.status(session: session, mic: mic),
                                      identifierPrefix: "stillOff.state.", holdsWidestState: holdsWidestState)
                }
                place(for: part, isBackOn: !session.stillOffAfterResume.contains(part))
            }
        }
    }

    /// The part's button, or once the part is back on, a note in the same place. Both are always laid out, one of them
    /// hidden, so the place keeps one width and the button after it never slides under the pointer.
    private func place(for part: Part, isBackOn: Bool) -> some View {
        ZStack {
            if isBackOn {
                button(for: part)
                    .hidden()
                    .disabled(true)
                    .accessibilityHidden(true)
                backOnNote(for: part)
            } else {
                backOnNote(for: part)
                    .hidden()
                    .accessibilityHidden(true)
                button(for: part)
                    .accessibilityIdentifier("stillOff." + part.identifier)
            }
        }
        .fixedSize()
    }

    private func backOnNote(for part: Part) -> some View {
        Label(Self.backOnTitle(for: part, namesPart: !showsStates), systemImage: "checkmark")
            .foregroundStyle(.secondary)
            // One static text named for the part, also on Character, where the state label beside it names the part.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.backOnTitle(for: part, namesPart: true))
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("stillOff.backOn." + part.identifier)
    }

    @ViewBuilder private func button(for part: Part) -> some View {
        switch part {
        case .mascotWindow:
            Button(action: DoubleClickGuard.guarded(turnsOff: session.isCaptureVisible, session.toggleCapture)) {
                SteadyLabel(current: session.isCaptureVisible ? Self.hideWindow : Self.showWindow,
                            variants: [Self.showWindow, Self.hideWindow])
            }
            .accessibilityLabel(session.captureActionTitle)
            .help("Show the separate mascot window for OBS (⇧⌘O)")
            .disabled(session.character == nil || session.isStopped)
        case .listening:
            if let mic {
                // The part leaves the list once mouth movement is listening.
                ListeningButton(mic: mic, session: session)
            }
        case .speech:
            MuteSpeechButton(session: session)
        }
    }

    private static let showWindow = SteadyLabel.Variant(title: PreviewSession.showWindowTitle,
                                                        systemImage: "macwindow.on.rectangle")
    private static let hideWindow = SteadyLabel.Variant(title: PreviewSession.hideWindowTitle,
                                                        systemImage: "macwindow.on.rectangle")
}
