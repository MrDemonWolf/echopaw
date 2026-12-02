//
//  PreviewSession.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Combine
import Observation

@MainActor
@Observable
final class PreviewSession {
    typealias BlinkScheduler = @MainActor (Duration, @escaping @MainActor () -> Void) -> Task<Void, Never>

    /// New Idle and Speaking art, plus the saved art it would remove, in plain words.
    struct ImageReplacement {
        let idle: URL
        let speaking: URL
        let removals: [String]
    }

    let audio: PreviewAudio
    private let capture = MascotWindow()
    private let preferences: UserDefaults
    private let characterStorage: URL?
    private let schedule: BlinkScheduler
    private let blinkInterval: () -> Duration

    @ObservationIgnored private var blinkTask: Task<Void, Never>?
    @ObservationIgnored private var blinkRevision: UInt64 = 0
    @ObservationIgnored private var displayOptionsObserver: AnyCancellable?
    @ObservationIgnored private var microphoneMayResumeAt: ContinuousClock.Instant?
    @ObservationIgnored var onEmergencyStop: (() -> Void)?
    @ObservationIgnored var onPlaybackChange: ((Bool) -> Void)?

    private(set) var isBlinking = false
    private(set) var character: CharacterPack?
    private var renderedPoses: CharacterPoses?
    private(set) var outfitID: String?
    private(set) var accessoryIDs: Set<String> = []
    private(set) var isMirrored = false
    private var importError: String?
    private var lookError: String?
    var characterError: String? { lookError ?? importError }
    /// True when the saved imported character could not be opened at launch, so the
    /// starter wolf is filling in until the streamer picks a character.
    private(set) var savedCharacterFailedToLoad = false
    /// True when an imported character is saved on this Mac, whether or not it is showing.
    private(set) var hasSavedCharacter = false
    /// True while the bundled starter wolf is the character on screen.
    private(set) var usesStarterWolf = false
    /// Drives the one Remove imported character confirmation that the Change character
    /// menu and the Character menu share.
    var isConfirmingCharacterRemoval = false
    /// Apply images waiting for the streamer to agree to remove art that no longer fits.
    private(set) var pendingImageReplacement: ImageReplacement?
    var isConfirmingImageReplacement: Bool {
        get { pendingImageReplacement != nil }
        set { if !newValue { pendingImageReplacement = nil } }
    }
    /// The starter wolf is showing and an imported character is saved to switch back to.
    var canUseImportedCharacter: Bool { usesStarterWolf && hasSavedCharacter }
    private(set) var isStopped = false
    private(set) var isMuted = false
    private var talkOwnsMicrophone = false
    private(set) var isMicrophoneActive = false
    private(set) var isCaptureVisible = false
    private(set) var recentActivity: [String] = []
    private var previewVisible = false

