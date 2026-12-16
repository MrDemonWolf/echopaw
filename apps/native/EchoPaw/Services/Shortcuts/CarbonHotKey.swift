//
//  CarbonHotKey.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Carbon.HIToolbox

/// The signature in each hot key ID, so the handler ignores hot keys it did not register. 'EPaw'.
private let hotKeySignature: OSType = 0x4550_6177

/// One system-wide hot key through Carbon's `RegisterEventHotKey`, which AppKit has no replacement for.
///
/// It registers with `kEventHotKeyExclusive`, so a chord another app already holds returns `eventHotKeyExistsErr`
/// instead of being shared. Measured on macOS 27.0.1, 2026-12-16: an app bundle with neither Accessibility nor Input
/// Monitoring access registered with status 0, and a second process asking for the same chord got -9878. System
/// shortcuts such as Command-Space did not count as taken. Whether a press reaches the app without those permissions,
/// and over a full-screen app, still needs a hand check: posted test keys never arrived while the Mac was locked.
@MainActor
final class CarbonHotKey: HotKeyRegistrar {
    // Swift runs deinit outside the main actor, so these two opt out of isolation. Everything else uses them on the
    // main actor.
    nonisolated(unsafe) private var hotKey: EventHotKeyRef?
    nonisolated(unsafe) private var handler: EventHandlerRef?
    private var pressed: (@MainActor () -> Void)?

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        // The handler holds an unretained pointer to this object, so remove it before the object goes.
        if let handler { RemoveEventHandler(handler) }
    }

    func register(keyCode: UInt32, modifiers: UInt32, pressed: @escaping @MainActor () -> Void) -> OSStatus {
        unregister()
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            // Only presses arrive here. A held key or its release never runs the stop a second time.
            let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let read = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                             EventParamType(typeEventHotKeyID), nil,
                                             MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard read == noErr, id.signature == hotKeySignature else { return OSStatus(eventNotHandledErr) }
                // Carbon dispatches application events on the main thread.
                MainActor.assumeIsolated {
                    Unmanaged<CarbonHotKey>.fromOpaque(context).takeUnretainedValue().pressed?()
                }
                return noErr
            }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard installed == noErr else { return installed }
        }
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, EventHotKeyID(signature: hotKeySignature, id: 1),
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        guard status == noErr, let ref else { return status }
        hotKey = ref
        self.pressed = pressed
        return noErr
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        pressed = nil
    }
}
