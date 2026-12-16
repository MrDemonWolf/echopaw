//
//  LocalMicrophone.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AVFoundation
import Observation
import Speech
import os

@MainActor @Observable
final class LocalMicrophone {
    enum State: String { case off = "Off", starting = "Starting…", listening = "Listening locally" }

    /// The preference keys the microphone and the Microphone page share. Reset clears them with the rest.
    enum Keys {
        static let input = "micInput"
        /// The picked input's display name, saved with its ID so a missing input can still be named.
        static let inputName = "micInputName"
        static let followsVoice = "micFollowsVoice"
        static let opensAt = "micOpensAt"
    }

    private(set) var state = State.off
    private(set) var message: MicrophoneMessage?
    private(set) var inputs: [MicrophoneInput] = []
    /// False until microphone access allows EchoPaw to list inputs, so a saved input cannot be called missing yet.
    private(set) var canListInputs = false
    private(set) var permissions = TalkPermissions.unknown
    var hasTalkAccess: Bool { permissions.allowsTalk }
    private(set) var requestingTalkAccess = false
    private(set) var isTalkActive = false
    private(set) var rehearsalTranscript: String?
    /// The latest coarse input level while listening moves the mouth, or nil while that is off. It stays on this Mac
    /// and is never logged.
    private(set) var inputLevel: MicrophoneLevel?
    /// The input's unique ID, or empty for System Default.
    private(set) var selectedInput: String
    private(set) var selectedInputName: String?
    /// The level in decibels above which the mouth opens. The Sensitivity slider sets it, also while listening.
    private(set) var opensAt: Double
    @ObservationIgnored private var latestWords = ""
    private var generation = UUID()
    private let worker: any MicrophoneCapture
    private var runAllowed: OSAllocatedUnfairLock<Bool>?
    @ObservationIgnored private var startup: Task<Void, Never>?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    @ObservationIgnored private var discardTranscript: Task<Void, Never>?
    private var onTalkEnd: (() -> Void)?
    /// Called each time listening that moves the mouth is ready, from any Start listening control, including the menu
    /// bar item with the workspace closed. A Talk turn never calls it, so the still-off list keeps offering Start
    /// listening after one.
    @ObservationIgnored var onMouthListening: (() -> Void)?
    private let authorize: () async -> Bool
    private let authorizeSpeech: () async -> Bool
    private let readPermissions: () -> TalkPermissions
    private let discoverInputs: @Sendable () async -> [MicrophoneInput]
    /// The input listing in flight. Only the latest one publishes, and tests wait on it.
    @ObservationIgnored private(set) var inputDiscovery: Task<Void, Never>?
    private let preferences: UserDefaults
    private let sleep: (Duration) async throws -> Void
    private let activity: (Bool) -> Void

    init(authorize: @escaping () async -> Bool = { await AVCaptureDevice.requestAccess(for: .audio) },
         authorizeSpeech: @escaping () async -> Bool = {
             await withCheckedContinuation { continuation in
                 SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
             }
         },
         permissions: @escaping () -> TalkPermissions = TalkPermissions.current,
         discoverInputs: @escaping @Sendable () async -> [MicrophoneInput] = { await MicrophoneInput.discover() },
         preferences: UserDefaults = .standard,
         worker: (any MicrophoneCapture)? = nil,
         sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         activity: @escaping (Bool) -> Void) {
        self.authorize = authorize
        self.authorizeSpeech = authorizeSpeech
        readPermissions = permissions
        self.discoverInputs = discoverInputs
        self.preferences = preferences
        self.worker = worker ?? InputWorker()
        self.sleep = sleep
        self.activity = activity
        selectedInput = preferences.string(forKey: Keys.input) ?? ""
        selectedInputName = preferences.string(forKey: Keys.inputName)
        opensAt = VoiceGate.clamped(preferences.object(forKey: Keys.opensAt) as? Double ?? VoiceGate.defaultOpensAt)
        self.worker.setOpensAt(opensAt)
    }

    /// Rereads both permissions, and lists inputs once microphone access allows it. Reading never prompts. The list
    /// comes from a background thread a moment later, and until then the picker keeps its last list.
    func refreshInputs() {
        permissions = readPermissions()
        inputDiscovery?.cancel()
        inputDiscovery = nil
        guard permissions.microphone == .allowed else {
            canListInputs = false
            return
        }
        let discover = discoverInputs
        inputDiscovery = Task { [weak self] in
            let found = await discover()
            // A newer refresh, or access turned off meanwhile, makes this list stale.
            guard !Task.isCancelled, let self else { return }
            inputs = found
            canListInputs = true
            // Keep the saved name current, so it still matches the input if it goes missing later.
            if let picked = found.first(where: { $0.id == selectedInput }), picked.name != selectedInputName {
                rememberName(picked.name)
            }
        }
    }

