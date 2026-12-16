//
//  ComponentGallery.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

#if DEBUG
import SwiftUI

/// Window > Show Component Gallery, in Debug builds only. The first sections use the live session. The rest show the
/// design-pass components in fixed states from `PreviewFixture`, for a design pass. Those only show: clicks pass
/// through them, and every fixture turns off when the live session stops and when the gallery closes, so nothing the
/// gallery holds can stay on past Emergency stop. They stay in the accessibility tree, so a design pass can read their
/// labels, and VoiceOver can still press them. A fixture's Show mascot window does nothing, so that press cannot open
/// a real mascot window.
struct ComponentGallery: View {
    let session: PreviewSession
    /// Made when the gallery opens rather than with the view, which SwiftUI may create many times.
    @State private var fixtures: [PreviewFixture] = []

    var body: some View {
        Form {
            Section("Current character") { PreviewSurface(session: session).frame(height: EP.stageMinHeight) }
            Section("Session controls") { SessionControls(session: session) }
            Section("Output device") { DevicePicker(audio: session.audio) }
            if !fixtures.isEmpty {
                fixtureSections
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 600)
        .onAppear {
            if fixtures.isEmpty { fixtures = PreviewFixture.State.allCases.map(PreviewFixture.init) }
        }
        .onDisappear {
            fixtures.forEach { $0.stop() }
            fixtures = []
        }
        .onChange(of: session.isStopped) { _, stopped in
            if stopped { fixtures.forEach { $0.stop() } }
        }
    }

    @ViewBuilder private var fixtureSections: some View {
        Section("Session state line") {
            ForEach([PreviewFixture.State.ready, .muted, .resumed]) { state in
                // The line takes the full row, as under the Dashboard heading, with the state named above it.
                VStack(alignment: .leading, spacing: EP.space1) {
                    Text(state.rawValue).font(.caption).foregroundStyle(.secondary)
                    shown(state) { SessionStateLine(session: $0.session) }
                }
            }
        }
        Section("Stopped banner") {
            shown(.stopped) { StoppedBanner(session: $0.session) }
        }
        Section("Still off after Resume") {
            // Character shows each part's state. The Dashboard leaves that to its state line.
            shown(.resumed) { StillOffRow(session: $0.session) }
            shown(.resumed) { StillOffRow(session: $0.session, showsStates: false) }
        }
        Section("Playback reason") {
            shown(.stopped) { PlaybackReason(session: $0.session, offersResume: true) }
            shown(.muted) { PlaybackReason(session: $0.session) }
            shown(.missingOutput) { PlaybackReason(session: $0.session, chooseOutput: {}) }
        }
        Section("Notice") {
            // A warning and a note, each with an existing app message, so the gallery adds no words of its own.
            NoticeLabel(MicrophoneMessage.inputNotConnected(named: nil, for: .mouthMovement))
            NoticeLabel(MicrophoneMessage.noWordsRecognized)
        }
    }

    /// One component drawn from a fixture, with the fixture's microphone and preferences. It never takes a click.
    @ViewBuilder
    private func shown(_ state: PreviewFixture.State,
                       @ViewBuilder _ content: (PreviewFixture) -> some View) -> some View {
        if let fixture = fixtures.first(where: { $0.state == state }) {
            content(fixture)
                .previewFixture(fixture)
                .allowsHitTesting(false)
        }
    }
}
#endif
