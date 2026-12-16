//
//  Motion.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// The app's one motion rule (design review round 2, B9). A change that movement explains, such as a notice coming
/// or going, takes `EP.durationFast`, and with Reduce Motion on it is instant and ends in the same state. Until this
/// step the app had no animations (grep, 2026-12-16).
///
/// Motion only draws: every action runs at once, and only the views catch up. Emergency stop sits in the toolbar,
/// outside every animated container, so nothing here moves or delays it. Stop and mute updates stay instant, and the
/// character's poses swap at once (`PreviewSurface`).
///
/// A container that animates can slide a control under the pointer for up to 150 ms on its way to the place it
/// would have jumped to. Each control that turns something back on runs through `DoubleClickGuard`, which judges a
/// click by its count and timing, never by where the control was, so the slide changes nothing it decides. The
/// stopped banner and the still-off row that takes its place on Resume appear at once, so the double click test on
/// Resume still finds Show mascot window under the second click.
enum Motion {
    /// The animation for a change, or nil with Reduce Motion on, so the change is instant.
    static func fast(reducesMotion: Bool) -> Animation? {
        reducesMotion ? nil : .easeInOut(duration: EP.durationFast)
    }
}

extension View {
    /// Animates this view and everything in it when `value` changes. Put it on the container that holds a notice and
    /// what moves when the notice comes or goes, so the views around it slide instead of jump.
    func motion(value: some Equatable) -> some View {
        modifier(MotionModifier(value: value))
    }

    /// Keeps an update instant when `value` changes, even inside a container that animates. Put it before (inside)
    /// `motion`, because the modifier closest to the views decides. A symbol that plays the Replace effect still does.
    func withoutMotion(when value: some Equatable) -> some View {
        transaction(value: value) { $0.animation = nil }
    }
}

private struct MotionModifier<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let value: Value

    func body(content: Content) -> some View {
        content.animation(Motion.fast(reducesMotion: reducesMotion), value: value)
    }
}

/// A symbol that plays the Replace effect when it changes, such as play to stop or speaker to muted speaker. Only the
/// symbol animates: the title beside it and what the press did change at once. With Reduce Motion on it swaps at once.
struct ReplacingSymbol: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .contentTransition(.symbolEffect(.replace))
            .motion(value: systemName)
    }
}