    /// Saves a new mouth threshold in whole decibels, clamped to the slider's range, and hands it to a running
    /// capture.
    func setOpensAt(_ decibels: Double) {
        let clamped = VoiceGate.clamped(decibels.rounded())
        guard clamped != opensAt else { return }
        opensAt = clamped
        preferences.set(clamped, forKey: Keys.opensAt)
        worker.setOpensAt(clamped)
    }

    /// Saves the picked input with its display name. Picking the missing entry again keeps the name it had.
    func selectInput(_ id: String) {
        selectedInput = id
        preferences.set(id, forKey: Keys.input)
        if id.isEmpty {
            rememberName(nil)
        } else if let picked = inputs.first(where: { $0.id == id }) {
            rememberName(picked.name)
        }
    }

    /// The picker entry for a saved input that is not in the list. It says not connected only once the list is real.
    var missingInputTitle: String? {
        guard !selectedInput.isEmpty, !inputs.contains(where: { $0.id == selectedInput }) else { return nil }
        let name = selectedInputName ?? "Saved input"
        return canListInputs ? "\(name) (not connected)" : name
    }

    private func rememberName(_ name: String?) {
        selectedInputName = name
        preferences.set(name, forKey: Keys.inputName)
    }

    private func inputName(for id: String) -> String? {
        guard !id.isEmpty else { return nil }
        return inputs.first { $0.id == id }?.name ?? (id == selectedInput ? selectedInputName : nil)
    }

    func start(deviceID: String, followsVoice: Bool, phrase: String?) {
        guard state == .off, !requestingTalkAccess, followsVoice || phrase != nil else { return }
        launch(deviceID: deviceID, mode: phrase.map(MicrophoneMode.wake) ?? .activity,
               followsVoice: followsVoice)
    }

    /// The one rule for Start listening on Microphone, the Dashboard, the still-off row and the menus: the mouth switch
    /// is on, the preview is not stopped, Talk is neither running nor asking for access, and macOS has not denied the
    /// microphone. Listening still starts off at launch.
    func canStartListening(followsVoice: Bool, isStopped: Bool) -> Bool {
        state == .off && followsVoice && !isStopped && !isTalkActive && !requestingTalkAccess
            && permissions.microphone != .denied
    }

    /// Starts mouth movement on the saved input. Every Start listening control calls this after its own press.
    func startListening(followsVoice: Bool) {
        start(deviceID: selectedInput, followsVoice: followsVoice, phrase: nil)
    }

    /// Asks for microphone access, then speech recognition. A denial leaves no message: the Talk access row reads
    /// the new status and names the Privacy & Security pane to change.
    func requestTalkAccess() async {
        guard state == .off, !requestingTalkAccess else { return }
        requestingTalkAccess = true
        let turn = generation
        defer { requestingTalkAccess = false }

        let micAllowed = await authorize()
        guard generation == turn else { return }
        if micAllowed { _ = await authorizeSpeech() }
        guard generation == turn else { return }
        message = nil
        refreshInputs()
    }

    @discardableResult
    func beginTalk(deviceID: String, preparePlayback: () -> Duration?, onEnd: @escaping () -> Void) -> UUID? {
        guard state == .off, !requestingTalkAccess, let drain = preparePlayback() else { return nil }
        isTalkActive = true
        onTalkEnd = onEnd
        launch(deviceID: deviceID, mode: .talk, followsVoice: false, drain: drain)
        let turn = generation
        deadline = Task { [weak self, sleep] in
            do { try await sleep(.seconds(8)) } catch { return }
            guard !Task.isCancelled, self?.generation == turn else { return }
            // A lost release must close capture and discard the turn.
            self?.finish(turn, .talkTimedOut)
        }
        return turn
    }

    func endTalk(_ turn: UUID? = nil) {
        guard isTalkActive, turn == nil || turn == generation else { return }
        let heard = latestWords
        let wasListening = state == .listening
        stop()
        guard wasListening else { return }
        guard !heard.isEmpty else {
            message = .noWordsRecognized
            return
        }
        rehearsalTranscript = heard
        let publishedTurn = generation
        discardTranscript = Task { [weak self, sleep] in
            do { try await sleep(.seconds(5)) } catch { return }
            guard !Task.isCancelled, self?.generation == publishedTurn else { return }
            self?.rehearsalTranscript = nil
        }
    }

