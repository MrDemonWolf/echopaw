//
//  CharacterView.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI
import UniformTypeIdentifiers

struct CharacterView: View {
    @Bindable var session: PreviewSession
    @Binding var inspector: Bool
    @State private var choosingFolder = false
    @State private var choosingImage = false
    @State private var choosingSpeaking = false
    @State private var idleImage: URL?
    @State private var speakingImage: URL?

    var body: some View {
        HStack(spacing: 0) {
            preview
                .frame(maxWidth: .infinity)
            if inspector {
                Divider()
                imageSettings
                    .frame(width: EP.inspectorWidth)
            }
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .failure(let error) = result, (error as NSError).code == NSUserCancelledError { return }
            session.importCharacter(result)
            clearDraftAfterImport()
        }
        .confirmationDialog(session.pendingImageReplacement?.title ?? "",
                            isPresented: $session.isConfirmingImageReplacement,
                            presenting: session.pendingImageReplacement) { pending in
            switch pending.hiddenCharacter {
            case .named:
                Button("Replace art", role: .destructive) { apply(pending) }
                Button("Start new character", role: .destructive) { startCharacter(from: pending) }
            case .unreadable:
                Button("Replace saved character", role: .destructive) { startCharacter(from: pending) }
            case nil:
                Button("Apply and remove", role: .destructive) { apply(pending) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            Text(pending.message)
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, EP.space4)
                .padding(.vertical, EP.space3)
            PreviewSurface(session: session)
                .padding(.horizontal, EP.space4)
                .frame(maxHeight: .infinity)
            if session.isMuted || !session.audio.isSelectedOutputAvailable {
                Label(session.playbackLabel, systemImage: session.isStopped ? "stop.circle" : "speaker.slash")
                    .font(.callout)
                    .padding(.horizontal, EP.space4)
                    .padding(.top, EP.space2)
            }
            ViewThatFits(in: .horizontal) {
                HStack { previewButtons }.fixedSize(horizontal: true, vertical: false)
                VStack { previewButtons }
            }
            .frame(maxWidth: .infinity)
            .padding(EP.space3)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
        }
    }

    /// Keeps import and load errors beside Change character, so they stay visible with the inspector hidden.
    private var header: some View {
        VStack(alignment: .leading, spacing: EP.space2) {
            HStack(spacing: EP.space3) {
                Text(session.character?.name ?? "Choose a character")
                    .font(BrandType.heading)
                    .accessibilityAddTraits(.isHeader)
                    .lineLimit(2)
                    .help(session.character?.name ?? "Choose a character")
                Spacer(minLength: 0)
                Menu("Change character") {
                    Button("Import folder…", systemImage: "folder") { choosingFolder = true }
                    Button("Use starter wolf", systemImage: "pawprint") {
                        session.useSample()
                        clearDraftAfterImport()
                    }
                    ImportedCharacterMenuItems(session: session)
                }
                .fixedSize()
            }
            if let error = session.characterError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("character.error")
            }
        }
        .onChange(of: session.characterError) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
    }

