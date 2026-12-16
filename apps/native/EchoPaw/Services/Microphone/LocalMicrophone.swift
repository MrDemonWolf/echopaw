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
    private(set) var state = State.off
    private(set) var message: String?
    private(set) var inputs: [AVCaptureDevice] = []
    private(set) var hasTalkAccess = false
    private(set) var requestingTalkAccess = false
    private(set) var isTalkActive = false
    private(set) var rehearsalTranscript: String?
    @ObservationIgnored private var latestWords = ""
    private var generation = UUID()
    private let worker: any MicrophoneCapture
    private var runAllowed: OSAllocatedUnfairLock<Bool>?
    @ObservationIgnored private var startup: Task<Void, Never>?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    @ObservationIgnored private var discardTranscript: Task<Void, Never>?
    private var onTalkEnd: (() -> Void)?
    private let authorize: () async -> Bool
    private let authorizeSpeech: () async -> Bool
    private let sleep: (Duration) async throws -> Void
    private let activity: (Bool) -> Void

    init(authorize: @escaping () async -> Bool = { await AVCaptureDevice.requestAccess(for: .audio) },
         authorizeSpeech: @escaping () async -> Bool = {
             await withCheckedContinuation { continuation in
                 SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
             }
         },
         worker: (any MicrophoneCapture)? = nil,
         sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         activity: @escaping (Bool) -> Void) {
        self.authorize = authorize
        self.authorizeSpeech = authorizeSpeech
        self.worker = worker ?? InputWorker()
        self.sleep = sleep
        self.activity = activity
    }

    func refreshInputs() {
        hasTalkAccess = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized &&
            SFSpeechRecognizer.authorizationStatus() == .authorized
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        inputs = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external],
                                                  mediaType: .audio, position: .unspecified).devices
    }

    func start(deviceID: String, followsVoice: Bool, phrase: String?) {
        guard state == .off, !requestingTalkAccess, followsVoice || phrase != nil else { return }
        launch(deviceID: deviceID, mode: phrase.map(MicrophoneMode.wake) ?? .activity,
               followsVoice: followsVoice)
    }

    func requestTalkAccess() async {
        guard state == .off, !requestingTalkAccess else { return }
        requestingTalkAccess = true
        let turn = generation
        defer { requestingTalkAccess = false }

        let micAllowed = await authorize()
        guard generation == turn else { return }
        let speechAllowed = micAllowed ? await authorizeSpeech() : false
        guard generation == turn else { return }
        refreshInputs()
        message = micAllowed && speechAllowed
            ? nil : "Allow microphone and speech access in System Settings > Privacy & Security."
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
            self?.finish(turn, "Talk timed out. Start a new rehearsal when ready.")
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
            message = "No words recognized. Wait for Listening locally before speaking."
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
        startup = Task { [weak self] in
            guard let self, generation == turn else { return }
            if drain > .zero {
                do { try await sleep(drain) } catch { return }
                guard generation == turn else { return }
            }
            guard await authorize() else {
                finish(turn, "Allow microphone access in System Settings > Privacy & Security.")
                return
            }
            guard generation == turn else { return }
            refreshInputs()
            if mode.requiresSpeech {
                let permission = await authorizeSpeech()
                guard generation == turn else { return }
                guard permission else {
                    finish(turn, "Allow Speech Recognition in System Settings > Privacy & Security.")
                    return
                }
            }
            worker.start(id: deviceID, mode: mode, allowed: allowed) { [weak self] event in
                DispatchQueue.main.async { [weak self] in
                    guard let self, generation == turn else { return }
                    switch event {
                    case .ready: state = .listening
                    case .activity(let active): if followsVoice { activity(active) }
                    case .keyword: message = "Wake phrase heard locally."
                    case .transcript(let words, let isFinal):
                        latestWords = words
                        if isFinal { endTalk(turn) }
                    case .failed(let reason): finish(turn, reason)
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
        activity(false)
        worker.stop()
        isTalkActive = false
        let onEnd = onTalkEnd
        onTalkEnd = nil
        onEnd?()
    }

    func setPlaying(_ playing: Bool) { worker.setPlaying(playing) }

    private func finish(_ turn: UUID, _ reason: String) {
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
}

enum MicrophoneEvent: Sendable {
    case ready, activity(Bool), keyword, transcript(String, isFinal: Bool), failed(String)
}

protocol MicrophoneCapture: Sendable {
    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void)
    func stop()
    func setPlaying(_ value: Bool)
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
    private var lastActive = false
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
            guard let device = id.isEmpty ? AVCaptureDevice.default(for: .audio) : AVCaptureDevice(uniqueID: id),
                  device.isConnected, let input = try? AVCaptureDeviceInput(device: device) else {
                fail("The selected microphone is unavailable. Choose another input.")
                return
            }
            let session = AVCaptureSession()
            let output = AVCaptureAudioDataOutput()
            guard session.canAddInput(input) else { fail("The microphone input could not be opened."); return }
            session.addInput(input)
            guard session.canAddOutput(output) else { fail("The microphone output could not be opened."); return }
            session.addOutput(output)
            output.setSampleBufferDelegate(self, queue: sampleQueue)
            audioOutput = output
            capture = session
            if mode.requiresSpeech, !startRecognition(mode) { return }
            let run = token
            for (name, object) in [(AVCaptureSession.runtimeErrorNotification, session as AnyObject),
                                   (AVCaptureDevice.wasDisconnectedNotification, device as AnyObject)] {
                let observer = NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
                    self?.sessionQueue.async { [weak self] in
                        guard let self, token == run else { return }
                        fail("Microphone capture was interrupted. Check the input and try again.")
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

    func setPlaying(_ value: Bool) {
        let tail = ContinuousClock.now.advanced(by: .milliseconds(400))
        sessionQueue.async { [self] in
            playing = value
            suppressUntil = tail
            if lastActive { lastActive = false; notify?(.activity(false)) }
        }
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
            guard self.token == sample.token, allowed?.withLock({ $0 }) == true,
                  !playing, ContinuousClock.now >= suppressUntil else { return }
            let active = sample.peak > (lastActive ? -43 : -36)
            if lastActive != active { lastActive = active; notify?(.activity(active)) }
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
        lastActive = false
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