    func cancelTalk() {
        if isTalkActive || rehearsalTranscript != nil { stop() }
    }

    private func launch(deviceID: String, mode: MicrophoneMode, followsVoice: Bool, drain: Duration = .zero) {
        state = .starting
        message = nil
        clearTranscript()
        let turn = UUID()
        generation = turn
        let allowed = OSAllocatedUnfairLock(initialState: true)
        runAllowed = allowed
        let feature: MicrophoneMessage.Feature = mode.isTalk ? .talk : .mouthMovement
        let name = inputName(for: deviceID)
        startup = Task { [weak self] in
            guard let self, generation == turn else { return }
            if drain > .zero {
                do { try await sleep(drain) } catch { return }
                guard generation == turn else { return }
            }
            guard await authorize() else {
                refreshInputs()
                finish(turn, .accessOff(.microphone, for: feature))
                return
            }
            guard generation == turn else { return }
            refreshInputs()
            if mode.requiresSpeech {
                let permission = await authorizeSpeech()
                guard generation == turn else { return }
                guard permission else {
                    refreshInputs()
                    finish(turn, .accessOff(.speechRecognition, for: feature))
                    return
                }
            }
            worker.start(id: deviceID, mode: mode, allowed: allowed) { [weak self] event in
                DispatchQueue.main.async { [weak self] in
                    guard let self, generation == turn else { return }
                    switch event {
                    case .ready:
                        state = .listening
                        // Talk launches with followsVoice false, so only mouth movement counts.
                        if followsVoice { onMouthListening?() }
                    case .activity(let active): if followsVoice { activity(active) }
                    case .level(let level): if followsVoice { inputLevel = level }
                    case .keyword: message = .wakePhraseHeard
                    case .transcript(let words, let isFinal):
                        latestWords = words
                        if isFinal { endTalk(turn) }
                    case .inputUnavailable: finish(turn, .inputNotConnected(named: name, for: feature))
                    case .failed(let reason): finish(turn, .failure(reason, for: feature))
                    }
                }
            }
        }
    }

    func stop() {
        generation = UUID()
        startup?.cancel()
        startup = nil
        runAllowed?.withLock { $0 = false }
        runAllowed = nil
        deadline?.cancel()
        deadline = nil
        clearTranscript()
        state = .off
        message = nil
        inputLevel = nil
        activity(false)
        worker.stop()
        isTalkActive = false
        let onEnd = onTalkEnd
        onTalkEnd = nil
        onEnd?()
    }

    func setPlaying(_ playing: Bool) { worker.setPlaying(playing) }

    private func finish(_ turn: UUID, _ reason: MicrophoneMessage) {
        guard generation == turn else { return }
        stop()
        message = reason
    }

    private func clearTranscript() {
        discardTranscript?.cancel()
        discardTranscript = nil
        rehearsalTranscript = nil
        latestWords = ""
    }
}

enum MicrophoneMode: Sendable {
    case activity, wake(String), talk

    var requiresSpeech: Bool {
        if case .activity = self { return false }
        return true
    }

    var isTalk: Bool {
        if case .talk = self { return true }
        return false
    }
}

enum MicrophoneEvent: Sendable {
    case ready, activity(Bool), keyword, transcript(String, isFinal: Bool), failed(String)
    /// A coarse meter reading while listening moves the mouth.
    case level(MicrophoneLevel)
    /// The input is missing or was unplugged, so the microphone can name it.
    case inputUnavailable
}

protocol MicrophoneCapture: Sendable {
    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void)
    func stop()
    func setPlaying(_ value: Bool)
    /// Moves the mouth threshold, also while capture runs.
    func setOpensAt(_ decibels: Double)
}

extension MicrophoneCapture {
    /// Test doubles that never gate levels can ignore the threshold.
    func setOpensAt(_ decibels: Double) {}
}

// Session setup stays on sessionQueue. sampleQueue only retains a buffer and hops it onward,
// and MicrophoneSampleGate bounds how many buffers wait there.
private final class InputWorker: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, MicrophoneCapture, @unchecked Sendable {
    /// CMSampleBuffer is not Sendable. The sample queue retains it here, and only sessionQueue reads it.
    private struct ForwardedSample: @unchecked Sendable {
        let buffer: CMSampleBuffer
        let peak: Float
        let token: UUID
    }

