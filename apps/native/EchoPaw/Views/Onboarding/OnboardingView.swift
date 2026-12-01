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
        (title: "You talk", symbol: "mic", status: "Working"),
        (title: "Wolf replies", symbol: "bubble.left", status: "Coming"),
        (title: "Picture and sound", symbol: "macwindow.on.rectangle", status: "Check in OBS")
    ]

    private enum Step: Int, CaseIterable {
        case welcome, rehearsal, obs

        var name: String {
            switch self {
            case .welcome: "Welcome"
            case .rehearsal: "Hear the wolf"
            case .obs: "Check OBS"
            }
        }

        var title: String {
            switch self {
            case .welcome: "Welcome to EchoPaw"
            case .rehearsal: "Try your mascot"
            case .obs: "Check your OBS output"
            }
        }
    }

    private struct Completion {
        let wolfPlayed: Bool
        let obsChecked: Bool
        let skippedSetup: Bool

        var title: String { skippedSetup ? "Setup skipped" : "Ready to rehearse" }
    }

    let session: PreviewSession
    @Binding var destination: WorkspacePage
    @AppStorage("onboardingStep") private var step = Step.welcome
    @AppStorage("onboardingCompleted") private var completed = false
    @AppStorage("onboardingWolfPlayed") private var wolfPlayed = false
    @State private var completion: Completion?
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow

    private var progressText: String { "Step \(step.rawValue + 1) of \(Step.allCases.count)" }
    private var progressLabel: String { "Setup progress. \(progressText): \(step.name)" }

    var body: some View {
        VStack(spacing: 0) {
            if completion == nil {
                progressHeader
                    .padding([.top, .horizontal], EP.space6)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: EP.space4) {
                    if step == .welcome && completion == nil {
                        Image(nsImage: NSApplication.shared.applicationIconImage)
                            .resizable()
                            .frame(width: 72, height: 72)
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
            }
            .scrollBounceBehavior(.basedOnSize)

            Divider()
            navigationBar
                .padding(EP.space4)
        }
        .frame(minWidth: 500, minHeight: 370)
        .onChange(of: step) { _, _ in
            guard completion == nil else { return }
            AccessibilityNotification.Announcement(progressLabel).post()
        }
    }

    private var progressHeader: some View {
        VStack(spacing: EP.space2) {
            HStack(spacing: EP.space1) {
                ForEach(Step.allCases, id: \.rawValue) { marker in
                    Capsule()
                        .fill(marker.rawValue <= step.rawValue ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: marker == step ? EP.space6 : EP.space2, height: EP.space2)
                }
            }
            Text("\(progressText) · \(step.name)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(progressLabel)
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
                } else {
                    Button("Skip OBS") { finishSetup() }
                    Button("I saw and heard the mascot") { finishSetup(obsChecked: true) }
                }
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: EP.space3) {
            Text("EchoPaw brings a wolf mascot to your stream.")
                .font(BrandType.body)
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
                            .foregroundStyle(Color.accentColor)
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
            Text("The sample plays offline and needs no microphone access.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var rehearsal: some View {
        VStack(alignment: .leading, spacing: EP.space4) {
            Text("Choose your audio output, then hear the wolf’s short sample line. Your mascot moves as it speaks. This step works offline.")
                .font(BrandType.body)
            HStack(spacing: EP.space6) {
                PreviewSurface(session: session)
                    .frame(width: 132, height: 152)
                VStack(alignment: .leading, spacing: EP.space3) {
                    DevicePicker(audio: session.audio)
                    testSoundButton
                    playbackHelp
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

    private var obs: some View {
        VStack(alignment: .leading, spacing: EP.space4) {
            Text("Use a local OBS test scene. In macOS Screen Capture, choose Window Capture and select EchoPaw Mascot.")
                .font(BrandType.body)
            Button(session.captureActionTitle, systemImage: "macwindow.on.rectangle", action: session.toggleCapture)
                .disabled(session.character == nil || session.isStopped)
            Text("Add a macOS Audio Capture source for EchoPaw. Use a single source for the mascot’s audio to avoid doubling it.")
                .font(BrandType.body)
            Text("Play the sample while recording and watch the mascot’s mixer meter. Play back the recording to check that you see the mascot and hear its line once.")
                .font(BrandType.body)
            testSoundButton
            playbackHelp
            Link("OBS audio capture guide", destination: URL(string: "https://obsproject.com/kb/macos-desktop-audio-capture-guide")!)
        }
    }

    private func finish(_ completion: Completion) -> some View {
        VStack(alignment: .leading, spacing: EP.space4) {
            HStack {
                Image(systemName: completion.wolfPlayed ? "checkmark.circle.fill" : "minus.circle")
                    .foregroundStyle(completion.wolfPlayed ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
                Text(completion.wolfPlayed ? "Wolf played" : "Wolf sample skipped")
            }
            HStack {
                Image(systemName: completion.obsChecked ? "checkmark.circle.fill" : "minus.circle")
                    .foregroundStyle(completion.obsChecked ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
                Text(completion.obsChecked ? "You confirmed picture and sound in OBS" : "OBS picture and sound check skipped")
            }
            Text("Play the sample from Dashboard anytime. To run these steps again, choose Onboarding from Help or the EchoPaw menu bar item.")
                .font(BrandType.body)
        }
    }

    private var testSoundButton: some View {
        Button(session.testOutputActionTitle,
               systemImage: session.audio.isPlaying ? "stop.fill" : "play.fill") {
            session.toggleTestOutput()
            if session.audio.isPlaying { wolfPlayed = true }
        }
        .disabled(!session.canControlTestOutput)
    }

    @ViewBuilder
    private var playbackHelp: some View {
        if session.isStopped {
            Button("Resume preview", action: session.resume)
        } else if session.isMuted {
            Button("Unmute speech", action: session.toggleMute)
        } else if let error = session.audio.lastError {
            Label(error, systemImage: "exclamationmark.triangle").font(.callout)
        } else if !session.audio.isSelectedOutputAvailable {
            Label("Output unavailable", systemImage: "speaker.slash").font(.callout)
            if step == .obs {
                Button("Choose audio output") { showPage(.audio) }
            }
        }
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
        AccessibilityNotification.Announcement(result.title).post()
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
        Button("Onboarding") {
            openWindow(id: OnboardingView.windowID)
            NSApp.activate()
        }
    }
}
