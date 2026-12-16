//
//  PlaybackReason.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// Says why Play sample line is dimmed and offers the one button that fixes it, so Quick Start, Character and the
/// Microphone Sample line row give the same reason and the same fix. Each fix is a button the streamer presses.
/// Nothing here resumes or unmutes by itself. The fix changes in place, Resume to Unmute speech after a stop, so every
/// fix ignores the second click of a double click (see `DoubleClickGuard`).
struct PlaybackReason: View {
    /// What blocks the sample line, in the order of the Playback status, so the fix always matches the status text.
    enum Reason: Equatable {
        case stopped, outputMissing, muted
        case failed(String)

        @MainActor
        init?(_ session: PreviewSession) {
            if session.isStopped {
                self = .stopped
            } else if !session.audio.isSelectedOutputAvailable {
                self = .outputMissing
            } else if session.isMuted {
                self = .muted
            } else if let error = session.audio.lastError {
                self = .failed(error)
            } else {
                return nil
            }
        }
    }

    let session: PreviewSession
    /// Only Quick Start offers Resume. Dashboard and Character keep it in the stopped banner, so a
    /// page never shows a second Resume.
    var offersResume = false
    /// Character turns this off, because its Playback line already names the state. An error still shows.
    var namesState = true
    /// Opens the Output page. Nil where the output picker sits beside Play sample line.
    var chooseOutput: (() -> Void)? = nil

    var body: some View {
        switch Reason(session) {
        case .stopped:
            row(session.playbackLabel, systemImage: "stop.circle") {
                if offersResume { Button(PreviewSession.resumeTitle, action: DoubleClickGuard.guarded(session.resume)) }
            }
        case .outputMissing:
            row(session.audio.lastError ?? session.playbackLabel, systemImage: "exclamationmark.triangle") {
                if let chooseOutput { Button("Choose audio output", action: DoubleClickGuard.guarded(chooseOutput)) }
            }
        case .muted:
            row(session.playbackLabel, systemImage: "speaker.slash") {
                Button("Unmute speech", action: DoubleClickGuard.guarded(turnsOff: !session.isMuted, session.toggleMute))
            }
        case .failed(let error):
            // The Playback line does not show errors, so an error always names itself.
            reasonLabel(error, systemImage: "exclamationmark.triangle")
                .wrapsInFull()
        case nil:
            EmptyView()
        }
    }

    /// The reason on the leading side and its fix on the trailing side, the settings row shape. Where the state is
    /// already named nearby, only the fix shows.
    @ViewBuilder
    private func row(_ text: String, systemImage: String, @ViewBuilder fix: () -> some View) -> some View {
        // The fix keeps its full title and the reason wraps. In Quick Start's narrow column the button truncated.
        if namesState {
            LabeledContent {
                fix().fixedSize()
            } label: {
                reasonLabel(text, systemImage: systemImage)
            }
        } else {
            fix().fixedSize()
        }
    }

    private func reasonLabel(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage).font(.callout)
    }
}
