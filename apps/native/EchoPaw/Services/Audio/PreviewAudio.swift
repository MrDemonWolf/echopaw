//
//  PreviewAudio.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AVFoundation
import CoreAudio
import Observation

@MainActor
@Observable
final class PreviewAudio {
    struct OutputDevice: Identifiable {
        let uid: String
        let name: String
        var id: String { uid }
    }

    private(set) var devices: [OutputDevice] = []
    private(set) var selectedDeviceUID: String?
    /// Saved with the ID, so a device that is not connected can still be named.
    private(set) var selectedDeviceName: String?
    private(set) var isSpeaking = false
    private(set) var isPlaying = false
    private(set) var lastError: String?
    var isSelectedOutputAvailable: Bool {
        guard let selectedDeviceUID else { return true }
        return observer != nil && devices.contains { $0.uid == selectedDeviceUID }
    }

    /// The selected output as the Output picker and the Dashboard output row name it.
    var selectedOutputLabel: String {
        guard let selectedDeviceUID else { return "System Default" }
        if let device = devices.first(where: { $0.uid == selectedDeviceUID }) { return device.name }
        return Self.notConnectedLabel(missingOutputName)
    }

    private var missingOutputName: String { selectedDeviceName ?? Self.unnamedOutput }

    private let preferences: UserDefaults
    @ObservationIgnored private let listDevices: @MainActor () -> [OutputDevice]
    var onSpeakingChange: (() -> Void)?
    var onPlaybackChange: ((Bool) -> Void)?
    var volume: Float = 0.35 {
        didSet {
            player?.volume = volume
            preferences.set(volume, forKey: "outputVolume")
        }
    }

    @ObservationIgnored private var observer: DeviceObserver?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var meterTask: Task<Void, Never>?
    @ObservationIgnored private var completion: PlaybackCompletion?

    /// Pass `listDevices` only in tests, to stand in for the Mac's output devices.
    init(preferences: UserDefaults = .standard,
         listDevices: @escaping @MainActor () -> [OutputDevice] = PreviewAudio.outputDevices) {
        self.preferences = preferences
        self.listDevices = listDevices
        selectedDeviceUID = preferences.string(forKey: "outputDeviceUID")
        if selectedDeviceUID != nil {
            selectedDeviceName = preferences.string(forKey: "outputDeviceName")
        }
        if let stored = preferences.object(forKey: "outputVolume") as? NSNumber, stored.floatValue.isFinite {
            volume = min(1, max(0, stored.floatValue))
        }
        observer = DeviceObserver { [weak self] in
            Task { @MainActor [weak self] in self?.refreshDevices() }
        }
        refreshDevices()
    }

    func selectOutput(_ uid: String?) {
        guard uid != selectedDeviceUID else { return }
        stop()
        selectedDeviceUID = uid
        preferences.set(uid, forKey: "outputDeviceUID")
        saveName(uid.flatMap { uid in devices.first { $0.uid == uid }?.name })
        lastError = nil
        refreshDevices()
    }

    private func saveName(_ name: String?) {
        selectedDeviceName = name
        preferences.set(name, forKey: "outputDeviceName")
    }

    func playTest() {
        guard !isPlaying else { return }
        refreshDevices()
        guard isSelectedOutputAvailable else { return }
        lastError = nil

        guard let url = Bundle.main.url(forResource: "PreviewLine", withExtension: "wav") else {
            lastError = "The sample line is missing from this build."
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            if let selectedDeviceUID {
                player.currentDevice = selectedDeviceUID
                guard player.currentDevice == selectedDeviceUID else {
                    lastError = "The selected device did not accept the route. Choose another output."
                    return
                }
            }
            let completion = PlaybackCompletion { [weak self] id, succeeded in
                Task { @MainActor [weak self] in
                    guard let self, self.completion?.id == id else { return }
                    self.stop()
                    if !succeeded { self.lastError = "Playback was interrupted. Check your audio output." }
                }
            }
            player.isMeteringEnabled = true
            player.delegate = completion
            player.volume = volume
            guard player.play() else {
                lastError = "The sample line could not play. Check your audio output."
                return
            }
            self.completion = completion
            self.player = player
            setPlaying(true)
            meterTask = Task { [weak self] in
                while !Task.isCancelled, self?.isPlaying == true {
                    self?.updateSpeechLevel()
                    do { try await Task.sleep(for: .milliseconds(32)) } catch { return }
                }
            }
        } catch {
            lastError = "The sample line could not be opened."
        }
    }

