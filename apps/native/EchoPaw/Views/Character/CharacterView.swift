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
    /// Opens the Output page when the selected output is missing.
    var chooseOutput: (() -> Void)? = nil
    @State private var choosingFolder = false
    @State private var choosingImage = false
    @State private var choosingSlot = Slot.idle
    @State private var picks: [Slot: URL] = [:]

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
            if session.isStopped {
                StoppedBanner(session: session)
                    .padding(.horizontal, EP.space4)
                    .padding(.bottom, EP.space3)
            }
            PreviewSurface(session: session)
                .padding(.horizontal, EP.space4)
                .frame(maxHeight: .infinity)
            // The same status as on Dashboard, shown in every state, so the reason sits beside any dimmed button.
            Text(session.playbackLabel)
                .font(.callout)
                .foregroundStyle(blocksPlayback ? .primary : .secondary)
                .accessibilityLabel("Playback")
                .accessibilityValue(session.playbackLabel)
                .padding(.horizontal, EP.space4)
                .padding(.top, EP.space2)
            ViewThatFits(in: .horizontal) {
                HStack { previewButtons }.fixedSize(horizontal: true, vertical: false)
                VStack { previewButtons }
            }
            // Same size as the Dashboard transport, which shares Play sample line.
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .padding(EP.space3)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            // The Playback line above names the state, so this adds only the fix. The banner holds Resume preview.
            PlaybackReason(session: session, namesState: false, chooseOutput: chooseOutput)
                .frame(maxWidth: .infinity)
                .padding([.horizontal, .bottom], EP.space3)
        }
    }

    /// Stopped, Muted and a missing output keep the sample line from playing, so they read in the primary color.
    private var blocksPlayback: Bool {
        session.isStopped || session.isMuted || !session.audio.isSelectedOutputAvailable
    }

    /// Keeps import and load errors beside Change character, so they stay visible with the inspector hidden.
    private var header: some View {
        VStack(alignment: .leading, spacing: EP.space2) {
            HStack(spacing: EP.space3) {
                VStack(alignment: .leading, spacing: EP.space1) {
                    // Says which character is live. Dashboard puts its mode line in the same place, so both titles
                    // sit at the same height.
                    if session.character != nil {
                        Label(session.usesStarterWolf ? "Starter wolf" : "Imported character",
                              systemImage: session.usesStarterWolf ? "pawprint" : "photo.artframe")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text(session.character?.name ?? "Choose a character")
                        .font(BrandType.heading)
                        .accessibilityAddTraits(.isHeader)
                        .lineLimit(2)
                }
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
                    .wrapsInFull()
                    .accessibilityIdentifier("character.error")
            }
            if session.character?.idleHasOpaqueBorder == true {
                OpaqueArtNotice()
            }
        }
        .onChange(of: session.characterError) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        .onChange(of: session.character?.idleHasOpaqueBorder) { _, opaque in
            if opaque == true { AccessibilityNotification.Announcement(OpaqueArtNotice.message).post() }
        }
    }

    private var imageSettings: some View {
        Form {
            Section {
                ForEach(Slot.allCases, id: \.self) { imagePicker($0) }
                if !picks.isEmpty {
                    applyImages
                }
            } header: {
                Text("Character images")
            } footer: {
                Text("Blink images are optional. They show the same pose with eyes closed.")
            }
            if let character = session.character {
                Section("Look") {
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
                        // The second label line draws as the switch's secondary text, but the 2026-12-16 review
                        // measured the switch with the title "Auto-blink" and no help, so the note is also its hint.
                        Toggle(isOn: $session.blinksAutomatically) {
                            Text("Auto-blink")
                            if session.reducesMotion {
                                Text(Self.reduceMotionNote)
                            }
                        }
                        .accessibilityHint(session.reducesMotion ? Self.reduceMotionNote : "")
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
            pickedImage(result, for: choosingSlot)
        }
    }

    private static let reduceMotionNote = "Paused in this preview while Reduce Motion is on. "
        + "The mascot window blinks whenever this is on."

    /// Why Apply images cannot use the current picks yet, or nil when it can.
    private var applyBlocker: String? {
        session.applyImagesBlocker(idle: picks[.idle] != nil, speaking: picks[.talking] != nil,
                                   blinks: picks[.idleBlink] != nil || picks[.talkingBlink] != nil)
    }

    /// Cancel, then the prominent Apply images on the trailing side, as in a dialog.
    private var applyImages: some View {
        VStack(alignment: .leading, spacing: EP.space1) {
            HStack {
                Spacer(minLength: 0)
                Button("Cancel") { picks = [:] }
                    .help("Discard the pending PNG selections")
                Button("Apply images") {
                    session.importCharacterImages(idle: picks[.idle], speaking: picks[.talking],
                                                  blinking: picks[.idleBlink], talkingBlinking: picks[.talkingBlink])
                    clearDraftAfterImport()
                }
                .buttonStyle(.borderedProminent)
                .disabled(applyBlocker != nil)
                .help(applyBlocker ?? "")
                .accessibilityHint(applyBlocker ?? "")
            }
            if let applyBlocker {
                Text(applyBlocker)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("character.applyReason")
            }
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
        picks = [:]
    }

    /// Holds a picked PNG until Apply images, which checks it with PackGuard.
    private func pickedImage(_ result: Result<URL, any Error>, for slot: Slot) {
        switch result {
        case .success(let url):
            picks[slot] = url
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

    private func imagePicker(_ slot: Slot) -> some View {
        let selection = picks[slot]
        let pose = slot.pose(in: session.character)
        return HStack(spacing: EP.space2) {
            Group {
                if selection != nil {
                    Image(systemName: "doc")
                } else if let pose {
                    Image(nsImage: pose).resizable().interpolation(.high).scaledToFit()
                } else {
                    Image(systemName: slot.emptySymbol)
                }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            // The pending file name sits under the pose label, not under the thumbnail.
            VStack(alignment: .leading, spacing: 0) {
                Text(slot.label)
                    .fixedSize(horizontal: false, vertical: true)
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
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Choose…") {
                #if DEBUG
                if let testImage {
                    pickedImage(.success(testImage), for: slot)
                    return
                }
                #endif
                choosingSlot = slot
                choosingImage = true
            }
            .controlSize(.small)
            .fixedSize()
            .help(slot.help)
            .accessibilityLabel(slot.title)
            .accessibilityValue(selection?.lastPathComponent
                ?? (pose == nil ? "None supplied" : "No replacement selected"))
        }
    }

    /// Shown while the character's Idle image has a solid background, which OBS would show as a box. Green screen
    /// cannot fix that, because the art draws over the green, so this points to the image guide instead.
    private struct OpaqueArtNotice: View {
        static let message = "This art has no transparent background, so viewers will see a box around it. "
            + "Export it again with a transparent background."
        /// The docs site is not live yet, so this opens the guide on GitHub (owner decision C13, 2026-12-16).
        static let guide = URL(string:
            "https://github.com/MrDemonWolf/echopaw/blob/main/apps/docs/src/content/docs/character/images.md")!

        var body: some View {
            VStack(alignment: .leading, spacing: EP.space1) {
                Label(Self.message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .wrapsInFull()
                    .accessibilityIdentifier("character.opaqueArt")
                Link("PNG requirements", destination: Self.guide)
                    .font(.callout)
                    .help("Open the PNG requirements guide in your browser")
            }
        }
    }

    /// The four PNGtuber frames, in pose order. Blink frames are optional.
    private enum Slot: CaseIterable {
        case idle, talking, idleBlink, talkingBlink

        var label: String {
            switch self {
            case .idle: "Idle"
            case .talking: "Talking"
            case .idleBlink: "Idle blink"
            case .talkingBlink: "Talking blink"
            }
        }

        var title: String {
            switch self {
            case .idle: "Choose idle image"
            case .talking: "Choose talking image"
            case .idleBlink: "Choose idle blink image"
            case .talkingBlink: "Choose talking blink image"
            }
        }

        var help: String {
            switch self {
            case .idle: "Choose the idle image: eyes open, mouth closed."
            case .talking: "Choose the talking image: eyes open, mouth open."
            case .idleBlink: "Choose the idle blink image: eyes closed, mouth closed. Optional."
            case .talkingBlink: "Choose the talking blink image: eyes closed, mouth open. Optional."
            }
        }

        var emptySymbol: String {
            switch self {
            case .idle, .talking: "photo"
            case .idleBlink, .talkingBlink: "eye.slash"
            }
        }

        @MainActor func pose(in character: CharacterPack?) -> NSImage? {
            switch self {
            case .idle: character?.idle
            case .talking: character?.talking
            case .idleBlink: character?.blinking
            case .talkingBlink: character?.talkingBlinking
            }
        }
    }
}
