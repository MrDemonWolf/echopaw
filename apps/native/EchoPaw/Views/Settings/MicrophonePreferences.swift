//
//  MicrophonePreferences.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct MicrophonePreferences: View {
    let mic: LocalMicrophone
    let session: PreviewSession
    @AppStorage("micInput") private var input = ""
    @AppStorage("micFollowsVoice") private var followsVoice = true
    @Environment(\.appearsActive) private var windowIsActive
    @GestureState private var holdingTalk = false
    @State private var heldTurn: UUID?

    private var canUseTalk: Bool {
        windowIsActive && !session.isStopped && (mic.state == .off || mic.isTalkActive)
    }

    var body: some View {
        Section("Local microphone") {
            Picker("Input device", selection: $input) {
                Text("System Default").tag("")
                ForEach(mic.inputs, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                if !input.isEmpty && !mic.inputs.contains(where: { $0.uniqueID == input }) {
                    Text("Saved input").tag(input)
                }
            }
            Toggle("Move the mascot’s mouth when I speak", isOn: $followsVoice)
        }
        .disabled(mic.state != .off || session.isStopped)
        Section {
            LabeledContent("Listening status", value: mic.state.rawValue)
            Button(mic.state == .off ? "Start listening" : "Stop listening") {
                if mic.state != .off { mic.stop(); return }
                mic.start(deviceID: input, followsVoice: followsVoice, phrase: nil)
            }
            .disabled(session.isStopped || mic.isTalkActive || mic.requestingTalkAccess ||
                      (mic.state == .off && !followsVoice))
            if let message = mic.message { Text(message).font(.callout) }
        }
        .onAppear { mic.refreshInputs() }

        Section {
            Button(session.testOutputActionTitle, action: session.toggleTestOutput)
                .disabled(!session.canControlTestOutput)
            if mic.hasTalkAccess {
                HStack {
                    Label("Hold to Talk", systemImage: "mic")
                        .padding(.horizontal, EP.space3)
                        .padding(.vertical, EP.space2)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: EP.radiusControl))
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).updating($holdingTalk) { _, pressed, _ in
                            pressed = true
                        })
                        .accessibilityHidden(true)
                    Button(mic.isTalkActive ? "End Talk" : "Start Talk") {
                        if mic.isTalkActive { mic.endTalk() } else { beginTalk() }
                    }
                    .accessibilityHint("Starts or ends a local microphone test that lasts up to eight seconds.")
                }
                .disabled(!canUseTalk)
                if mic.isTalkActive {
                    Label(mic.state == .listening ? "Listening locally. Speak now." : "Getting the microphone ready…",
                          systemImage: mic.state == .listening ? "mic.fill" : "hourglass")
                }
                if let transcript = mic.rehearsalTranscript {
                    LabeledContent("Heard locally") { Text(transcript) }
                        .privacySensitive()
                }
            } else {
                Button(mic.requestingTalkAccess ? "Requesting access…" : "Allow microphone and speech access…") {
                    Task { await mic.requestTalkAccess() }
                }
                .disabled(!canUseTalk || mic.requestingTalkAccess)
            }
        } header: {
            Text("Talk rehearsal")
        } footer: {
            Text("Try the sample line, then Talk. Wait for Listening locally before speaking. The transcript stays on this Mac and clears after five seconds.")
        }
        .onChange(of: holdingTalk) { _, holding in
            if holding {
                heldTurn = beginTalk()
            } else if let turn = heldTurn {
                heldTurn = nil
                mic.endTalk(turn)
            }
        }
        .onChange(of: windowIsActive) { _, active in
            if active { mic.refreshInputs() } else { mic.cancelTalk() }
        }
        .onChange(of: mic.state) { _, state in
            if mic.isTalkActive && state == .listening {
                AccessibilityNotification.Announcement("Listening locally. Speak now.").post()
            }
        }
        .onDisappear { mic.cancelTalk() }
    }

    @discardableResult
    private func beginTalk() -> UUID? {
        guard canUseTalk, mic.hasTalkAccess else { return nil }
        let session = session
        return mic.beginTalk(deviceID: input, preparePlayback: session.prepareTalk) { [weak session] in
            session?.releaseTalk()
        }
    }
}
