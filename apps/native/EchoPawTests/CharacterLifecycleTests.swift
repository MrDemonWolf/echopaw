//
//  CharacterLifecycleTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-02.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import EchoPaw

@MainActor
struct CharacterLifecycleTests {
    @Test("Preview blink stays enabled while a pack without a talking blink frame talks")
    func previewBlinkStaysSteadyWhileTalking() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        try workspace.writePNG("blinking.png", width: 16)
        let imported = try CharacterPack.importFolder(workspace.source, storageRoot: workspace.storage)
        try #require(imported.blinking != nil && imported.talkingBlinking == nil)
        workspace.preferences.set(false, forKey: "blinkAutomatically")
        let clock = ManualClock()
        let session = workspace.session(clock: clock)
        session.setPreviewVisible(true)
        defer { session.setPreviewVisible(false) }
        let character = try #require(session.character)

        for talking in [false, true, false, true, false] {
            session.setMicrophoneActivity(talking)
            #expect(session.isTalking == talking)
            #expect(session.canPreviewBlink)
        }

        session.setMicrophoneActivity(true)
        session.previewBlink()
        #expect(session.isBlinking)
        #expect(session.image === character.talking)
        #expect(session.canPreviewBlink)
        session.setMicrophoneActivity(false)
        #expect(session.image === character.blinking)
        try #require(clock.lastAlarm).fire()
        #expect(!session.isBlinking)

