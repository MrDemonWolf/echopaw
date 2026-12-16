//
//  StoppedBanner.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// Shows on Dashboard and Character, and in the Quick Start practice, while Emergency stop is latched. It carries the
/// only in-window Resume, away from the toolbar Emergency stop, so stopping and resuming are separate actions in
/// separate places.
///
/// Stopped is a safe state the streamer chose, so the banner stays neutral rather than an error color. On
/// 2026-12-16 its quaternary fill measured about 1.06:1 against the window in light and 1.07:1 in dark on the CI tour,
/// which read as a plain note, so it uses a stronger neutral fill, a filled stop symbol and, under Increase Contrast,
/// a visible border (design review round 2, C5).
struct StoppedBanner: View {
    let session: PreviewSession
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: EP.space3) {
            HStack(spacing: EP.space2) {
                Image(systemName: "stop.circle.fill")
                    .font(.title2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: EP.space1) {
                    // A heading, so the VoiceOver Headings rotor lands on the stop.
                    Text(PreviewSession.stoppedTitle)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    // No vertical fixedSize here: the split view measures a zero size proposal, and a fixed height
                    // would wrap this line one character at a time (see wrapsInFull). The body uses the primary
                    // label color, because it is the reason the controls below are dimmed.
                    Text("Sound, listening and the mascot window are off. They stay off until you turn each one back on.")
                        .font(.callout)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(PreviewSession.resumeTitle, systemImage: "play.circle", action: DoubleClickGuard.guarded(session.resume))
                .fixedSize()
                .help("Bring the controls back. Nothing turns back on by itself.")
        }
        .padding(EP.space3)
        .background(.fill.secondary, in: .rect(cornerRadius: EP.radiusControl))
        .overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: EP.radiusControl)
                    .strokeBorder(.primary.opacity(0.45))
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        // One container that holds the heading, the message and Resume, so UI tests and VoiceOver find a
        // single banner element with its parts inside.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.stoppedBanner")
    }
}
