//
//  StageHeader.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// Spacing that Dashboard and Character share, so the heading and the stage top stay put when the streamer switches
/// between the two pages most used. On the 2026-12-16 tour the stage top sat at y 126 on Dashboard and y 104 on
/// Character (design review round 2, B10).
enum StageLayout {
    /// Space between the toolbar and the header, and around the page content.
    static let margin = EP.space4
    /// Space between the header, any notice and the stage.
    static let spacing = EP.space3
}

/// The block above the stage on Dashboard and Character: an eyebrow line, the character name with a trailing control,
/// and a detail line. An empty eyebrow or detail line keeps its height, so both pages put the name and the stage at the
/// same height. A detail longer than one line, such as an import error, grows the block on purpose.
struct StageHeader<Eyebrow: View, Trailing: View, Detail: View>: View {
    let title: String
    @ViewBuilder var eyebrow: Eyebrow
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var detail: Detail
    // Each line is at least as tall as any one-line label with a symbol at its text size, so its height does not
    // depend on the symbol. Measured offscreen on macOS 27.0.1 on 2026-12-16: subheadline labels drew 14.0 to 14.9
    // points tall and callout labels 15.0 to 16.2, with waveform.slash the tallest.
    @ScaledMetric(relativeTo: .subheadline) private var eyebrowHeight: CGFloat = 16
    @ScaledMetric(relativeTo: .callout) private var detailHeight: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: EP.space1) {
            ZStack(alignment: .leading) {
                Color.clear.frame(width: 0, height: eyebrowHeight)
                eyebrow
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            HStack(spacing: EP.space3) {
                Text(title)
                    .font(BrandType.heading)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                trailing
            }
            ZStack(alignment: .leading) {
                Color.clear.frame(width: 0, height: detailHeight)
                detail
            }
            .font(.callout)
        }
    }
}
