//
//  OnboardingView.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-01.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI

struct OnboardingView: View {
    static let windowID = "onboarding"

    private static let welcomeFlow = [
        (title: "You talk", symbol: "mic", status: "Ready now"),
        (title: "Your character replies", symbol: "bubble.left", status: "Coming soon"),
        (title: "Picture and sound", symbol: "macwindow.on.rectangle", status: "You check it in OBS")
    ]

    private enum Step: Int, CaseIterable {
        case welcome, rehearsal, obs

        /// The heading, and the step name in the progress line, so both always read the same.
        var title: String {
            switch self {
            case .welcome: "Welcome to EchoPaw"
            case .rehearsal: "Hear your character"
            case .obs: "Check OBS"
            }
        }
    }

    struct Completion {
        let wolfPlayed: Bool
        let obsChecked: Bool
        let skippedSetup: Bool

        var title: String { skippedSetup ? "Setup skipped" : "Your character is ready" }
    }

    let session: PreviewSession
    @Binding var destination: WorkspacePage
    @AppStorage("onboardingStep") private var step = Step.welcome
    @AppStorage("onboardingCompleted") private var completed = false
    @AppStorage("onboardingWolfPlayed") private var wolfPlayed = false
    @State private var completion: Completion?
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow

    init(session: PreviewSession, destination: Binding<WorkspacePage>) {
        self.session = session
        _destination = destination
    }

    #if DEBUG
    /// Opens on the finish screen, so the headless snapshots can draw it without clicking through the steps.
    init(session: PreviewSession, destination: Binding<WorkspacePage>, finished: Completion) {
        self.init(session: session, destination: destination)
        _completion = State(initialValue: finished)
    }
    #endif

    private static let progressName = "Setup progress"
    private var progressText: String { "Step \(step.rawValue + 1) of \(Step.allCases.count)" }
    private var progressValue: String { "\(progressText): \(step.title)" }

