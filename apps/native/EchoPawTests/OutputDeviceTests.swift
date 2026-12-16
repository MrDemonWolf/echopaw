//
//  OutputDeviceTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

/// A chosen output keeps its name with its ID, so the Output picker, the Dashboard and the error can name a device
/// that is not connected. The device lists are synthetic, so no test depends on this Mac's hardware.
@MainActor
@Suite("Output device names")
struct OutputDeviceTests {
    private static let headphones = PreviewAudio.OutputDevice(uid: "ep-test-headphones", name: "Fixture Headphones")

    @Test("Choosing an output saves its name, and System Default clears both keys")
    func choosingSavesName() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let audio = PreviewAudio(preferences: fixture.preferences, listDevices: { [Self.headphones] })

        audio.selectOutput(Self.headphones.uid)
        #expect(audio.selectedDeviceName == "Fixture Headphones")
        #expect(audio.selectedOutputLabel == "Fixture Headphones")
        #expect(fixture.preferences.string(forKey: "outputDeviceUID") == Self.headphones.uid)
        #expect(fixture.preferences.string(forKey: "outputDeviceName") == "Fixture Headphones")

        audio.selectOutput(nil)
        #expect(audio.selectedDeviceName == nil)
        #expect(audio.selectedOutputLabel == "System Default")
        #expect(fixture.preferences.object(forKey: "outputDeviceUID") == nil)
        #expect(fixture.preferences.object(forKey: "outputDeviceName") == nil)
    }

    @Test("After a relaunch without the device, the picker, the Dashboard row, the status and the error name it")
    func disconnectedOutputIsNamed() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        PreviewAudio(preferences: fixture.preferences, listDevices: { [Self.headphones] })
            .selectOutput(Self.headphones.uid)

        // The session lists this Mac's real outputs, which never include the synthetic ID.
        let session = PreviewSession(preferences: fixture.preferences, characterStorage: fixture.storage)
        let audio = session.audio
        try #require(!audio.devices.contains { $0.uid == Self.headphones.uid })
        #expect(audio.selectedDeviceUID == Self.headphones.uid)
        #expect(!audio.isSelectedOutputAvailable)
        #expect(audio.selectedOutputLabel == "Fixture Headphones (not connected)")
        #expect(audio.lastError == "Fixture Headphones is not connected. Reconnect it or choose another output.")
        #expect(session.playbackLabel == "Output not connected")
        #expect(!session.canTestOutput)
        audio.playTest()
        #expect(!audio.isPlaying)
        #expect(fixture.preferences.string(forKey: "outputDeviceName") == "Fixture Headphones",
                "A missing device keeps its saved name")
    }

    @Test("A device renamed in macOS is saved under its new name at the next refresh")
    func renamedDeviceUpdatesName() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        PreviewAudio(preferences: fixture.preferences, listDevices: { [Self.headphones] })
            .selectOutput(Self.headphones.uid)

        let renamed = PreviewAudio.OutputDevice(uid: Self.headphones.uid, name: "Stream Headset")
        let audio = PreviewAudio(preferences: fixture.preferences, listDevices: { [renamed] })
        #expect(audio.selectedDeviceName == "Stream Headset")
        #expect(audio.selectedOutputLabel == "Stream Headset")
        #expect(fixture.preferences.string(forKey: "outputDeviceName") == "Stream Headset")
    }

    @Test("An output saved before names were kept still reads as a saved output")
    func unnamedSavedOutput() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        fixture.preferences.set(Self.headphones.uid, forKey: "outputDeviceUID")

        let audio = PreviewAudio(preferences: fixture.preferences, listDevices: { [] })
        #expect(audio.selectedDeviceName == nil)
        #expect(audio.selectedOutputLabel == "Saved output (not connected)")
        #expect(audio.lastError == "Saved output is not connected. Reconnect it or choose another output.")
    }

    @Test("A name left without an ID is ignored")
    func strayNameIsIgnored() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        fixture.preferences.set("Fixture Headphones", forKey: "outputDeviceName")

        let audio = PreviewAudio(preferences: fixture.preferences, listDevices: { [Self.headphones] })
        #expect(audio.selectedDeviceUID == nil)
        #expect(audio.selectedDeviceName == nil)
        #expect(audio.selectedOutputLabel == "System Default")
        #expect(audio.lastError == nil)
    }
}

@MainActor
private struct Fixture {
    let suite = "com.mrdemonwolf.echopaw.tests.output." + UUID().uuidString
    let storage = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawOutput-" + UUID().uuidString, directoryHint: .isDirectory)
    let preferences: UserDefaults

    init() throws {
        preferences = try #require(UserDefaults(suiteName: suite))
        preferences.set(true, forKey: "useSampleCharacter")
    }

    func remove() {
        try? FileManager.default.removeItem(at: storage)
        preferences.removePersistentDomain(forName: suite)
    }
}