        session.emergencyStop()
        #expect(!session.canPreviewBlink)
    }

    @Test("Preview blink stays off for a pack without blink frames")
    func previewBlinkNeedsBlinkFrames() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Pack")
        session.setPreviewVisible(true)
        defer { session.setPreviewVisible(false) }

        #expect(!session.hasBlinkFrames)
        #expect(!session.canPreviewBlink)
        session.previewBlink()
        #expect(!session.isBlinking)
    }

    @Test("A saved character that fails at launch stays flagged until the streamer picks a character")
    func launchFailureStaysVisibleUntilResolved() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try FileManager.default.createDirectory(at: workspace.storage, withIntermediateDirectories: true)
        try Data("not a character".utf8).write(to: workspace.savedFile)

        let session = workspace.session()
        #expect(session.savedCharacterFailedToLoad)
        #expect(session.characterError == PackError.savedUnavailable.errorDescription)
        #expect(session.character?.name == "Blue wolf")

        session.importCharacter(.failure(CocoaError(.fileReadNoPermission)))
        #expect(session.characterError != nil)
        #expect(session.savedCharacterFailedToLoad)

        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        session.importCharacter(.success(workspace.source))
        #expect(!session.savedCharacterFailedToLoad)
        #expect(session.characterError == nil)
        #expect(session.character?.name == "Pack")
    }

    @Test("Choosing the starter wolf on purpose is not a load failure")
    func starterWolfSkipsTheSavedCharacter() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try FileManager.default.createDirectory(at: workspace.storage, withIntermediateDirectories: true)
        try Data("not a character".utf8).write(to: workspace.savedFile)
        workspace.preferences.set(true, forKey: "useSampleCharacter")

        let session = workspace.session()
        #expect(!session.savedCharacterFailedToLoad)
        #expect(session.characterError == nil)
        #expect(session.character?.name == "Blue wolf")
    }

    @Test("Remove imported character deletes the stored pack and its empty folder, then shows the starter wolf")
    func removeDeletesTheStoredPack() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        let session = workspace.session()
        #expect(!session.hasSavedCharacter)
        session.requestImportedCharacterRemoval()
        #expect(!session.isConfirmingCharacterRemoval)
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Pack")
        #expect(session.hasSavedCharacter)
        #expect(!session.usesStarterWolf)

        session.requestImportedCharacterRemoval()
        #expect(session.isConfirmingCharacterRemoval)
        #expect(FileManager.default.fileExists(atPath: workspace.savedFile.path))
        session.removeImportedCharacter()
        #expect(!session.isConfirmingCharacterRemoval)
        #expect(!session.hasSavedCharacter)
        #expect(session.usesStarterWolf)
        #expect(!FileManager.default.fileExists(atPath: workspace.savedFile.path))
        #expect(!FileManager.default.fileExists(atPath: workspace.storage.path))
        #expect(session.character?.name == "Blue wolf")
        #expect(session.characterError == nil)
        #expect(session.recentActivity.first == "Removed imported character")
        #expect(workspace.preferences.bool(forKey: "useSampleCharacter"))

        let relaunched = workspace.session()
        #expect(relaunched.character?.name == "Blue wolf")
        #expect(!relaunched.hasSavedCharacter)
    }

    @Test("Removing a pack the streamer switched away from keeps the starter wolf on screen")
    func removeWhileTheStarterWolfShows() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        session.useSample()
        try #require(session.usesStarterWolf && session.hasSavedCharacter)

        session.removeImportedCharacter()
        #expect(!FileManager.default.fileExists(atPath: workspace.savedFile.path))
        #expect(session.character?.name == "Blue wolf")
        #expect(session.usesStarterWolf)
        #expect(session.recentActivity.prefix(2) == ["Removed imported character", "Selected starter wolf"])
    }

    @Test("A saved pack that will not open can be removed, and other files in its folder stay")
    func removeClearsAnUnreadablePack() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try FileManager.default.createDirectory(at: workspace.storage, withIntermediateDirectories: true)
        try Data("not a character".utf8).write(to: workspace.savedFile)
        let neighbor = workspace.storage.appending(path: "notes.txt")
        try Data("keep me".utf8).write(to: neighbor)
        let session = workspace.session()
        try #require(session.savedCharacterFailedToLoad)
        #expect(session.hasSavedCharacter)

        session.removeImportedCharacter()
        #expect(!session.savedCharacterFailedToLoad)
        #expect(!session.hasSavedCharacter)
        #expect(session.characterError == nil)
        #expect(!FileManager.default.fileExists(atPath: workspace.savedFile.path))
        #expect(FileManager.default.fileExists(atPath: neighbor.path))
    }

    @Test("Reset leaves the starter wolf active and keeps the imported pack on disk")
    func resetLeavesTheStarterWolfActive() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Pack")
        // Switching away is the case where clearing preferences used to bring the pack back.
        session.useSample()
        try #require(workspace.preferences.bool(forKey: "useSampleCharacter"))

        let store = EmptySecretStore()
        let keys = ProviderKeys(store: store, verification: ProviderKeyVerification { _ in 200 })
        let twitch = TwitchConnections(store: store, clientID: nil, defaults: workspace.preferences)
        let reset = EchoPawReset(preferences: workspace.preferences, domain: workspace.suite,
                                 keys: keys, twitch: twitch) {}
        try await reset.run(stopping: session.emergencyStop)

        #expect(workspace.preferences.bool(forKey: "useSampleCharacter"))
        #expect(FileManager.default.fileExists(atPath: workspace.savedFile.path))
        let relaunched = workspace.session()
        #expect(relaunched.character?.name == "Blue wolf")
        #expect(relaunched.hasSavedCharacter)
        #expect(!relaunched.savedCharacterFailedToLoad)
    }

    @Test("Apply images keeps the name, blink frames, outfits and accessories that fit the canvas")
    func applyImagesKeepsWhatFits() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Fixture Fox")
        session.selectOutfit("cozy")
        session.setAccessory("hat", enabled: true)
        let red = CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
        let idle = try workspace.writePNG("new/quiet.png", width: 16, fill: red)
        let speaking = try workspace.writePNG("new/loud.png", width: 16, fill: red)

        session.importCharacterImages(idle: idle, speaking: speaking)
        #expect(session.pendingImageReplacement == nil)
        #expect(session.characterError == nil)
        let character = try #require(session.character)
        #expect(character.name == "Fixture Fox")
        #expect(character.blinking != nil)
        #expect(character.talkingBlinking != nil)
        #expect(character.outfits.map(\.id) == ["cozy"])
        #expect(character.accessories.map(\.id) == ["hat"])
        #expect(try hasVisiblePixels(character.idle))
        #expect(session.outfitID == "cozy")
        #expect(session.accessoryIDs == ["hat"])

        let saved = try #require(try CharacterPack.saved(storageRoot: workspace.storage))
        #expect(saved.name == "Fixture Fox")
        #expect(saved.blinking != nil && saved.talkingBlinking != nil)
        #expect(saved.outfits.map(\.name) == ["Cozy"])
        #expect(saved.accessories.map(\.name) == ["Party hat"])
        #expect(try hasVisiblePixels(saved.talking))
    }

    @Test("Apply images asks before removing art that no longer fits, and names each part")
    func applyImagesConfirmsBeforeRemoving() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Fixture Fox")
        let before = try Data(contentsOf: workspace.savedFile)
        let idle = try workspace.writePNG("new/quiet.png", width: 24)
        let speaking = try workspace.writePNG("new/loud.png", width: 24)

        session.importCharacterImages(idle: idle, speaking: speaking)
        let pending = try #require(session.pendingImageReplacement)
        #expect(pending.removals == ["the blink frame", "the talking blink frame", "the Cozy outfit"])
        #expect(pending.hiddenCharacter == nil)
        #expect(session.isConfirmingImageReplacement)
        #expect(session.characterError == nil)
        #expect(session.character?.idle.size == NSSize(width: 16, height: 16))
        #expect(try Data(contentsOf: workspace.savedFile) == before)

        session.isConfirmingImageReplacement = false
        #expect(session.pendingImageReplacement == nil)
        #expect(try Data(contentsOf: workspace.savedFile) == before)

        session.applyImageReplacement(pending)
        #expect(session.pendingImageReplacement == nil)
        let character = try #require(session.character)
        #expect(character.name == "Fixture Fox")
        #expect(character.idle.size == NSSize(width: 24, height: 24))
        #expect(character.blinking == nil && character.talkingBlinking == nil)
        #expect(character.outfits.isEmpty)
        #expect(character.accessories.map(\.id) == ["hat"])
        #expect(session.recentActivity.first == "Applied character images")
    }

    @Test("Asking to remove art clears an earlier Apply images error")
    func confirmationClearsAStaleError() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Fixture Fox")
        let idle = try workspace.writePNG("new/quiet.png", width: 24)
        let small = try workspace.writePNG("new/small.png", width: 16)
        let speaking = try workspace.writePNG("new/loud.png", width: 24)

        session.importCharacterImages(idle: idle, speaking: small)
        #expect(session.characterError
            == PackError.canvasMismatch("small.png (Talking image)", base: "quiet.png (Idle image)").errorDescription)
        #expect(session.pendingImageReplacement == nil)

        session.importCharacterImages(idle: idle, speaking: speaking)
        #expect(session.pendingImageReplacement != nil)
        #expect(session.characterError == nil)
        session.isConfirmingImageReplacement = false
        #expect(session.characterError == nil)
    }

    @Test("Replacing images without an answer never touches the saved character")
    func replacingImagesFailsClosed() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        _ = try CharacterPack.importFolder(workspace.source, storageRoot: workspace.storage)
        let before = try Data(contentsOf: workspace.savedFile)
        let idle = try workspace.writePNG("new/quiet.png", width: 24)
        let speaking = try workspace.writePNG("new/loud.png", width: 24)

        let removal = #expect(throws: CharacterPack.ReplacementNeedsConfirmation.self) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: workspace.storage,
                                           removing: ["the blink frame"])
        }
        #expect(removal?.removals.count == 3)
        #expect(try Data(contentsOf: workspace.savedFile) == before)
    }

    @Test("Asking first never writes, even when everything would stay")
    func askingFirstNeverWrites() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        _ = try CharacterPack.importFolder(workspace.source, storageRoot: workspace.storage)
        let before = try Data(contentsOf: workspace.savedFile)
        let idle = try workspace.writePNG("new/quiet.png", width: 16)
        let speaking = try workspace.writePNG("new/loud.png", width: 16)

        let confirmation = #expect(throws: CharacterPack.ReplacementNeedsConfirmation.self) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: workspace.storage,
                                           askingFirst: true)
        }
        #expect(confirmation?.savedName == "Fixture Fox")
        #expect(confirmation?.removals == [])
        #expect(try Data(contentsOf: workspace.savedFile) == before)
    }

    @Test("Apply images asks before changing a saved character the starter wolf is hiding")
    func applyImagesAsksWhileTheStarterWolfShows() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        session.useSample()
        try #require(session.usesStarterWolf && session.hasSavedCharacter)
        let before = try Data(contentsOf: workspace.savedFile)
        let red = CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
        let idle = try workspace.writePNG("new/quiet.png", width: 16, fill: red)
        let speaking = try workspace.writePNG("new/loud.png", width: 16, fill: red)

        session.importCharacterImages(idle: idle, speaking: speaking)
        let pending = try #require(session.pendingImageReplacement)
        #expect(pending.hiddenCharacter == .named("Fixture Fox"))
        #expect(pending.removals.isEmpty)
        #expect(pending.title == "Replace the art of Fixture Fox?")
        #expect(pending.message.contains("Idle and Talking art of Fixture Fox"))
        #expect(pending.message.contains("Its name, blink frames, outfits and accessories stay."))
        #expect(try Data(contentsOf: workspace.savedFile) == before)
        #expect(session.character?.name == "Blue wolf")
        #expect(session.usesStarterWolf)

        session.isConfirmingImageReplacement = false
        #expect(try Data(contentsOf: workspace.savedFile) == before)

        session.applyImageReplacement(pending)
        #expect(session.pendingImageReplacement == nil)
        #expect(session.characterError == nil)
        #expect(!session.usesStarterWolf)
        let character = try #require(session.character)
        #expect(character.name == "Fixture Fox")
        #expect(character.blinking != nil && character.talkingBlinking != nil)
        #expect(character.outfits.map(\.id) == ["cozy"])
        #expect(character.accessories.map(\.id) == ["hat"])
        #expect(try hasVisiblePixels(character.idle))
        #expect(!workspace.preferences.bool(forKey: "useSampleCharacter"))
    }

    @Test("Start new character replaces the hidden saved character with just the two images")
    func startNewCharacterReplacesTheHiddenPack() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        session.useSample()
        let before = try Data(contentsOf: workspace.savedFile)
        let idle = try workspace.writePNG("new/quiet.png", width: 24)
        let speaking = try workspace.writePNG("new/loud.png", width: 24)

        session.importCharacterImages(idle: idle, speaking: speaking)
        let pending = try #require(session.pendingImageReplacement)
        #expect(pending.hiddenCharacter == .named("Fixture Fox"))
        #expect(pending.removals == ["the blink frame", "the talking blink frame", "the Cozy outfit"])
        #expect(pending.message.contains("EchoPaw will also remove"))
        #expect(pending.message.contains("the Cozy outfit"))
        #expect(try Data(contentsOf: workspace.savedFile) == before)

        session.startCharacter(from: pending)
        #expect(session.pendingImageReplacement == nil)
        #expect(session.characterError == nil)
        #expect(!session.usesStarterWolf)
        #expect(session.recentActivity.first == "Started a new character")
        let saved = try #require(try CharacterPack.saved(storageRoot: workspace.storage))
        #expect(saved.name == "quiet")
        #expect(saved.idle.size == NSSize(width: 24, height: 24))
        #expect(saved.blinking == nil && saved.talkingBlinking == nil)
        #expect(saved.outfits.isEmpty && saved.accessories.isEmpty)
    }

    @Test("Apply images asks before replacing a hidden saved character that will not open")
    func applyImagesAsksBeforeReplacingAnUnreadablePack() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try FileManager.default.createDirectory(at: workspace.storage, withIntermediateDirectories: true)
        try Data("not a character".utf8).write(to: workspace.savedFile)
        let session = workspace.session()
        try #require(session.usesStarterWolf && session.savedCharacterFailedToLoad)
        let idle = try workspace.writePNG("new/quiet.png", width: 16)
        let speaking = try workspace.writePNG("new/loud.png", width: 16)

        session.importCharacterImages(idle: idle, speaking: speaking)
        let pending = try #require(session.pendingImageReplacement)
        #expect(pending.hiddenCharacter == .unreadable)
        #expect(session.characterError == PackError.savedUnavailable.errorDescription)
        #expect(try Data(contentsOf: workspace.savedFile) == Data("not a character".utf8))

        session.startCharacter(from: pending)
        #expect(session.character?.name == "quiet")
        #expect(!session.savedCharacterFailedToLoad)
        #expect(session.characterError == nil)
    }

    @Test("Larger art that uses up the pixel budget asks before dropping accessories")
    func pixelBudgetAsksBeforeDroppingAccessories() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        for name in ["one", "two", "three"] {
            try workspace.writePNG("art/\(name).png", width: 2_048)
        }
        try workspace.writeManifest("""
        {"version": 1, "props": {
          "one": {"image": "art/one.png"}, "two": {"image": "art/two.png"}, "three": {"image": "art/three.png"}
        }}
        """)
        _ = try CharacterPack.importFolder(workspace.source, storageRoot: workspace.storage)
        let idle = try workspace.writePNG("new/quiet.png", width: 2_048)
        let speaking = try workspace.writePNG("new/loud.png", width: 2_048)

        let removal = #expect(throws: CharacterPack.ReplacementNeedsConfirmation.self) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: workspace.storage)
        }
        let removals = try #require(removal?.removals)
        #expect(removals == ["the one accessory", "the three accessory", "the two accessory"])
        let pack = try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: workspace.storage,
                                                  removing: removals)
        #expect(pack.accessories.isEmpty)
        #expect(pack.idle.size == NSSize(width: 2_048, height: 2_048))
    }

    @Test("Use imported character switches back from the starter wolf")
    func useImportedCharacterSwitchesBack() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        #expect(session.usesStarterWolf)
        #expect(!session.canUseImportedCharacter)
        session.importCharacter(.success(workspace.source))
        #expect(!session.canUseImportedCharacter)
        session.useSample()
        #expect(session.canUseImportedCharacter)

        session.useImportedCharacter()
        #expect(session.character?.name == "Fixture Fox")
        #expect(session.character?.outfits.map(\.id) == ["cozy"])
        #expect(!session.usesStarterWolf)
        #expect(!session.canUseImportedCharacter)
        #expect(!workspace.preferences.bool(forKey: "useSampleCharacter"))
        #expect(session.recentActivity.first == "Selected imported character")
    }

    @Test("Use imported character reports a saved pack that will not open")
    func useImportedCharacterReportsAFailure() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try FileManager.default.createDirectory(at: workspace.storage, withIntermediateDirectories: true)
        try Data("not a character".utf8).write(to: workspace.savedFile)
        workspace.preferences.set(true, forKey: "useSampleCharacter")
        let session = workspace.session()
        try #require(session.canUseImportedCharacter && !session.savedCharacterFailedToLoad)

        session.useImportedCharacter()
        #expect(session.character?.name == "Blue wolf")
        #expect(session.savedCharacterFailedToLoad)
        #expect(session.characterError == PackError.savedUnavailable.errorDescription)
    }

    @Test("Blink images alone go onto the imported character on screen and keep everything else")
    func blinkOnlyKeepsTheRest() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Fixture Fox")
        session.selectOutfit("cozy")
        session.setAccessory("hat", enabled: true)
        let red = CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
        let blink = try workspace.writePNG("new/eyes-shut.png", width: 16, fill: red)
        #expect(session.applyImagesBlocker(idle: false, speaking: false, blinks: true) == nil)

        session.importCharacterImages(idle: nil, speaking: nil, blinking: blink)
        #expect(session.pendingImageReplacement == nil)
        #expect(session.characterError == nil)
        let character = try #require(session.character)
        #expect(character.name == "Fixture Fox")
        let blinking = try #require(character.blinking)
        let talkingBlinking = try #require(character.talkingBlinking)
        #expect(try hasVisiblePixels(blinking))
        #expect(try !hasVisiblePixels(character.idle))
        #expect(try !hasVisiblePixels(character.talking))
        #expect(try !hasVisiblePixels(talkingBlinking))
        #expect(session.outfitID == "cozy")
        #expect(session.accessoryIDs == ["hat"])

        let saved = try #require(try CharacterPack.saved(storageRoot: workspace.storage))
        #expect(saved.name == "Fixture Fox")
        let savedBlinking = try #require(saved.blinking)
        #expect(try hasVisiblePixels(savedBlinking))
        #expect(try !hasVisiblePixels(saved.idle))
        #expect(saved.talkingBlinking != nil)
        #expect(saved.outfits.map(\.id) == ["cozy"])
        #expect(saved.accessories.map(\.id) == ["hat"])
    }

    @Test("A Talking blink picked with new base art replaces only the talking blink frame")
    func speakingBlinkWithBaseArt() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Fixture Fox")
        let red = CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
        let idle = try workspace.writePNG("new/quiet.png", width: 16)
        let speaking = try workspace.writePNG("new/loud.png", width: 16)
        let blink = try workspace.writePNG("new/talk-shut.png", width: 16, fill: red)

        session.importCharacterImages(idle: idle, speaking: speaking, talkingBlinking: blink)
        #expect(session.pendingImageReplacement == nil)
        #expect(session.characterError == nil)
        let talkingBlinking = try #require(session.character?.talkingBlinking)
        #expect(try hasVisiblePixels(talkingBlinking))
        let saved = try #require(try CharacterPack.saved(storageRoot: workspace.storage))
        #expect(saved.blinking != nil)
        let savedTalkingBlinking = try #require(saved.talkingBlinking)
        #expect(try hasVisiblePixels(savedTalkingBlinking))
    }

    @Test("A picked blink frame replaces the saved one, so only art that no longer fits is listed")
    func pickedBlinkIsNotARemoval() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        try #require(session.character?.name == "Fixture Fox")
        let before = try Data(contentsOf: workspace.savedFile)
        let idle = try workspace.writePNG("new/quiet.png", width: 24)
        let speaking = try workspace.writePNG("new/loud.png", width: 24)
        let blink = try workspace.writePNG("new/eyes-shut.png", width: 24)
        let talkingBlink = try workspace.writePNG("new/talk-shut.png", width: 24)

        session.importCharacterImages(idle: idle, speaking: speaking, blinking: blink, talkingBlinking: talkingBlink)
        #expect(session.pendingImageReplacement?.removals == ["the Cozy outfit"])
        session.isConfirmingImageReplacement = false

        session.importCharacterImages(idle: idle, speaking: speaking, blinking: blink)
        let pending = try #require(session.pendingImageReplacement)
        #expect(pending.removals == ["the talking blink frame", "the Cozy outfit"])
        #expect(pending.hiddenCharacter == nil)
        #expect(try Data(contentsOf: workspace.savedFile) == before)
        session.isConfirmingImageReplacement = false
        #expect(try Data(contentsOf: workspace.savedFile) == before)

        session.applyImageReplacement(pending)
        #expect(session.pendingImageReplacement == nil)
        #expect(session.characterError == nil)
        let character = try #require(session.character)
        #expect(character.name == "Fixture Fox")
        #expect(character.blinking?.size == NSSize(width: 24, height: 24))
        #expect(character.talkingBlinking == nil)
        #expect(character.outfits.isEmpty)
    }

    @Test("Blink images alone are refused while the starter wolf shows")
    func blinkOnlyUnderTheStarterWolf() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let blink = try workspace.writePNG("new/eyes-shut.png", width: 16)
        let session = workspace.session()
        try #require(session.usesStarterWolf && !session.hasSavedCharacter)

        session.importCharacterImages(idle: nil, speaking: nil, blinking: blink)
        #expect(session.characterError
            == "The starter wolf is built in. Choose Idle and Talking too to make your own character.")
        #expect(session.pendingImageReplacement == nil)
        #expect(!FileManager.default.fileExists(atPath: workspace.savedFile.path))

        try workspace.writeFoxPack()
        session.importCharacter(.success(workspace.source))
        session.useSample()
        try #require(session.canUseImportedCharacter)
        let before = try Data(contentsOf: workspace.savedFile)
        session.importCharacterImages(idle: nil, speaking: nil, talkingBlinking: blink)
        #expect(session.characterError
            == "Switch to your imported character to add only blink images, or choose Idle and Talking too.")
        #expect(session.pendingImageReplacement == nil)
        #expect(session.character?.name == "Blue wolf")
        #expect(try Data(contentsOf: workspace.savedFile) == before)

        session.useImportedCharacter()
        #expect(session.applyImagesBlocker(idle: false, speaking: false, blinks: true) == nil)
    }

    @Test("Idle without Talking is refused before any file is read")
    func idleWithoutSpeaking() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let idle = try workspace.writePNG("new/quiet.png", width: 16)
        let blink = try workspace.writePNG("new/eyes-shut.png", width: 16)
        let session = workspace.session()

        session.importCharacterImages(idle: idle, speaking: nil, blinking: blink)
        #expect(session.characterError == "Choose Idle and Talking together.")
        #expect(session.pendingImageReplacement == nil)
        #expect(!FileManager.default.fileExists(atPath: workspace.savedFile.path))
    }

    @Test("Four picks with nothing saved make a character that blinks")
    func fourPicksMakeACharacter() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let session = workspace.session()
        let picks = try ["quiet", "loud", "eyes-shut", "talk-shut"].map {
            try workspace.writePNG("new/\($0).png", width: 16)
        }

        session.importCharacterImages(idle: picks[0], speaking: picks[1], blinking: picks[2], talkingBlinking: picks[3])
        #expect(session.pendingImageReplacement == nil)
        #expect(session.characterError == nil)
        #expect(!session.usesStarterWolf)
        let character = try #require(session.character)
        #expect(character.name == "quiet")
        #expect(character.blinking != nil && character.talkingBlinking != nil)
        #expect(session.hasBlinkFrames)
    }

    @Test("Asking about a hidden character says picked blink frames replace its matching art")
    func hiddenCharacterMessageWithBlinks() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        session.useSample()
        try #require(session.usesStarterWolf && session.hasSavedCharacter)
        let before = try Data(contentsOf: workspace.savedFile)
        let picks = try ["quiet", "loud", "eyes-shut", "talk-shut"].map {
            try workspace.writePNG("new/\($0).png", width: 16)
        }

        session.importCharacterImages(idle: picks[0], speaking: picks[1], blinking: picks[2], talkingBlinking: picks[3])
        let pending = try #require(session.pendingImageReplacement)
        #expect(pending.hiddenCharacter == .named("Fixture Fox"))
        #expect(pending.removals.isEmpty)
        #expect(pending.message.contains("matching art of Fixture Fox"))
        #expect(pending.message.contains("Everything else stays."))
        #expect(pending.message.contains("just these images"))
        #expect(!pending.message.contains("Idle and Talking art"))
        #expect(try Data(contentsOf: workspace.savedFile) == before)
    }

    @Test("Start new character keeps the picked blink frames")
    func startNewCharacterWithBlinks() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writeFoxPack()
        let session = workspace.session()
        session.importCharacter(.success(workspace.source))
        session.useSample()
        let picks = try ["quiet", "loud", "eyes-shut", "talk-shut"].map {
            try workspace.writePNG("new/\($0).png", width: 24)
        }

        session.importCharacterImages(idle: picks[0], speaking: picks[1], blinking: picks[2], talkingBlinking: picks[3])
        let pending = try #require(session.pendingImageReplacement)
        #expect(pending.hiddenCharacter == .named("Fixture Fox"))
        #expect(pending.removals == ["the Cozy outfit"])

        session.startCharacter(from: pending)
        #expect(session.characterError == nil)
        let saved = try #require(try CharacterPack.saved(storageRoot: workspace.storage))
        #expect(saved.name == "quiet")
        #expect(saved.blinking?.size == NSSize(width: 24, height: 24))
        #expect(saved.talkingBlinking?.size == NSSize(width: 24, height: 24))
        #expect(saved.outfits.isEmpty && saved.accessories.isEmpty)
    }

    @Test("Start new character needs Idle and Talking and writes nothing without them")
    func startNewCharacterNeedsBaseArt() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let session = workspace.session()
        let speaking = try workspace.writePNG("new/loud.png", width: 16)
        let blink = try workspace.writePNG("new/eyes-shut.png", width: 16)
        let partial = PreviewSession.ImageReplacement(idle: nil, speaking: speaking, blinking: blink,
                                                      talkingBlinking: nil, removals: [], hiddenCharacter: .unreadable)

        session.startCharacter(from: partial)
        #expect(session.characterError == PackError.baseImagesNeeded.errorDescription)
        #expect(session.usesStarterWolf)
        #expect(!FileManager.default.fileExists(atPath: workspace.savedFile.path))
    }
}