    private let sessionQueue = DispatchQueue(label: "dev.echopaw.local-input.session")
    private let sampleQueue = DispatchQueue(label: "dev.echopaw.local-input.samples")
    private let sampleGate = OSAllocatedUnfairLock(initialState: MicrophoneSampleGate())
    private var capture: AVCaptureSession?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var observers: [NSObjectProtocol] = []
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var notify: (@Sendable (MicrophoneEvent) -> Void)?
    private var allowed: OSAllocatedUnfairLock<Bool>?
    private var gate = VoiceGate()
    private var meter = MicrophoneLevelReporter()
    private var reportsLevels = false
    private var suppressUntil = ContinuousClock.now
    private var playing = false
    private var token = UUID()
    private var lastMatchEnd = -1
    private var lastHeard = ContinuousClock.now

    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {
        sessionQueue.async { [self] in
            tearDown()
            guard allowed.withLock({ $0 }) else { return }
            self.allowed = allowed
            self.notify = notify
            reportsLevels = !mode.requiresSpeech
            guard let device = id.isEmpty ? AVCaptureDevice.default(for: .audio) : AVCaptureDevice(uniqueID: id),
                  device.isConnected else {
                lose()
                return
            }
            let session = AVCaptureSession()
            let output = AVCaptureAudioDataOutput()
            guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                fail(Self.couldNotStart)
                return
            }
            session.addInput(input)
            guard session.canAddOutput(output) else { fail(Self.couldNotStart); return }
            session.addOutput(output)
            output.setSampleBufferDelegate(self, queue: sampleQueue)
            audioOutput = output
            capture = session
            if mode.requiresSpeech, !startRecognition(mode) { return }
            let run = token
            for (name, object) in [(AVCaptureSession.runtimeErrorNotification, session as AnyObject),
                                   (AVCaptureDevice.wasDisconnectedNotification, device as AnyObject)] {
                let unplugged = name == AVCaptureDevice.wasDisconnectedNotification
                let observer = NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
                    self?.sessionQueue.async { [weak self] in
                        guard let self, token == run else { return }
                        if unplugged {
                            lose()
                        } else {
                            fail("Microphone capture was interrupted. Check the input and try again.")
                        }
                    }
                }
                observers.append(observer)
            }
            guard allowed.withLock({ $0 }) else { tearDown(); return }
            setSampleAcceptance(true)
            session.startRunning()
            guard allowed.withLock({ $0 }) else { tearDown(); return }
            if session.isRunning { notify(.ready) } else { fail("Microphone capture could not start.") }
        }
    }

    private func startRecognition(_ mode: MicrophoneMode) -> Bool {
        guard let recognizer = SFSpeechRecognizer(), recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            fail(speechRecognitionUnavailable(mode))
            return false
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        self.request = request
        let run = token
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let transcription = result?.bestTranscription
            let isFinal = result?.isFinal == true
            let hasError = error != nil
            let segments: [String]
            let words: String
            switch mode {
            case .wake:
                segments = transcription?.segments.map(\.substring) ?? []
                words = ""
            case .talk, .activity:
                segments = []
                words = transcription.map { String($0.formattedString.prefix(1_000)) } ?? ""
            }
            self?.sessionQueue.async { [weak self] in
                guard let self, token == run, allowed?.withLock({ $0 }) == true else { return }
                switch mode {
                case .talk:
                    if hasError {
                        fail("Local transcription ended. Try another Talk rehearsal.")
                    } else if TalkTranscript.shouldPublish(isFinal: isFinal, playing: playing, now: .now,
                                                           suppressUntil: suppressUntil) {
                        notify?(.transcript(words, isFinal: isFinal))
                    }
                case .wake(let phrase):
                    if !playing, ContinuousClock.now >= suppressUntil {
                        matchWakePhrase(phrase, in: segments)
                    }
                    if isFinal || hasError { fail("Local keyword listening ended. Start listening again when ready.") }
                case .activity:
                    break
                }
            }
        }
        return true
    }

    private func speechRecognitionUnavailable(_ mode: MicrophoneMode) -> String {
        switch mode {
        case .talk:
            "On-device speech recognition is unavailable for this language. Talk cannot start."
        case .wake, .activity:
            "On-device speech recognition is unavailable for this language."
        }
    }

    /// One message for an input that is there but will not open (design review round 2, A16, 2026-12-16).
    private static let couldNotStart = "This microphone could not start. Reconnect it or choose another input."

    func setPlaying(_ value: Bool) {
        let tail = ContinuousClock.now.advanced(by: .milliseconds(400))
        sessionQueue.async { [self] in
            playing = value
            suppressUntil = tail
            if gate.close() { notify?(.activity(false)) }
        }
    }

    func setOpensAt(_ decibels: Double) {
        sessionQueue.async { [self] in gate.opensAt = decibels }
    }

    func stop() { sessionQueue.async { [self] in tearDown() } }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard output is AVCaptureAudioDataOutput else { return }
        guard let generation = sampleGate.withLock({ $0.admit() }) else { return }
        let sample = ForwardedSample(
            buffer: sampleBuffer,
            peak: connection.audioChannels.map(\.averagePowerLevel).max() ?? -160,
            token: generation
        )
        sessionQueue.async { [self] in
            // Free the sample's slot first, so a run that is playing or suppressed keeps admitting.
            guard sampleGate.withLock({ $0.take(sample.token) }) else { return }
            guard self.token == sample.token, allowed?.withLock({ $0 }) == true else { return }
            let level = MicrophoneLevel(decibels: Double(sample.peak))
            // The meter shows what the input hears, also while the sample line plays. Only the mouth waits.
            if reportsLevels, let reading = meter.report(level, at: .now) { notify?(.level(reading)) }
            guard !playing, ContinuousClock.now >= suppressUntil else { return }
            if let active = gate.update(level) { notify?(.activity(active)) }
            request?.appendAudioSampleBuffer(sample.buffer)
        }
    }

    private func matchWakePhrase(_ phrase: String, in words: [String]) {
        guard let end = WakePhrase.lastMatch(in: words, phrase: phrase), end > lastMatchEnd else { return }
        lastMatchEnd = end
        guard ContinuousClock.now >= lastHeard else { return }
        lastHeard = .now.advanced(by: .seconds(3))
        notify?(.keyword)
    }

    private func fail(_ reason: String) {
        notify?(.failed(reason))
        tearDown()
    }

    /// The input is missing or unplugged. The microphone words the message, because it knows the input's name.
    private func lose() {
        notify?(.inputUnavailable)
        tearDown()
    }

    private func tearDown() {
        token = UUID()
        setSampleAcceptance(false)
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        recognition?.cancel()
        recognition = nil
        request?.endAudio()
        request = nil
        audioOutput?.setSampleBufferDelegate(nil, queue: nil)
        audioOutput = nil
        capture?.stopRunning()
        capture = nil
        notify = nil
        allowed = nil
        lastMatchEnd = -1
        lastHeard = .now
        _ = gate.close()
        meter.reset()
        reportsLevels = false
    }

    /// `token` is only changed on sessionQueue. The gate publishes that value to the sample queue.
    private func setSampleAcceptance(_ accepting: Bool) {
        let token = self.token
        sampleGate.withLock { gate in
            if accepting { gate.open(token) } else { gate.close() }
        }
    }
}