    var reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        didSet {
            if reducesMotion != oldValue { scheduleBlinking() }
        }
    }

    var blinksAutomatically = true {
        didSet {
            guard oldValue != blinksAutomatically else { return }
            preferences.set(blinksAutomatically, forKey: "blinkAutomatically")
            scheduleBlinking()
        }
    }

    var hasBlinkFrames: Bool {
        renderedPoses?.blinking != nil || renderedPoses?.talkingBlinking != nil
    }

    /// Stays steady while the mascot talks. Without a talking blink frame, the talking
    /// pose keeps its eyes open, just like auto-blink.
    var canPreviewBlink: Bool {
        hasBlinkFrames && !isStopped && (previewVisible || isCaptureVisible)
    }

    var usesChromaKey: Bool {
        didSet {
            preferences.set(usesChromaKey, forKey: "usesChromaKey")
            updateCapture()
        }
    }

    var isTalking: Bool { audio.isSpeaking || isMicrophoneActive }

    var canTestOutput: Bool {
        character != nil && !isStopped && !isMuted && !talkOwnsMicrophone &&
            !audio.isPlaying && audio.isSelectedOutputAvailable
    }

    var canControlTestOutput: Bool { audio.isPlaying || canTestOutput }
    var testOutputActionTitle: String { audio.isPlaying ? "Stop test" : "Play sample line" }
    var captureActionTitle: String { isCaptureVisible ? "Hide mascot window" : "Show mascot window" }

    var image: NSImage? {
        renderedPoses?.image(isTalking: isTalking, isBlinking: isBlinking)
    }

    var playbackLabel: String {
        if isStopped { return "Stopped" }
        if !audio.isSelectedOutputAvailable { return "Output unavailable" }
        if isMuted { return "Muted" }
        if audio.isPlaying { return "Playing test sound" }
        if isMicrophoneActive { return "Microphone activity" }
        return "Idle"
    }

    convenience init(preferences: UserDefaults, testSuite: String?) {
        let storage = testSuite.map {
            FileManager.default.temporaryDirectory.appending(path: $0, directoryHint: .isDirectory)
        }
        self.init(preferences: preferences, characterStorage: storage)
    }

    init(
        preferences: UserDefaults = .standard,
        characterStorage: URL?,
        schedule: @escaping BlinkScheduler = { delay, fire in
            Task {
                do { try await Task.sleep(for: delay) } catch { return }
                guard !Task.isCancelled else { return }
                fire()
            }
        },
        blinkInterval: @escaping () -> Duration = { .seconds(Double.random(in: 3.2...5.6)) }
    ) {
        self.preferences = preferences
        self.characterStorage = characterStorage
        self.schedule = schedule
        self.blinkInterval = blinkInterval
        audio = PreviewAudio(preferences: preferences)
        usesChromaKey = preferences.bool(forKey: "usesChromaKey")
        blinksAutomatically = preferences.object(forKey: "blinkAutomatically") as? Bool ?? true
        audio.onSpeakingChange = { [weak self] in self?.updateCapture() }
        audio.onPlaybackChange = { [weak self] playing in
            guard let self else { return }
            isMicrophoneActive = false
            if playing {
                record("Played local test sound")
            } else {
                microphoneMayResumeAt = .now.advanced(by: .milliseconds(400))
            }
            onPlaybackChange?(playing)
            updateCapture()
        }
        capture.onVisibilityChange = { [weak self] visible in
            guard let self else { return }
            let wasRendering = previewVisible || isCaptureVisible
            isCaptureVisible = visible
            if wasRendering != (previewVisible || visible) { scheduleBlinking() }
            record(visible ? "Opened mascot window" : "Closed mascot window")
        }
        displayOptionsObserver = NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .sink { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                }
            }

        if !preferences.bool(forKey: "useSampleCharacter") {
            do {
                character = try CharacterPack.saved(storageRoot: characterStorage)
            } catch {
                importError = error.localizedDescription
                savedCharacterFailedToLoad = true
            }
        }
        if character == nil {
            do {
                character = try CharacterPack.sample()
                usesStarterWolf = true
            } catch {
                importError = importError ?? error.localizedDescription
            }
        }
        hasSavedCharacter = CharacterPack.hasSaved(storageRoot: characterStorage)
        if let character {
            renderedPoses = character.poses
            let outfit = preferences.string(forKey: "outfitID")
            let selected = Set(preferences.stringArray(forKey: "accessoryIDs") ?? [])
            applyLook(outfit: character.outfits.first { $0.id == outfit }?.id,
                      accessories: selected.intersection(character.accessories.map(\.id)),
                      mirrored: preferences.bool(forKey: "mirrorCharacter"))
        }
    }

    deinit { blinkTask?.cancel() }

    func setPreviewVisible(_ visible: Bool) {
        guard previewVisible != visible else { return }
        previewVisible = visible
        if !isCaptureVisible { scheduleBlinking() }
    }

    func setMicrophoneActivity(_ active: Bool) {
        let permitted = !isStopped && !audio.isPlaying && (microphoneMayResumeAt.map { .now >= $0 } ?? true)
        let speaking = active && permitted
        guard speaking != isMicrophoneActive else { return }
        isMicrophoneActive = speaking
        updateCapture()
    }

    func previewBlink() {
        guard canPreviewBlink else { return }
        scheduleBlinking(closedFor: .milliseconds(300))
    }

    func importCharacter(_ result: Result<URL, Error>) {
        importCharacter { try CharacterPack.importFolder(result.get(), storageRoot: characterStorage) }
    }

    /// Replaces the Idle and Speaking art of the saved character. When some saved art no longer
    /// fits, this asks first through `pendingImageReplacement`, and `approved` carries the answer.
    func importCharacterImages(idle: URL, speaking: URL, removing approved: [String] = []) {
        pendingImageReplacement = nil
        let look = (outfit: outfitID, accessories: accessoryIDs, mirrored: isMirrored)
        let pack: CharacterPack
        do {
            pack = try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: characterStorage,
                                                  removing: approved)
        } catch let removal as CharacterPack.RemovalNeedsConfirmation {
            pendingImageReplacement = ImageReplacement(idle: idle, speaking: speaking, removals: removal.removals)
            return
        } catch {
            importError = error.localizedDescription
            return
        }
        show(pack, usesSample: false, event: "Applied character images")
        // Keep the chosen outfit and accessories when they are still part of the character.
        applyLook(outfit: pack.outfits.first { $0.id == look.outfit }?.id,
                  accessories: look.accessories.intersection(pack.accessories.map(\.id)),
                  mirrored: look.mirrored)
    }

    private func importCharacter(_ load: () throws -> CharacterPack) {
        do {
            let pack = try load()
            show(pack, usesSample: false, event: "Imported character")
        } catch {
            importError = error.localizedDescription
        }
    }

    func useSample() {
        do {
            let pack = try CharacterPack.sample()
            show(pack, usesSample: true, event: "Selected starter wolf")
        } catch {
            importError = error.localizedDescription
        }
    }

    /// Switches from the starter wolf back to the saved imported character.
    func useImportedCharacter() {
        let pack: CharacterPack?
        do {
            pack = try CharacterPack.saved(storageRoot: characterStorage)
        } catch {
            importError = error.localizedDescription
            savedCharacterFailedToLoad = usesStarterWolf
            return
        }
        guard let pack else {
            hasSavedCharacter = false
            importError = "Your imported character is no longer on this Mac. Import it again from Change character."
            return
        }
        show(pack, usesSample: false, event: "Selected imported character")
    }

    /// Asks for confirmation before Remove imported character deletes anything.
    func requestImportedCharacterRemoval() {
        guard hasSavedCharacter else { return }
        isConfirmingCharacterRemoval = true
    }

    /// Deletes the saved imported character. When it is on screen, the starter wolf takes its place.
    func removeImportedCharacter() {
        isConfirmingCharacterRemoval = false
        do {
            try CharacterPack.removeSaved(storageRoot: characterStorage)
        } catch {
            importError = error.localizedDescription
            return
        }
        hasSavedCharacter = false
        savedCharacterFailedToLoad = false
        preferences.set(true, forKey: "useSampleCharacter")
        if usesStarterWolf {
            importError = nil
        } else {
            do {
                show(try CharacterPack.sample(), usesSample: true, event: "Selected starter wolf")
            } catch {
                // The starter wolf is missing from this build, so stop showing the deleted art.
                character = nil
                usesStarterWolf = false
                resetLook()
                if isCaptureVisible { capture.hide() }
                scheduleBlinking()
                importError = error.localizedDescription
            }
        }
        record("Removed imported character")
    }

    private func show(_ pack: CharacterPack, usesSample: Bool, event: String) {
        character = pack
        usesStarterWolf = usesSample
        resetLook()
        preferences.set(usesSample, forKey: "useSampleCharacter")
        importError = nil
        savedCharacterFailedToLoad = false
        hasSavedCharacter = CharacterPack.hasSaved(storageRoot: characterStorage)
        scheduleBlinking()
        record(event)
    }

    func selectOutfit(_ id: String?) {
        guard id == nil || character?.outfits.contains(where: { $0.id == id }) == true else { return }
        applyLook(outfit: id, accessories: accessoryIDs, mirrored: isMirrored)
    }

    func setAccessory(_ id: String, enabled: Bool) {
        guard character?.accessories.contains(where: { $0.id == id }) == true else { return }
        var selected = accessoryIDs
        if enabled { selected.insert(id) } else { selected.remove(id) }
        applyLook(outfit: outfitID, accessories: selected, mirrored: isMirrored)
    }

    func setMirrored(_ value: Bool) {
        applyLook(outfit: outfitID, accessories: accessoryIDs, mirrored: value)
    }

    private func applyLook(outfit: String?, accessories: Set<String>, mirrored: Bool) {
        guard let character, outfit != outfitID || accessories != accessoryIDs || mirrored != isMirrored else { return }
        do {
            let next = try character.look(outfitID: outfit, accessories: accessories, mirrored: mirrored)
            let changedOutfit = outfit != outfitID
            renderedPoses = next
            outfitID = outfit
            accessoryIDs = accessories
            isMirrored = mirrored
            saveLook()
            lookError = nil
            if changedOutfit { scheduleBlinking() } else { updateCapture() }
        } catch {
            lookError = error.localizedDescription
        }
    }

    private func resetLook() {
        renderedPoses = character?.poses
        outfitID = nil
        accessoryIDs = []
        isMirrored = false
        lookError = nil
        saveLook()
    }

    private func saveLook() {
        preferences.set(outfitID, forKey: "outfitID")
        preferences.set(accessoryIDs.sorted(), forKey: "accessoryIDs")
        preferences.set(isMirrored, forKey: "mirrorCharacter")
    }

    func toggleTestOutput() {
        if audio.isPlaying {
            audio.stop()
            record("Stopped local test sound")
        } else if canTestOutput {
            audio.playTest()
        }
    }

    func prepareTalk() -> Duration? {
        guard !isStopped, !talkOwnsMicrophone else { return nil }
        talkOwnsMicrophone = true
        audio.stop()
        let now = ContinuousClock.now
        return microphoneMayResumeAt.map { max(.zero, now.duration(to: $0)) } ?? .zero
    }

    func releaseTalk() { talkOwnsMicrophone = false }

    func toggleMute() {
        guard !isStopped else { return }
        isMuted.toggle()
        if isMuted { audio.stop() }
        record(isMuted ? "Muted speech" : "Unmuted speech")
    }

    func emergencyStop() {
        guard !isStopped else { return }
        isStopped = true
        isMuted = true
        isMicrophoneActive = false
        audio.stop()
        onEmergencyStop?()
        if isCaptureVisible { capture.hide() }
        scheduleBlinking()
        record("Emergency stop")
    }

    func resume() {
        guard isStopped else { return }
        isStopped = false
        scheduleBlinking()
        record("Resumed preview")
    }

    func toggleCapture() {
        guard !isStopped else { return }
        if isCaptureVisible {
            capture.hide()
        } else if let image {
            capture.show(image: image, chromaKey: usesChromaKey)
        }
    }

    private func updateCapture() {
        if isCaptureVisible, let image { capture.update(image: image, chromaKey: usesChromaKey) }
    }

    private func scheduleBlinking(closedFor: Duration? = nil) {
        blinkTask?.cancel()
        blinkTask = nil
        blinkRevision += 1
        isBlinking = closedFor != nil
        updateCapture()
        guard previewVisible || isCaptureVisible, hasBlinkFrames, !isStopped else { return }
        guard closedFor != nil || (blinksAutomatically && !reducesMotion) else { return }

        let revision = blinkRevision
        blinkTask = schedule(closedFor ?? blinkInterval()) { [weak self] in
            guard let self, blinkRevision == revision else { return }
            scheduleBlinking(closedFor: closedFor == nil ? .milliseconds(150) : nil)
        }
    }

    private func record(_ event: String) {
        recentActivity.insert(event, at: 0)
        if recentActivity.count > 5 { recentActivity.removeLast() }
    }
}