/// Holds no credentials, so Reset can run without touching the Keychain.
private actor EmptySecretStore: ConnectionSecretStore {
    func read(_ account: String) -> Data? { nil }
    func write(_ data: Data, account: String) {}
    func remove(_ account: String) {}
}

/// A throwaway character folder, storage folder and preferences, all under one temporary root.
@MainActor
private struct Workspace {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawLifecycle-" + UUID().uuidString, directoryHint: .isDirectory)
    /// Keeps the plist under `root` instead of ~/Library/Preferences. See TestPreferences.
    var suite: String { TestPreferences.domain(in: root) }
    let preferences: UserDefaults

    var source: URL { root.appending(path: "Pack", directoryHint: .isDirectory) }
    var storage: URL { root.appending(path: "Characters", directoryHint: .isDirectory) }
    var savedFile: URL { storage.appending(path: "character.plist") }

    init() throws {
        preferences = try #require(UserDefaults(suiteName: TestPreferences.domain(in: root)))
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    }

    func session(clock: ManualClock = ManualClock()) -> PreviewSession {
        let session = PreviewSession(preferences: preferences, characterStorage: storage,
                                     schedule: clock.schedule, blinkInterval: { .seconds(4) })
        session.reducesMotion = false
        return session
    }

    /// Writes a transparent PNG with an optional 2 × 2 colored square at (1, 1).
    @discardableResult
    func writePNG(_ path: String, width: Int, height: Int? = nil, fill: CGColor? = nil) throws -> URL {
        let url = source.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let context = try #require(CGContext(
            data: nil, width: width, height: height ?? width, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if let fill {
            context.setFillColor(fill)
            context.fill(CGRect(x: 1, y: 1, width: 2, height: 2))
        }
        let image = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        try #require(CGImageDestinationFinalize(output))
        return url
    }