/// Decides which capture buffers reach sessionQueue. AVFoundation drops late samples only while
/// they are processed on the delegate queue (see `setSampleBufferDelegate(_:queue:)`), so this
/// hop caps its own backlog instead.
struct MicrophoneSampleGate: Sendable {
    /// Later buffers are dropped until sessionQueue takes one.
    static let maximumInFlight = 8
    /// The run that accepts samples, or nil while capture is closed.
    private(set) var token: UUID?
    /// Admitted samples of the open run that sessionQueue has not taken yet.
    private(set) var inFlight = 0

    /// sessionQueue: accept samples for a new run. Samples stamped by earlier runs are never taken.
    mutating func open(_ token: UUID) {
        self.token = token
        inFlight = 0
    }

    /// sessionQueue: stop accepting samples.
    mutating func close() {
        token = nil
        inFlight = 0
    }

    /// Capture queue: stamps a sample with the open run, or returns nil when capture is closed or full.
    mutating func admit() -> UUID? {
        guard let token, inFlight < Self.maximumInFlight else { return nil }
        inFlight += 1
        return token
    }

    /// sessionQueue: true when a stamped sample still belongs to the open run. Taking it frees its slot.
    mutating func take(_ stamped: UUID) -> Bool {
        guard stamped == token else { return false }
        inFlight -= 1
        return true
    }
}

enum TalkTranscript {
    static func shouldPublish(isFinal: Bool, playing: Bool, now: ContinuousClock.Instant,
                              suppressUntil: ContinuousClock.Instant) -> Bool {
        isFinal || (!playing && now >= suppressUntil)
    }
}

enum WakePhrase {
    static func lastMatch(in segments: [String], phrase: String) -> Int? {
        func words(_ string: String) -> [Substring] {
            string.lowercased().split { !$0.isLetter && !$0.isNumber }
        }
        let tokens = words(segments.suffix(16).joined(separator: " "))
        let target = words(phrase)
        guard !target.isEmpty, tokens.suffix(target.count).elementsEqual(target) else { return nil }
        return segments.count
    }
}
