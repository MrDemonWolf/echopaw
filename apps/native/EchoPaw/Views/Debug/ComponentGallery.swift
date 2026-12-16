//
//  ComponentGallery.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

#if DEBUG
import SwiftUI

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