    func writeManifest(_ json: String) throws {
        try Data(json.utf8).write(to: source.appending(path: "manifest.json"))
    }

    /// Writes a 16 px pack with both blink frames, a Cozy outfit and a Party hat accessory.
    func writeFoxPack() throws {
        for name in ["idle", "talking", "blinking", "talking-blinking", "art/cozy-idle", "art/cozy-talking"] {
            try writePNG(name + ".png", width: 16)
        }
        try writePNG("art/hat.png", width: 4)
        try writeManifest("""
        {"version": 1, "name": "Fixture Fox", "anchors": {"head": {"x": 0.5, "y": 0.2}},
         "outfits": {"cozy": {"name": "Cozy", "idle": "art/cozy-idle.png", "talking": "art/cozy-talking.png"}},
         "props": {"hat": {"name": "Party hat", "image": "art/hat.png", "anchor": "head"}}}
        """)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
        preferences.removePersistentDomain(forName: suite)
    }
}

/// True when any pixel is not fully transparent, so a test can tell filled art from blank art.
@MainActor
private func hasVisiblePixels(_ image: NSImage) throws -> Bool {
    let art = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
    let context = try #require(CGContext(
        data: nil, width: art.width, height: art.height, bitsPerComponent: 8, bytesPerRow: art.width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(art, in: CGRect(x: 0, y: 0, width: art.width, height: art.height))
    let pixels = try #require(context.data).bindMemory(to: UInt8.self, capacity: art.width * art.height * 4)
    return stride(from: 3, to: art.width * art.height * 4, by: 4).contains { pixels[$0] > 0 }
}

/// Records blink alarms so a test decides when each one fires.
@MainActor
private final class ManualClock {
    struct Alarm {
        let delay: Duration
        let fire: @MainActor () -> Void
    }

    private(set) var lastAlarm: Alarm?

    func schedule(_ delay: Duration, fire: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        lastAlarm = Alarm(delay: delay, fire: fire)
        return Task {}
    }
}
