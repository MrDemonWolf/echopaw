//
//  ImportedCharacterMenuItems.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-02.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// Imported character items shared by the Change character menu and the Character menu bar menu.
struct ImportedCharacterMenuItems: View {
    @Environment(\.openWindow) private var openWindow
    let session: PreviewSession

    var body: some View {
        Button("Use imported character", systemImage: "photo.artframe", action: session.useImportedCharacter)
            .disabled(!session.canUseImportedCharacter)
        Divider()
        Button("Remove imported character…", systemImage: "trash", role: .destructive) {
            session.requestImportedCharacterRemoval()
            // The confirmation lives in the main window, so bring it forward when the menu bar asks.
            openWindow(id: DashboardView.windowID)
        }
        .disabled(!session.hasSavedCharacter)
    }
}
