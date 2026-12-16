//
//  PreviewSurface.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import CoreText
import SwiftUI

/// Montserrat sets display headings only. Body text, controls and menus use the system font.
enum BrandType {
    static func registerFonts() {
        if let url = Bundle.main.url(forResource: "montserrat", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static let heading = Font.custom(EP.headingFamily, size: EP.headingSize, relativeTo: .title2).weight(.semibold)
}

/// An approved pose the streamer holds on the Character stage by pressing its inspector thumbnail.
struct HeldPose {
    let image: NSImage
    /// The pose's inspector label, such as Idle blink.
    let name: String
}

struct PreviewSurface: View {
    let session: PreviewSession
    /// Shown in place of the live pose while set. Only this preview changes, never the OBS mascot window.
    var heldPose: HeldPose? = nil
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    /// Counts this stage among the previews on screen, which blinking and Preview blink follow.
    @State private var surface = UUID()

    var body: some View {
        Group {
            if let image = heldPose?.image ?? session.image {
                Image(nsImage: image)
                    .resizable().scaledToFit()
                    .padding(EP.space3)
                    .accessibilityLabel(heldPose.map { "\($0.name) pose" }
                        ?? (session.isTalking ? "Talking character" : "Idle character"))
            } else {
                ContentUnavailableView("Choose a character", systemImage: "pawprint")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // 2026-12-16: at 0.07 the CI tour shots measured tiles at about 1.15:1 on white and 1.18:1 in dark.
            // With the label color's own alpha, 0.04 works out to about 1.08:1 on paper and 1.10:1 in dark.
            Rectangle()
                .fill(.primary.opacity(0.04))
                .mask {
                    Rectangle().fill(ImagePaint(image: Image("TransparencyTile"), scale: EP.space4 / 16))
                }
                .background(colorScheme == .dark ? Color(nsColor: .windowBackgroundColor) : EP.paper)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .clipShape(.rect(cornerRadius: EP.radiusPanel))
        .overlay {
            RoundedRectangle(cornerRadius: EP.radiusPanel)
                .strokeBorder(.primary.opacity(contrast == .increased ? 0.45 : 0.13))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .onAppear { session.setPreviewSurface(surface, visible: true) }
        .onDisappear { session.setPreviewSurface(surface, visible: false) }
    }
}

extension View {
    /// Wraps a notice at the width it gets and never truncates it. The workspace split view takes each column's
    /// minimum height from a zero size proposal, where this text would wrap one character per line, so the minimum
    /// width bounds that measurement. CI run 49719650693 (2026-12-15) laid out the dashboard 1801 pt tall without it.
    /// Stay under 383 pt, the narrowest a notice gets at the minimum window size, so real layouts do not change.
    func wrapsInFull() -> some View {
        fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 240, alignment: .leading)
    }
}

struct StatusRow: View {
    let title: String
    let symbol: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: EP.space2) {
            Image(systemName: symbol)
                .frame(width: 18).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title)
            Spacer(minLength: EP.space2)
            Text(value).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct TalkingButton: View {
    let session: PreviewSession

    var body: some View {
        Button(session.testOutputActionTitle,
               systemImage: session.audio.isPlaying ? "stop.fill" : "play.fill",
               // Stop sample line turns back into Play sample line in place, so a double click plays it once.
               action: DoubleClickGuard.guarded(turnsOff: session.audio.isPlaying, session.toggleTestOutput))
            .buttonStyle(.borderedProminent)
            .disabled(!session.canControlTestOutput)
            .help(session.testOutputUnavailableReason ?? "Play the sample line on the selected output (⇧⌘T)")
    }
}

extension PreviewSession {
    /// Why Play sample line is disabled, or nil while it works. It follows the conditions in `canTestOutput` in the
    /// order of the Playback status and `PlaybackReason`, so the help names the same blocker as the text beside the
    /// button. The last one left is Talk holding the microphone.
    var testOutputUnavailableReason: String? {
        guard !canControlTestOutput else { return nil }
        if isStopped { return "Stopped. Resume to play the sample line." }
        if character == nil { return "Choose a character to play the sample line." }
        if !audio.isSelectedOutputAvailable {
            return PreviewAudio.notConnectedStatus + ". Choose an output on the Output page."
        }
        if isMuted { return "Speech is muted. Unmute speech to play the sample line." }
        return "Talk is using the microphone. End Talk to play the sample line."
    }
}
