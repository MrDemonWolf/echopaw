//
//  FilledAccent.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI

extension Color {
    /// The person's control accent. While their accent setting is Multicolor, macOS gives the app's own accent, Blue
    /// 600. Use it where a tint does not reach: Quick Start's step capsules, welcome symbols and finish check marks.
    ///
    /// Design review round 2, B1 step 2. `Color.accentColor` drew the capsules and the welcome symbols in system blue
    /// (0,122,255) on the CI tour, light and dark (run 49902097891, 2026-12-16), and a tint does not change what it
    /// resolves to. With this color, run 49925681806 (2026-12-16) drew the capsules at 17,120,184 and the welcome
    /// symbols in Blue 600 on macOS 26 and 15. The tour skips setup, so it never draws a finish check mark: that one
    /// is reasoned, not measured.
    static var controlAccent: Color { Color(nsColor: .controlAccentColor) }
}

extension View {
    /// Draws a button as a filled accent control, tinted with the person's control accent. Use it on every prominent
    /// button and every default button, and on nothing else: bordered buttons, popups, switches and Emergency stop
    /// keep the system look.
    ///
    /// Design review round 2, B1. On the 2026-12-16 CI tour, switches and the sidebar selection drew Blue 600 but Play
    /// sample line, Apply images and Get started drew system blue (0,122,255) in light and dark. The control accent
    /// follows the person's own accent choice, so this never forces Blue 600 on anyone. With this tint, CI run
    /// 49902097891 (macOS 26, 2026-12-16) drew all three at 17,120,184, Blue 600, in light and dark.
    ///
    /// It sets the bordered prominent style too, because macOS 15 ignored the tint on a default button in the
    /// automatic style. The macOS 15 job in run 49915356605 (2026-12-16) drew Get started as a top-to-bottom gradient
    /// from 41,145,255 to 2,123,255, system blue, while Play sample line, already bordered prominent, ran from about
    /// 40,117,186 to 20,104,178 near Blue 600. With the style set here, run 49925681806 (2026-12-16) drew Get started
    /// on macOS 15 from 48,122,188 to 10,98,176, near Blue 600. The tour checks Play sample line, Get started and the
    /// step capsules on both jobs.
    ///
    /// The first try tinted the whole workspace. A headless render on macOS 27.0.1 (2026-12-16) then drew every
    /// bordered button and popup label in Blue 600 on a pale tinted fill, 4.46:1 in light and 3.37:1 in dark. With
    /// the tint on the filled controls alone, the same render (2026-12-16) drew bordered buttons as before the
    /// experiment, 13.02:1 and 9.90:1, and Play sample line and Get started at 17,120,184 with white text at 4.77:1.
    func filledAccent() -> some View {
        buttonStyle(.borderedProminent).tint(.controlAccent)
    }
}
