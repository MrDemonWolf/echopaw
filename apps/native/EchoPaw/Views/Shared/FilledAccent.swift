//
//  FilledAccent.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

extension View {
    /// Tints a filled accent control with the person's control accent. Use it on every prominent button and every
    /// default button, and on nothing else: bordered buttons, popups, switches and Emergency stop keep the system look.
    ///
    /// Experiment, design review round 2, B1. On the 2026-12-16 CI tour, switches and the sidebar selection drew Blue
    /// 600 but Play sample line, Apply images and Get started drew system blue (0,122,255) in light and dark. The
    /// control accent follows the person's own accent choice, so this never forces Blue 600 on anyone. Two offscreen
    /// probes on macOS 27.0.1 disagreed on what it returns under Multicolor, so the next CI tour samples Play sample
    /// line at (190, 584): near 17,120,184 means it works on the runner, and anything else means trying the fallback.
    ///
    /// The first try tinted the whole workspace. A headless render on macOS 27.0.1 (2026-12-16) then drew every
    /// bordered button and popup label in Blue 600 on a pale tinted fill, 4.46:1 in light and 3.37:1 in dark. With
    /// the tint on the filled controls alone, the same render (2026-12-16) drew bordered buttons as before the
    /// experiment, 13.02:1 and 9.90:1, and Play sample line and Get started at 17,120,184 with white text at 4.77:1.
    func filledAccent() -> some View {
        tint(Color(nsColor: .controlAccentColor))
    }
}