    deinit { meterTask?.cancel() }

    func stop() {
        meterTask?.cancel()
        meterTask = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        completion = nil
        setSpeaking(false)
        setPlaying(false)
    }

    private func updateSpeechLevel() {
        guard let player else { return }
        player.updateMeters()
        // The bundled notes measure about -14 dBFS, with rests below -16 dBFS.
        setSpeaking(player.isPlaying && player.averagePower(forChannel: 0) > -16)
    }

    private func setSpeaking(_ speaking: Bool) {
        guard isSpeaking != speaking else { return }
        isSpeaking = speaking
        onSpeakingChange?()
    }

    private func refreshDevices() {
        devices = listDevices()
        guard let selectedDeviceUID else { return }

        guard let device = devices.first(where: { $0.uid == selectedDeviceUID }) else {
            stop()
            lastError = Self.notConnectedError(missingOutputName)
            return
        }
        // Keep the latest name, so a device renamed in macOS is named correctly after it disconnects.
        if device.name != selectedDeviceName { saveName(device.name) }
        if observer == nil {
            stop()
            lastError = "Device changes cannot be monitored. Choose System Default."
        } else {
            lastError = nil
        }
    }

    private func setPlaying(_ value: Bool) {
        guard isPlaying != value else { return }
        isPlaying = value
        onPlaybackChange?(value)
    }

    static func outputDevices() -> [OutputDevice] {
        var property = DeviceObserver.address
        var byteCount: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &byteCount) == noErr,
              byteCount >= MemoryLayout<AudioDeviceID>.stride
        else { return [] }

        var identifiers = [AudioDeviceID](repeating: 0, count: Int(byteCount) / MemoryLayout<AudioDeviceID>.stride)
        let status = identifiers.withUnsafeMutableBytes { buffer in
            AudioObjectGetPropertyData(system, &property, 0, nil, &byteCount, buffer.baseAddress!)
        }
        guard status == noErr else { return [] }

        return identifiers.prefix(Int(byteCount) / MemoryLayout<AudioDeviceID>.stride).compactMap { device in
            var streams = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamBytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &streamBytes) == noErr,
                  streamBytes > 0,
                  let uid = stringProperty(kAudioDevicePropertyDeviceUID, of: device),
                  let name = stringProperty(kAudioObjectPropertyName, of: device)
            else { return nil }
            return OutputDevice(uid: uid, name: name)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func stringProperty(_ selector: AudioObjectPropertySelector, of device: AudioDeviceID) -> String? {
        var property = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var string: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: string))
        guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &string) == noErr else { return nil }
        return string?.takeRetainedValue() as String?
    }
}

/// Every phrase for a saved output that is not connected, in one place. The Output picker, the Dashboard output row,
/// the Playback status and the error under them read these.
extension PreviewAudio {
    static let notConnectedStatus = "Output not connected"
    /// Stands in for a device saved before EchoPaw kept output names.
    static let unnamedOutput = "Saved output"

    static func notConnectedLabel(_ name: String) -> String { name + " (not connected)" }

    static func notConnectedError(_ name: String) -> String {
        name + " is not connected. Reconnect it or choose another output."
    }
}

private final class DeviceObserver {
    private let listener: AudioObjectPropertyListenerBlock

    static var address: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    init?(onChange: @escaping @Sendable () -> Void) {
        let listener: AudioObjectPropertyListenerBlock = { _, _ in onChange() }
        var address = Self.address
        guard AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, .main, listener
        ) == noErr else { return nil }
        self.listener = listener
    }

    deinit {
        var address = Self.address
        AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, .main, listener
        )
    }
}

private final class PlaybackCompletion: NSObject, AVAudioPlayerDelegate {
    let id = UUID()
    let notify: @Sendable (UUID, Bool) -> Void

    init(notify: @escaping @Sendable (UUID, Bool) -> Void) {
        self.notify = notify
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        notify(id, flag)
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        notify(id, false)
    }
}
