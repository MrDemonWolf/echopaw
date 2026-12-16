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

    /// New character art waiting for the streamer's answer, and what it changes in plain words.
    struct ImageReplacement {
        /// A saved character the starter wolf is hiding, so the streamer cannot see what changes.
        enum HiddenCharacter: Equatable {
            /// It opens, so its name, blink frames, outfits and accessories can stay.
            case named(String)
            /// It no longer opens, so new images can only replace it.
            case unreadable
        }

        let idle: URL?
        let speaking: URL?
        let blinking: URL?
        let talkingBlinking: URL?
        /// Saved art that no longer fits the new images.
        let removals: [String]
        /// Set while the starter wolf is on screen. Nil when the saved character itself is showing.
        let hiddenCharacter: HiddenCharacter?

        var title: String {
            switch hiddenCharacter {
            case let .named(name): "Replace the art of \(name)?"
            case .unreadable: "Replace your saved character?"
            case nil: "Remove art that no longer fits?"
            }
        }

        var message: String {
            let removed = removals.formatted(.list(type: .and))
            switch hiddenCharacter {
            case let .named(name):
                // Picked blink frames replace the saved ones, so the message stops promising they stay.
                let picksBlinks = blinking != nil || talkingBlinking != nil
                let kept = if !removals.isEmpty {
                    "Some of its art no longer fits, so EchoPaw will also remove \(removed). Everything else stays."
                } else if picksBlinks {
                    "Everything else stays."
                } else {
                    "Its name, blink frames, outfits and accessories stay."
                }
                let art = picksBlinks ? "matching art" : "Idle and Talking art"
                let images = picksBlinks ? "these images" : "these two images"
                return "The starter wolf is on screen. These images replace the \(art) of \(name), "
                    + "your saved character. \(kept) To start fresh, choose Start new character. "
                    + "That replaces \(name) with just \(images)."
            case .unreadable:
                return "Your saved character could not be opened. These images replace it with a new character."
            case nil:
                return "The new images do not fit everything in your saved character. "
                    + "EchoPaw will remove \(removed). Everything else stays."
            }
        }
    }

    /// One action in Recent activity and when it happened. Entries stay in memory and are never saved.
    struct ActivityEntry: Identifiable, Equatable {
        let id = UUID()
        let event: String
        let date: Date
    }

    /// The parts of a session that a streamer turns on and off, and that Emergency stop turns off.
    enum SessionPart: CaseIterable, Sendable {
        case mascotWindow, listening, speech
    }

    /// What closed the eyes.
    private enum Blink {
        /// Auto-blink. The OBS mascot window always shows it, and the in-app preview pauses it under Reduce Motion.
        case automatic
        /// Preview blink. Both surfaces show it, because the streamer asked for it.
        case manual

        var closedFor: Duration { self == .automatic ? .milliseconds(150) : .milliseconds(300) }
    }

    let audio: PreviewAudio
    /// The Character page's pending picks and folder chooser, shared with the Character menu.
    @ObservationIgnored private(set) lazy var characterImport = CharacterImport(session: self)
    private let capture = MascotWindow()
    #if DEBUG
    /// False for `PreviewFixture` sessions, so Show mascot window does nothing there. The Component Gallery's fixture
    /// components ignore clicks but stay in the accessibility tree, and a VoiceOver press on a fixture's Show mascot
    /// window would otherwise open a second real EchoPaw Mascot panel, one that OBS could list beside the live one.
    @ObservationIgnored var opensMascotWindow = true
    #endif
    /// Draws outfit, accessory and mirror looks off the main actor.
    @ObservationIgnored private let looks: CharacterLookComposer
    private let preferences: UserDefaults
    private let characterStorage: URL?
    private let schedule: BlinkScheduler
    private let blinkInterval: () -> Duration
    private let now: () -> Date

    @ObservationIgnored private var blinkTask: Task<Void, Never>?
    @ObservationIgnored private var blinkRevision: UInt64 = 0
    @ObservationIgnored private var displayOptionsObserver: AnyCancellable?
    @ObservationIgnored private var microphoneMayResumeAt: ContinuousClock.Instant?
    @ObservationIgnored var onEmergencyStop: (() -> Void)?
    @ObservationIgnored var onPlaybackChange: ((Bool) -> Void)?

    /// Set while the eyes are closed, and why.
    private var closedBlink: Blink?
    var isBlinking: Bool { closedBlink != nil }
    private(set) var character: CharacterPack?
    private var renderedPoses: CharacterPoses?
    /// The look `renderedPoses` shows. The picks below change at once, and this follows once the look is drawn.
    private var shownLook = CharacterLook.base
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
    /// Apply images waiting for the streamer to agree, either to remove art that no longer fits
    /// or to change a saved character the starter wolf is hiding.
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
    /// The last five actions, newest first.
    private(set) var activityLog: [ActivityEntry] = []
    /// The names in `activityLog`, for checks that do not need the time.
    var recentActivity: [String] { activityLog.map(\.event) }
    /// What Resume left off, in display order, so Dashboard and Character can list it. A part leaves once the
    /// streamer turns it back on, and Dismiss clears the rest. Nothing here turns anything on (design review round 2,
    /// B2). Listening is listed every time, because the microphone belongs to the app, and leaves only once mouth
    /// movement is listening, not for a Talk turn.
    private(set) var stillOffAfterResume: [SessionPart] = []
    /// Every part Resume listed, in display order. The still-off row keeps a place for each until Dismiss or until
    /// all are back on, so a button never slides under the pointer when the part before it turns on.
    private(set) var stillOffSlots: [SessionPart] = []
    /// Each in-app preview of the character on screen: the Dashboard, Character and Microphone stages, the Quick Start
    /// step and the Component Gallery. Blinking and Preview blink follow these rather than the workspace window, so a
    /// page with no character never offers Preview blink and the Quick Start preview blinks with the workspace closed
    /// (design review round 2, B20).
    private var previewSurfaces: Set<UUID> = []
    /// True while at least one preview surface shows the character.
    private var previewVisible: Bool { !previewSurfaces.isEmpty }
    /// How many preview surfaces show the character now.
    var visiblePreviewSurfaces: Int { previewSurfaces.count }

    var reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        didSet {
            // Reduce Motion pauses automatic blinks in the in-app preview alone, so the timer only
            // changes while the preview shows the character without the OBS mascot window.
            if reducesMotion != oldValue, previewVisible, !isCaptureVisible { scheduleBlinking() }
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

    /// Stays steady while the character talks. Without a talking blink frame, the talking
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
    /// The one Resume title: the stopped banner, the Quick Start fix and the Session and menu bar items all use it.
    /// One word reads the same in sentence case and Title Case (owner call C14, 2026-12-16).
    static let resumeTitle = "Resume"
    /// Names what is off, not a rehearsal: the local character is ready for a real stream, and live arming gates only
    /// Twitch chat and AI replies (owner call C15, 2026-12-16).
    static let modeLabel = "Twitch chat and AI replies are off"
    /// The stopped banner heading. The menu bar item says the same state after the app name.
    static let stoppedTitle = "EchoPaw is stopped"
    static let stoppedMenuBarLabel = "EchoPaw, stopped"

    var testOutputActionTitle: String { audio.isPlaying ? "Stop sample line" : "Play sample line" }
    static let showWindowTitle = "Show mascot window"
    static let hideWindowTitle = "Hide mascot window"
    var captureActionTitle: String { isCaptureVisible ? Self.hideWindowTitle : Self.showWindowTitle }

    /// The pose the in-app preview shows. Reduce Motion keeps its eyes open through automatic blinks,
    /// while Preview blink still closes them.
    var image: NSImage? {
        renderedPoses?.image(isTalking: isTalking,
                             isBlinking: closedBlink == .manual || (closedBlink == .automatic && !reducesMotion))
    }

    /// The pose the OBS mascot window shows. It is broadcast content, not interface, so it blinks whenever
    /// Auto-blink is on, whatever Reduce Motion is set to on the streamer's Mac.
    var captureImage: NSImage? {
        renderedPoses?.image(isTalking: isTalking, isBlinking: isBlinking)
    }

    var playbackLabel: String {
        Self.playbackLabel(isStopped: isStopped, outputAvailable: audio.isSelectedOutputAvailable, isMuted: isMuted,
                           isPlaying: audio.isPlaying, mouthMoving: isMicrophoneActive)
    }

    static func playbackLabel(isStopped: Bool, outputAvailable: Bool, isMuted: Bool, isPlaying: Bool,
                              mouthMoving: Bool) -> String {
        if isStopped { return "Stopped" }
        if !outputAvailable { return PreviewAudio.notConnectedStatus }
        if isMuted { return "Muted" }
        if isPlaying { return "Playing sample line" }
        // The one feature name the Microphone page uses (design review round 2, C11).
        if mouthMoving { return MicrophonePreferences.featureName }
        return "Idle"
    }

    /// Every text `playbackLabel` can give, so the Dashboard control row can keep room for the longest one.
    static let playbackLabels = ["Stopped", PreviewAudio.notConnectedStatus, "Muted", "Playing sample line",
                                 MicrophonePreferences.featureName, "Idle"]

    /// True when `playbackLabel` gives the reason the sample line cannot play: Stopped, Output not connected or Muted.
    var playbackIsBlocked: Bool { isStopped || !audio.isSelectedOutputAvailable || isMuted }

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
        blinkInterval: @escaping () -> Duration = { .seconds(Double.random(in: 3.2...5.6)) },
        now: @escaping () -> Date = Date.init,
        drawLook: @escaping CharacterLookComposer.Draw = { try $0.draw() }
    ) {
        self.preferences = preferences
        self.characterStorage = characterStorage
        self.schedule = schedule
        self.blinkInterval = blinkInterval
        self.now = now
        looks = CharacterLookComposer(draw: drawLook)
        audio = PreviewAudio(preferences: preferences)
        usesChromaKey = preferences.bool(forKey: "usesChromaKey")
        blinksAutomatically = preferences.object(forKey: "blinkAutomatically") as? Bool ?? true
        audio.onSpeakingChange = { [weak self] in self?.updateCapture() }
        audio.onPlaybackChange = { [weak self] playing in
            guard let self else { return }
            isMicrophoneActive = false
            if playing {
                record("Played sample line")
            } else {
                microphoneMayResumeAt = .now.advanced(by: .milliseconds(400))
            }
            onPlaybackChange?(playing)
            updateCapture()
        }
        capture.onVisibilityChange = { [weak self] visible in
            guard let self else { return }
            updateBlinkSurfaces { isCaptureVisible = visible }
            if visible { markBackOn(.mascotWindow) }
            record(visible ? "Opened mascot window" : "Closed mascot window")
        }
        capture.onChromaKeyToggle = { [weak self] in self?.usesChromaKey.toggle() }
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
            // Drawn before the first frame, so the preview and a mascot window shown at once never flash the base look.
            applyLook(outfit: character.outfits.first { $0.id == outfit }?.id,
                      accessories: selected.intersection(character.accessories.map(\.id)),
                      mirrored: preferences.bool(forKey: "mirrorCharacter"), waits: true)
        }
    }

    deinit { blinkTask?.cancel() }

    /// Notes a preview surface appearing or going away. Each surface passes its own ID, so a surface reported twice
    /// still counts once, and blinking restarts only when the first surface appears or the last one goes.
    func setPreviewSurface(_ id: UUID, visible: Bool) {
        guard previewSurfaces.contains(id) != visible else { return }
        updateBlinkSurfaces {
            if visible { previewSurfaces.insert(id) } else { previewSurfaces.remove(id) }
        }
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
        scheduleBlinking(closing: .manual)
    }

    func importCharacter(_ result: Result<URL, Error>) {
        importCharacter(event: "Imported character") {
            try CharacterPack.importFolder(result.get(), storageRoot: characterStorage)
        }
    }

    /// Replaces the picked art of the saved character. Blink images alone go onto the imported
    /// character on screen, and `applyImagesBlocker` says why other picks cannot apply. This asks
    /// first through `pendingImageReplacement` when some saved art no longer fits, and always while
    /// the starter wolf hides the saved character, since the streamer cannot see what would change.
    func importCharacterImages(idle: URL?, speaking: URL?, blinking: URL? = nil, talkingBlinking: URL? = nil) {
        replaceImages(idle: idle, speaking: speaking, blinking: blinking, talkingBlinking: talkingBlinking,
                      approved: nil)
    }

    /// Applies images after the streamer agrees to what `pendingImageReplacement` described.
    func applyImageReplacement(_ approved: ImageReplacement) {
        replaceImages(idle: approved.idle, speaking: approved.speaking, blinking: approved.blinking,
                      talkingBlinking: approved.talkingBlinking, approved: approved)
    }

    /// Why Apply images cannot use these picks yet, or nil when it can.
    func applyImagesBlocker(idle: Bool, speaking: Bool, blinks: Bool) -> String? {
        if idle != speaking { return "Choose Idle and Talking together." }
        if idle { return nil }
        if !blinks { return PackError.baseImagesNeeded.localizedDescription }
        if !usesStarterWolf, hasSavedCharacter, character != nil { return nil }
        if canUseImportedCharacter, !savedCharacterFailedToLoad {
            return "Switch to your imported character to add only blink images, or choose Idle and Talking too."
        }
        return "The starter wolf is built in. Choose Idle and Talking too to make your own character."
    }

    /// Starts a new character from just the picked images. This replaces the saved character, so
    /// only the confirmation that says so calls it. It needs Idle and Talking.
    func startCharacter(from approved: ImageReplacement) {
        pendingImageReplacement = nil
        guard let idle = approved.idle, let speaking = approved.speaking else {
            importError = PackError.baseImagesNeeded.localizedDescription
            return
        }
        importCharacter(event: "Started a new character") {
            try CharacterPack.startCharacter(idle: idle, speaking: speaking, blinking: approved.blinking,
                                             talkingBlinking: approved.talkingBlinking, storageRoot: characterStorage)
        }
    }

    private func replaceImages(idle: URL?, speaking: URL?, blinking: URL?, talkingBlinking: URL?,
                               approved: ImageReplacement?) {
        pendingImageReplacement = nil
        if let reason = applyImagesBlocker(idle: idle != nil, speaking: speaking != nil,
                                           blinks: blinking != nil || talkingBlinking != nil) {
            importError = reason
            return
        }
        let hidesSavedCharacter = usesStarterWolf && hasSavedCharacter
        let look = (outfit: outfitID, accessories: accessoryIDs, mirrored: isMirrored)
        let pack: CharacterPack
        do {
            pack = try CharacterPack.importImages(
                idle: idle, speaking: speaking, blinking: blinking, talkingBlinking: talkingBlinking,
                storageRoot: characterStorage,
                removing: approved?.removals ?? [],
                askingFirst: hidesSavedCharacter && approved?.hiddenCharacter == nil
            )
        } catch let confirmation as CharacterPack.ReplacementNeedsConfirmation {
            let hidden: ImageReplacement.HiddenCharacter? = if !hidesSavedCharacter {
                nil
            } else if let name = confirmation.savedName {
                .named(name)
            } else {
                .unreadable
            }
            // An earlier failure no longer applies to these images, but a saved character that
            // failed at launch stays reported until the streamer picks a character.
            importError = savedCharacterFailedToLoad ? PackError.savedUnavailable.localizedDescription : nil
            pendingImageReplacement = ImageReplacement(idle: idle, speaking: speaking, blinking: blinking,
                                                       talkingBlinking: talkingBlinking,
                                                       removals: confirmation.removals, hiddenCharacter: hidden)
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

    private func importCharacter(event: String, _ load: () throws -> CharacterPack) {
        do {
            let pack = try load()
            show(pack, usesSample: false, event: event)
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

    /// Takes the picks at once, so a toggle never snaps back, and shows the look once it is drawn. Drawing runs off the
    /// main actor, and a newer pick drops a look still drawing (design review round 2, B20).
    private func applyLook(outfit: String?, accessories: Set<String>, mirrored: Bool, waits: Bool = false) {
        guard let character, outfit != outfitID || accessories != accessoryIDs || mirrored != isMirrored else { return }
        let look = CharacterLook(outfitID: outfit, accessoryIDs: accessories, mirrored: mirrored)
        outfitID = outfit
        accessoryIDs = accessories
        isMirrored = mirrored
        looks.request(look, of: character, waits: waits) { [weak self] result in self?.showLook(look, result) }
    }

    /// Only the newest pick arrives here, so the picks already match `look`.
    private func showLook(_ look: CharacterLook, _ result: Result<CharacterPoses, any Error>) {
        switch result {
        case let .success(poses):
            let changedOutfit = look.outfitID != shownLook.outfitID
            renderedPoses = poses
            shownLook = look
            saveLook()
            lookError = nil
            if changedOutfit { scheduleBlinking() } else { updateCapture() }
        case let .failure(error):
            // The picks go back to the look on screen.
            outfitID = shownLook.outfitID
            accessoryIDs = shownLook.accessoryIDs
            isMirrored = shownLook.mirrored
            lookError = error.localizedDescription
        }
    }

    /// Waits until no look is drawing. Tests use it, and the app never waits.
    func waitForLook() async {
        await looks.settle()
    }

    private func resetLook() {
        looks.reset()
        renderedPoses = character?.poses
        shownLook = .base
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
            record("Stopped sample line")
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
        if isMuted { audio.stop() } else { markBackOn(.speech) }
        record(isMuted ? "Muted speech" : "Unmuted speech")
    }

    func emergencyStop() {
        guard !isStopped else { return }
        isStopped = true
        stillOffAfterResume = []
        stillOffSlots = []
        isMuted = true
        isMicrophoneActive = false
        audio.stop()
        onEmergencyStop?()
        if isCaptureVisible { capture.hide() }
        scheduleBlinking()
        record("Emergency stop pressed")
    }

    func resume() {
        guard isStopped else { return }
        isStopped = false
        // A stop turns off the mascot window, listening and speech, and Resume brings none of them back.
        stillOffSlots = SessionPart.allCases
        stillOffAfterResume = stillOffSlots
        scheduleBlinking()
        record("Resumed")
    }

    /// Takes a part off the still-off list once the streamer turns it back on. Turning it off again does not bring it
    /// back, because that was the streamer's choice.
    func markBackOn(_ part: SessionPart) {
        stillOffAfterResume.removeAll { $0 == part }
        if stillOffAfterResume.isEmpty { stillOffSlots = [] }
    }

    /// Hides the still-off list. It turns nothing on.
    func dismissStillOff() {
        stillOffAfterResume = []
        stillOffSlots = []
    }

    func toggleCapture() {
        guard !isStopped else { return }
        if isCaptureVisible {
            capture.hide()
        } else if let captureImage {
            #if DEBUG
            guard opensMascotWindow else { return }
            #endif
            capture.show(image: captureImage, chromaKey: usesChromaKey)
        }
    }

    private func updateCapture() {
        if isCaptureVisible, let captureImage { capture.update(image: captureImage, chromaKey: usesChromaKey) }
    }

    /// Whether a surface shows automatic blinks. The OBS mascot window follows only the Auto-blink switch,
    /// and Reduce Motion pauses them in the in-app preview.
    private var showsAutomaticBlinks: Bool { isCaptureVisible || (previewVisible && !reducesMotion) }

    /// Restarts blinking only when a change alters where the character or its automatic blinks show, so
    /// reopening a view or moving the character between surfaces keeps a blink in progress.
    private func updateBlinkSurfaces(_ change: () -> Void) {
        let before = (previewVisible || isCaptureVisible, showsAutomaticBlinks)
        change()
        if (previewVisible || isCaptureVisible, showsAutomaticBlinks) != before { scheduleBlinking() }
    }

    private func scheduleBlinking(closing blink: Blink? = nil) {
        blinkTask?.cancel()
        blinkTask = nil
        blinkRevision += 1
        closedBlink = blink
        updateCapture()
        guard previewVisible || isCaptureVisible, hasBlinkFrames, !isStopped else { return }
        guard blink != nil || (blinksAutomatically && showsAutomaticBlinks) else { return }

        let revision = blinkRevision
        blinkTask = schedule(blink?.closedFor ?? blinkInterval()) { [weak self] in
            guard let self, blinkRevision == revision else { return }
            scheduleBlinking(closing: blink == nil ? .automatic : nil)
        }
    }

    private func record(_ event: String) {
        activityLog.insert(ActivityEntry(event: event, date: now()), at: 0)
        if activityLog.count > 5 { activityLog.removeLast() }
    }
}