    var body: some View {
        VStack(spacing: 0) {
            if completion == nil {
                progressHeader
                    .padding([.top, .horizontal], EP.space6)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: EP.space4) {
                    if step == .welcome && completion == nil {
                        // The icon art sits inside a transparent margin, so pull it left to line the art up with the
                        // title. The 2026-12-16 tour measured the art at x 31 and the title at x 24. Shifted, both
                        // start at 24.5 points in the 2026-12-16 headless snapshots, light and dark.
                        Image(nsImage: NSApplication.shared.applicationIconImage)
                            .resizable()
                            .frame(width: 72, height: 72)
                            .offset(x: -6)
                            .accessibilityHidden(true)
                    }
                    Text(completion?.title ?? step.title)
                        .font(BrandType.heading)
                        .accessibilityAddTraits(.isHeader)
                    if let completion {
                        finish(completion)
                    } else {
                        switch step {
                        case .welcome: welcome
                        case .rehearsal: rehearsal
                        case .obs: obs
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EP.space6)
                // A sample line notice fades and the steps below it slide, as on the Dashboard (design review round 2,
                // B9). Stop and mute stay instant, so the practice stop's banner appears at once.
                .withoutMotion(when: session.isStopped)
                .withoutMotion(when: session.isMuted)
                .motion(value: PlaybackReason.Reason(session))
            }
            .scrollBounceBehavior(.basedOnSize)

            Divider()
            navigationBar
                .padding(EP.space4)
        }
        .frame(minWidth: 500, minHeight: 370)
        .onChange(of: step) { _, _ in
            guard completion == nil else { return }
            VoiceOverAnnouncer.shared.announce("\(Self.progressName). \(progressValue)")
        }
    }

    private var progressHeader: some View {
        VStack(spacing: EP.space2) {
            HStack(spacing: EP.space1) {
                ForEach(Step.allCases, id: \.rawValue) { marker in
                    Capsule()
                        .fill(marker.rawValue <= step.rawValue ? Color.controlAccent : Color.secondary.opacity(0.3))
                        .frame(width: marker == step ? EP.space6 : EP.space2, height: EP.space2)
                }
            }
            // The current step's capsule grows and the fills follow it (design review round 2, B9).
            .motion(value: step)
            Text("\(progressText) · \(step.title)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        // A group with its children ignored reaches macOS as AXUnknown and loses its value unless it is static
        // text. This is the shape the Twitch sign-in code row was measured with: a name, then the value.
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Self.progressName)
        .accessibilityValue(progressValue)
        .accessibilityIdentifier("onboarding.progress")
    }

    private var navigationBar: some View {
        HStack(spacing: EP.space3) {
            if completion != nil {
                Spacer()
                Button("Open Dashboard") {
                    dismissWindow(id: Self.windowID)
                    showPage(.dashboard)
                }
                    .keyboardShortcut(.defaultAction)
                    .filledAccent()
            } else {
                if let previous = Step(rawValue: step.rawValue - 1) {
                    Button("Back") { step = previous }
                        .keyboardShortcut(.cancelAction)
                }
                Spacer()
                if let next = Step(rawValue: step.rawValue + 1) {
                    Button("Skip setup") { finishSetup(skippedSetup: true) }
                    Button(step == .welcome ? "Get started" : "Continue") { step = next }
                        .keyboardShortcut(.defaultAction)
                        .filledAccent()
                } else {
                    Button("Skip OBS") { finishSetup() }
                    Button("I saw and heard my character") { finishSetup(obsChecked: true) }
                        .keyboardShortcut(.defaultAction)
                        .filledAccent()
                }
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: EP.space3) {
            Text("EchoPaw puts your character on your stream.")
            Text("About 2 minutes. Skip any step.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: EP.space2) {
                ForEach(Self.welcomeFlow, id: \.title) { feature in
                    if feature.title != Self.welcomeFlow.first?.title {
                        Image(systemName: "arrow.right")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    VStack(spacing: EP.space1) {
                        Image(systemName: feature.symbol)
                            .font(.title3)
                            .foregroundStyle(Color.controlAccent)
                            .accessibilityHidden(true)
                        Text(feature.title)
                            .font(.callout.weight(.semibold))
                        Text(feature.status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            Text("The sample line plays offline and needs no microphone access.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var rehearsal: some View {
        VStack(alignment: .leading, spacing: EP.space4) {
            Text("Choose your audio output, then play the short sample line. Your character moves as it speaks. This step works offline.")
            HStack(spacing: EP.space6) {
                PreviewSurface(session: session)
                    .frame(width: 132, height: 152)
                VStack(alignment: .leading, spacing: EP.space3) {
                    DevicePicker(audio: session.audio)
                    testSoundButton
                    // The output picker is right above, so a missing output needs no Choose audio output here.
                    PlaybackReason(session: session, offersResume: true)
                    if session.character == nil {
                        Button("Use starter wolf", action: session.useSample)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Use a local OBS test scene if EchoPaw is already being captured.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    /// Numbered, so the streamer can follow along with OBS in front.
    private var obs: some View {
        VStack(alignment: .leading, spacing: EP.space3) {
            Text("Record, play and play back: make a short test recording in a local OBS scene.")
            obsStep(1) {
                Text("Show the mascot window that OBS captures.")
                Button(session.captureActionTitle, systemImage: "macwindow.on.rectangle",
                       action: DoubleClickGuard.guarded(turnsOff: session.isCaptureVisible, session.toggleCapture))
                    .disabled(session.character == nil || session.isStopped)
            }
            obsStep(2) {
                // OBS turns Show cursor on by default: OBS knowledge base, macOS Screen Capture Source, fetched
                // 2026-12-16 (https://obsproject.com/kb/macos-screen-capture-source).
                Text("In OBS, add macOS Screen Capture, choose Window Capture and select EchoPaw Mascot. Turn off Show cursor.")
            }
            obsStep(3) {
                Text("Add a macOS Audio Capture source for EchoPaw. Use a single source for your character’s audio to avoid doubling it.")
            }
            obsStep(4) {
                Text("Start recording, then play the sample line and watch the EchoPaw meter in the OBS mixer.")
                testSoundButton
                PlaybackReason(session: session, offersResume: true, chooseOutput: { showPage(.audio) })
            }
            obsStep(5) {
                Text("Stop recording and play it back. Check that you see your character and hear the line once.")
            }
            Link("OBS audio capture guide", destination: URL(string: "https://obsproject.com/kb/macos-desktop-audio-capture-guide")!)
        }
    }

    private func obsStep(_ number: Int, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: EP.space2) {
            Text("\(number).")
                .monospacedDigit()
                .frame(minWidth: EP.space4, alignment: .trailing)
            VStack(alignment: .leading, spacing: EP.space2) {
                content()
            }
        }
    }

    private func finish(_ completion: Completion) -> some View {
        VStack(alignment: .leading, spacing: EP.space4) {
            VStack(alignment: .leading, spacing: EP.space2) {
                outcome(completion.wolfPlayed, done: "Sample line played", skipped: "Sample line skipped")
                outcome(completion.obsChecked, done: "Picture and sound confirmed in OBS", skipped: "OBS check skipped")
            }
            Text("Play the sample line from Dashboard anytime. To run these steps again, choose Quick Start from Help or the EchoPaw menu bar item.")
            Button("Use your own art") {
                dismissWindow(id: Self.windowID)
                showPage(.character)
            }
            .buttonStyle(.link)
            practiceStop
        }
    }

    private func outcome(_ isDone: Bool, done: String, skipped: String) -> some View {
        HStack {
            Image(systemName: isDone ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(isDone ? Color.controlAccent : Color.secondary)
                .accessibilityHidden(true)
            Text(isDone ? done : skipped)
        }
    }

    /// An optional first stop, so the streamer's first Emergency stop does not happen live. It is the real stop with
    /// the real banner, and only Resume in that banner brings the controls back.
    private var practiceStop: some View {
        VStack(alignment: .leading, spacing: EP.space2) {
            Text("Practice the stop (optional)")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("This really stops sound, listening and the mascot window.")
            HStack(spacing: EP.space3) {
                Button("Try Emergency stop", systemImage: "stop.circle", action: session.emergencyStop)
                    .disabled(session.isStopped)
                Text("Shortcut: Shift-Command-K")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if session.isStopped {
                StoppedBanner(session: session)
            } else {
                // Resume keeps speech muted, so say so here and offer the fix.
                PlaybackReason(session: session, chooseOutput: { showPage(.audio) })
            }
            Text("You can also stop from the EchoPaw menu bar item while another app is in front.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var testSoundButton: some View {
        Button(action: DoubleClickGuard.guarded(turnsOff: session.audio.isPlaying) {
            session.toggleTestOutput()
            if session.audio.isPlaying { wolfPlayed = true }
        }) {
            // Only the symbol plays the Replace effect, as on Play sample line in the workspace (B9).
            Label {
                Text(session.testOutputActionTitle)
            } icon: {
                ReplacingSymbol(systemName: session.audio.isPlaying ? "stop.fill" : "play.fill")
            }
        }
        .accessibilityLabel(session.testOutputActionTitle)
        .disabled(!session.canControlTestOutput)
    }

    private func showPage(_ page: WorkspacePage) {
        destination = page
        openWindow(id: DashboardView.windowID)
    }

    private func finishSetup(obsChecked: Bool = false, skippedSetup: Bool = false) {
        let result = Completion(wolfPlayed: wolfPlayed, obsChecked: obsChecked, skippedSetup: skippedSetup)
        completion = result
        completed = true
        step = .welcome
        wolfPlayed = false
        VoiceOverAnnouncer.shared.announce(result.title)
    }
}

struct OfferOnboarding: ViewModifier {
    let preferences: UserDefaults
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.task {
            guard !preferences.bool(forKey: "onboardingCompleted") else { return }
            openWindow(id: OnboardingView.windowID)
        }
    }
}

struct OpenOnboardingButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Quick Start") {
            openWindow(id: OnboardingView.windowID)
            NSApp.activate()
        }
    }
}
