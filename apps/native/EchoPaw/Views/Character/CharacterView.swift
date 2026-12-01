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
        VStack(alignment: .leading, spacing: 0) {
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
                }
                .fixedSize()
            }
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
        .inspector(isPresented: $inspector) {
            Form {
                Section("Character images") {
                    imagePicker("Idle", title: "Choose idle image", selection: idleImage, pose: session.character?.idle) {
                        choosingSpeaking = false
                    }
                    imagePicker("Speaking", title: "Choose speaking image", selection: speakingImage, pose: session.character?.talking) {
                        choosingSpeaking = true
                    }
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
                    if let error = session.characterError {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .fixedSize(horizontal: false, vertical: true)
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
                switch result {
                case .success(let url):
                    if choosingSpeaking { speakingImage = url } else { idleImage = url }
                case .failure(let error):
                    if (error as NSError).code != NSUserCancelledError { session.importCharacter(.failure(error)) }
                }
            }
            .inspectorColumnWidth(min: 220, ideal: EP.inspectorWidth, max: EP.inspectorWidth)
        }
        .toolbar {
            Button("Character inspector", systemImage: "sidebar.trailing") { inspector.toggle() }
                .keyboardShortcut("i", modifiers: [.control, .command])
                .help("Show or hide the character inspector (⌃⌘I)")
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .failure(let error) = result, (error as NSError).code == NSUserCancelledError { return }
            session.importCharacter(result)
            clearDraftAfterImport()
        }
    }

    @ViewBuilder private var previewButtons: some View {
        TalkingButton(session: session)
        if session.hasBlinkFrames {
            Button("Preview blink", systemImage: "eye", action: session.previewBlink)
                .disabled(!session.canPreviewBlink)
        }
    }

    private func clearDraftAfterImport() {
        guard session.characterError == nil else { return }
        idleImage = nil
        speakingImage = nil
    }

    private func imagePicker(_ role: String, title: String, selection: URL?, pose: NSImage?,
                             prepare: @escaping () -> Void) -> some View {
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
            VStack(alignment: .leading, spacing: EP.space1) {
                Text(role)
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
            Spacer(minLength: 0)
            Button("Choose…") {
                prepare()
                choosingImage = true
            }
            .fixedSize()
            .help(title)
            .accessibilityLabel(title)
            .accessibilityValue(selection?.lastPathComponent ?? "No replacement selected")
        }
    }
}
