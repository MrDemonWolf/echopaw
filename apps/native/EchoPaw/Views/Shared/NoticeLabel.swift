//
//  NoticeLabel.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// A short message beside or under what it is about: a warning the streamer has to act on, or a note that asks for
/// nothing. Every notice in the app draws through here, so they share one text style (design review round 2, B18).
/// Before, five warnings used the callout style and seven the default size, mixed even on the Twitch page.
///
/// The rule, recorded in the design system: a notice uses the callout text style, one step under the body text of
/// the controls it explains, on Dashboard and Character and in the settings forms alike. A warning keeps the primary
/// label color and a symbol, so its meaning never rests on color. A note is dimmed and shows no symbol unless one
/// names what it is about. Layout stays with the caller, such as `wrapsInFull()` where a notice must never truncate,
/// and so do accessibility identifiers.
struct NoticeLabel: View {
    enum Severity: Sendable {
        /// Asks for nothing, such as a Talk turn that heard no words.
        case note
        /// Something the streamer must act on, such as a lost output or a stop.
        case warning
    }

    /// The one text style every notice uses.
    static let font = Font.callout
    static let warningSymbol = "exclamationmark.triangle"

    let text: String
    let severity: Severity
    let systemImage: String?

    /// A warning shows `systemImage`, or the warning triangle when that is nil. A note shows its text alone unless it
    /// names a symbol.
    init(_ text: String, severity: Severity = .warning, systemImage: String? = nil) {
        self.text = text
        self.severity = severity
        self.systemImage = systemImage ?? (severity == .warning ? Self.warningSymbol : nil)
    }

    /// A microphone message, dimmed only when it is a note.
    init(_ message: MicrophoneMessage) {
        self.init(message.text, severity: message.isNote ? .note : .warning)
    }

    var body: some View {
        switch severity {
        case .warning:
            content.font(Self.font)
        case .note:
            content.font(Self.font).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var content: some View {
        if let systemImage {
            Label(text, systemImage: systemImage)
        } else {
            Text(text)
        }
    }
}
