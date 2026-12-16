//
//  PreferencesView.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct AudioPreferences: View {
    @Bindable var session: PreviewSession

    var body: some View {
        Form {
            Section("Playback") {
                DevicePicker(audio: session.audio)
                Slider(value: Binding(get: { session.audio.volume }, set: { session.audio.volume = $0 }), in: 0...1) {
                    Text("Volume")
                }
                if let error = session.audio.lastError {
                    Label(error, systemImage: "exclamationmark.triangle")
                }
            }
            Section {
                LabeledContent {
                    // The same rule and help as the Dashboard button beside the character name.
                    Button(session.captureActionTitle, action: session.toggleCapture)
                        .disabled(session.character == nil || session.isStopped)
                        .help("Show or hide the separate mascot window for OBS (⇧⌘O)")
                } label: {
                    Text("Mascot window")
                    if let captureReason { Text(captureReason) }
                }
                Toggle("Use green screen", isOn: $session.usesChromaKey)
            } header: {
                Text("OBS mascot window")
            } footer: {
                Text("In OBS, add Window Capture and choose EchoPaw Mascot. Turn on green screen only if OBS shows a solid background, then add a Chroma Key filter in OBS.")
            }
        }
    }

    /// Why Show mascot window is dimmed. Only Dashboard and Character carry the stopped banner, so this page names it.
    private var captureReason: String? {
        if session.isStopped { return "Resume preview first." }
        if session.character == nil { return "Choose a character first." }
        return nil
    }
}

struct GeneralPreferences: View {
    let isResetting: Bool
    let resetApp: () async throws -> Void
    @AppStorage("windowAppearance") private var appearance = "system"
    /// The app always provides it. A view built without it, such as a layout test, leaves the section out.
    @Environment(StopShortcut.self) private var stopShortcut: StopShortcut?
    @State private var confirmingReset = false
    @State private var confirmation = ""
    @State private var resetError: String?

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
            }
            if let stopShortcut {
                StopShortcutSection(shortcut: stopShortcut)
            }
            Section {
                LabeledContent("Reset EchoPaw") {
                    Button("Reset EchoPaw…", role: .destructive) {
                        confirmation = ""
                        confirmingReset = true
                    }
                }
                if isResetting {
                    ProgressView("Resetting EchoPaw…").controlSize(.small)
                }
                if let resetError {
                    Label(resetError, systemImage: "exclamationmark.triangle")
                }
            } header: {
                Text("Saved data")
            } footer: {
                Text("Clear preferences and saved credentials on this Mac. Quick Start opens the next time you launch EchoPaw.")
            }
        }
        .sheet(isPresented: $confirmingReset) {
            VStack(alignment: .leading, spacing: EP.space4) {
                Text("Reset EchoPaw?")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("EchoPaw will clear preferences and local copies of provider keys and Twitch tokens, then quit. Imported character files stay on this Mac. Manage online access in your provider accounts.")
                TextField("Type RESET to confirm", text: $confirmation)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("reset.confirmation")
                HStack {
                    Spacer()
                    Button("Cancel", role: .cancel) { confirmingReset = false }
                        .keyboardShortcut(.cancelAction)
                    Button("Reset and quit", role: .destructive) {
                        guard confirmation == "RESET" else { return }
                        confirmingReset = false
                        resetError = nil
                        Task {
                            do { try await resetApp() }
                            catch { resetError = error.localizedDescription }
                        }
                    }
                    .disabled(confirmation != "RESET")
                }
            }
            .padding(EP.space6)
            .frame(width: 400)
        }
    }
}

/// Turns on the system-wide Emergency stop shortcut and picks its chord. It only ever stops.
private struct StopShortcutSection: View {
    @Bindable var shortcut: StopShortcut

    var body: some View {
        Section {
            Toggle(isOn: $shortcut.isEnabled) {
                Text("Stop from any app")
                Text("Runs Emergency stop while OBS or a game is in front.")
            }
            Picker("Shortcut", selection: $shortcut.choice) {
                ForEach(StopShortcut.Choice.allCases) { Text($0.title).tag($0) }
            }
            .accessibilityIdentifier("general.stopShortcut.choice")
            if let problem = shortcut.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("general.stopShortcut.problem")
            }
        } header: {
            Text("Emergency stop shortcut")
        } footer: {
            Text("Off until you turn it on. It never resumes or unmutes. Inside EchoPaw, Shift-Command-K still stops.")
        }
    }
}

struct DevicePicker: View {
    let audio: PreviewAudio

    var body: some View {
        Picker("Output device", selection: Binding(
            get: { audio.selectedDeviceUID }, set: { audio.selectOutput($0) }
        )) {
            Text("System Default").tag(nil as String?)
            ForEach(audio.devices) { device in
                Text(device.name).tag(Optional(device.uid))
            }
            if let selected = audio.selectedDeviceUID, !audio.devices.contains(where: { $0.uid == selected }) {
                Text("Unavailable device").tag(Optional(selected))
            }
        }
        .help(audio.devices.first { $0.uid == audio.selectedDeviceUID }?.name
              ?? (audio.selectedDeviceUID == nil ? "System Default" : "Selected output is unavailable"))
    }
}

#if DEBUG
struct ComponentGallery: View {
    let session: PreviewSession

    var body: some View {
        Form {
            Section("Current character") { PreviewSurface(session: session).frame(height: EP.stageMinHeight) }
            Section("Session controls") { SessionControls(session: session) }
            Section("Output device") { DevicePicker(audio: session.audio) }
            Section("Status row examples") {
                StatusRow(title: "Connection", symbol: "bolt.slash", value: "Not connected")
                StatusRow(title: "Speech", symbol: "speaker.slash", value: "Muted")
                StatusRow(title: "Session", symbol: "stop.circle", value: "Stopped")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 440, minHeight: 450)
    }
}
#endif
