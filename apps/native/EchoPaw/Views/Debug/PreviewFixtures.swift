//
//  PreviewFixtures.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

#if DEBUG
import os
import SwiftUI

/// A session in a fixed state for `#Preview` canvases and the Component Gallery, so a design pass can see each state
/// without clicking through the app (design review round 2, B20). Each one uses the starter wolf, its own preferences
/// in the temporary folder, a blink timer that never fires, so the eyes stay open, a microphone that never asks for
/// access or captures sound, and no mascot window. Nothing here touches the live session.
@MainActor
struct PreviewFixture {
    enum State: String, CaseIterable, Identifiable {
        case ready = "Ready"
        case stopped = "Stopped"
        case resumed = "After Resume"
        case muted = "Muted"
        case missingOutput = "Output missing"

        var id: Self { self }
    }

    /// The saved output in the missing output state. No Mac has a device with this ID.
    static let missingOutputID = "com.mrdemonwolf.echopaw.preview.missing-output"

    let state: State
    let session: PreviewSession
    let mic: LocalMicrophone
    let preferences: UserDefaults

    init(_ state: State) {
        self.state = state
        // One folder per state, emptied each time, so canvases and the gallery never pile up files. The preferences
        // plist sits in it rather than in ~/Library/Preferences, as the unit tests' throwaway preferences do.
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "EchoPawPreviewFixtures", directoryHint: .isDirectory)
            .appending(path: String(describing: state), directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let domain = folder.appending(path: "preferences").path(percentEncoded: false)
        guard let preferences = UserDefaults(suiteName: domain) else {
            preconditionFailure("Preview fixture preferences at \(domain) could not be opened")
        }
        preferences.removePersistentDomain(forName: domain)
        preferences.set(true, forKey: "useSampleCharacter")
        if state == .missingOutput {
            preferences.set(Self.missingOutputID, forKey: "outputDeviceUID")
            preferences.set("Studio headphones", forKey: "outputDeviceName")
        }
        self.preferences = preferences
        let storage = folder.appending(path: "Characters", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: storage)
        session = PreviewSession(preferences: preferences, characterStorage: storage, schedule: { _, _ in Task {} })
        // A fixture's Show mascot window does nothing, so neither a canvas nor a VoiceOver press in the gallery can
        // open a real mascot window.
        session.opensMascotWindow = false
        mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { false }, discoverInputs: { [] },
                              preferences: preferences, worker: SilentMicrophone(), activity: { _ in })

        switch state {
        case .ready, .missingOutput:
            break
        case .stopped:
            session.emergencyStop()
        case .resumed:
            // Resume leaves the mascot window, listening and speech off, so the still-off row lists all three.
            session.emergencyStop()
            session.resume()
        case .muted:
            session.toggleMute()
        }
    }

    /// Turns everything in this fixture off, as Emergency stop does for the live session.
    func stop() {
        mic.stop()
        session.emergencyStop()
    }
}

/// Stands in for the capture session, so a fixture's Start listening never opens a microphone.
private struct SilentMicrophone: MicrophoneCapture {
    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {}
    func stop() {}
    func setPlaying(_ value: Bool) {}
}

extension View {
    /// Gives a view the fixture's microphone and preferences, as the workspace window gives the live ones.
    func previewFixture(_ fixture: PreviewFixture) -> some View {
        environment(fixture.mic).defaultAppStorage(fixture.preferences)
    }
}
#endif