    private var imageSettings: some View {
        Form {
            Section("Character images") {
                imagePicker("Idle", title: "Choose idle image", selection: idleImage,
                            pose: session.character?.idle, speaking: false)
                imagePicker("Speaking", title: "Choose speaking image", selection: speakingImage,
                            pose: session.character?.talking, speaking: true)
                if idleImage != nil || speakingImage != nil {
                    HStack {
                        Button("Apply images") {
                            guard let idleImage, let speakingImage else { return }
                            session.importCharacterImages(idle: idleImage, speaking: speakingImage)
                            clearDraftAfterImport()
                        }
                        .disabled(idleImage == nil || speakingImage == nil)
                        Button("Cancel") {
                            idleImage = nil
                            speakingImage = nil
                        }
                        .help("Discard the pending PNG selections")
                    }
                }
            }
            if let character = session.character {
                Section("Appearance") {
                    if !character.outfits.isEmpty {
                        Picker("Outfit", selection: Binding(
                            get: { session.outfitID },
                            set: { session.selectOutfit($0) }
                        )) {
                            Text("Base outfit").tag(nil as String?)
                            ForEach(character.outfits) { outfit in
                                Text(outfit.name).tag(Optional(outfit.id))
                            }
                        }
                        .accessibilityIdentifier("character.outfit")
                    }
                    ForEach(character.accessories) { accessory in
                        Toggle(accessory.name, isOn: Binding(
                            get: { session.accessoryIDs.contains(accessory.id) },
                            set: { session.setAccessory(accessory.id, enabled: $0) }
                        ))
                        .accessibilityIdentifier("character.accessory.\(accessory.id)")
                    }
                    Toggle("Mirror horizontally", isOn: Binding(
                        get: { session.isMirrored },
                        set: { session.setMirrored($0) }
                    ))
                    if session.hasBlinkFrames {
                        Toggle("Auto-blink", isOn: $session.blinksAutomatically)
                            .disabled(session.reducesMotion)
                        if session.reducesMotion { Text("Reduce Motion pauses automatic blinking.").font(.callout) }
                    } else {
                        Label("No blink artwork supplied", systemImage: "eye.slash")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $choosingImage, allowedContentTypes: [.png]) { result in
            pickedImage(result, speaking: choosingSpeaking)
        }
    }

    @ViewBuilder private var previewButtons: some View {
        TalkingButton(session: session)
        if session.hasBlinkFrames {
            Button("Preview blink", systemImage: "eye", action: session.previewBlink)
                .disabled(!session.canPreviewBlink)
        }
    }

    private func apply(_ pending: PreviewSession.ImageReplacement) {
        session.applyImageReplacement(pending)
        clearDraftAfterImport()
    }

    private func startCharacter(from pending: PreviewSession.ImageReplacement) {
        session.startCharacter(from: pending)
        clearDraftAfterImport()
    }

    private func clearDraftAfterImport() {
        // Keep the picks while an error shows or Apply images still needs an answer.
        guard session.characterError == nil, session.pendingImageReplacement == nil else { return }
        idleImage = nil
        speakingImage = nil
    }

    /// Holds a picked PNG until Apply images, which checks it with PackGuard.
    private func pickedImage(_ result: Result<URL, any Error>, speaking: Bool) {
        switch result {
        case .success(let url):
            if speaking { speakingImage = url } else { idleImage = url }
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError { session.importCharacter(.failure(error)) }
        }
    }

    #if DEBUG
    /// Lets UI tests pick a PNG, since XCUITest could not see the open panel on hosted macOS 26 runners (2026-12-15).
    private var testImage: URL? {
        ProcessInfo.processInfo.environment["ECHOPAW_TEST_CHOOSE_PNG"].flatMap { $0.isEmpty ? nil : URL(filePath: $0) }
    }
    #endif

    private func imagePicker(_ role: String, title: String, selection: URL?, pose: NSImage?,
                             speaking: Bool) -> some View {
        VStack(alignment: .leading, spacing: EP.space1) {
            HStack(spacing: EP.space2) {
                Group {
                    if selection != nil {
                        Image(systemName: "doc")
                    } else if let pose {
                        Image(nsImage: pose).resizable().interpolation(.high).scaledToFit()
                    } else {
                        Image(systemName: "photo")
                    }
                }
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
                Text(role)
                Spacer(minLength: 0)
                Button("Choose…") {
                    #if DEBUG
                    if let testImage {
                        pickedImage(.success(testImage), speaking: speaking)
                        return
                    }
                    #endif
                    choosingSpeaking = speaking
                    choosingImage = true
                }
                .fixedSize()
                .help(title)
                .accessibilityLabel(title)
                .accessibilityValue(selection?.lastPathComponent ?? "No replacement selected")
            }
            if let selection {
                Text(selection.lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(selection.lastPathComponent)
                    .accessibilityHidden(true)
            }
        }
    }
}
