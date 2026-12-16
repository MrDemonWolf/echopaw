//
//  ProviderPreferences.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct ProviderPreferences: View {
    let session: PreviewSession
    @Environment(ProviderKeys.self) private var keys
    @AppStorage("brainProvider") private var provider = BrainProvider.openAI
    @AppStorage("openAIBrainModel") private var openAIModel = BrainModel.luna.rawValue
    @AppStorage("geminiBrainModel") private var geminiModel = BrainModel.flashLite.rawValue
    @State private var confirmingCheck = false
    @State private var previewsPersonality = false

    private var modelID: Binding<String> { provider == .openAI ? $openAIModel : $geminiModel }
    private var selectedModel: BrainModel? { provider.models.first { $0.rawValue == modelID.wrappedValue } }

    #if DEBUG
    private var rehearsalStatus: String? {
        if keys.brainCheck == .running { return "Waiting for \(provider.title)…" }
        if session.isStopped { return "Stopped. Resume to try a reply." }
        if !keys.isSaved(provider.keyProvider) { return "Add your \(provider.title) key to try a reply." }
        return nil
    }
    #endif

    var body: some View {
        Form {
            Section {
                Picker("Provider", selection: $provider) {
                    ForEach(BrainProvider.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("brain.provider")
                Picker("Model", selection: modelID) {
                    ForEach(provider.models, id: \.self) { Text($0.title).tag($0.rawValue) }
                    if selectedModel == nil { Text("Unavailable model").tag(modelID.wrappedValue) }
                }
                .accessibilityIdentifier("brain.model")
                LabeledContent("Starter personality") {
                    Button("Preview…") { previewsPersonality = true }
                        .accessibilityLabel("Preview starter personality")
                        .popover(isPresented: $previewsPersonality) {
                            VStack(alignment: .leading, spacing: EP.space3) {
                                Text("Starter personality").font(.headline).accessibilityAddTraits(.isHeader)
                                Text(StarterWolfSoul.disposition)
                                Text(StarterWolfSoul.speakingStyle)
                                Divider()
                                Text(StarterWolfSoul.wave).italic()
                                    .accessibilityLabel("Example greeting: " + StarterWolfSoul.wave)
                            }
                            .padding(EP.space4)
                            .frame(width: 300)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                }
                ProviderKeyRow(provider: provider.keyProvider, keys: keys)
                    .id(provider)
            } header: {
                Text("Brain")
            } footer: {
                Text("The Brain is the AI model that writes your character’s replies. Replies are not available yet. Saving a key only checks that it works.")
            }
            #if DEBUG
            Section("Private Brain rehearsal") {
                LabeledContent {
                    if keys.brainCheck == .running {
                        ProgressView().controlSize(.small).accessibilityLabel("Waiting for " + provider.title)
                        Button("Cancel check") { keys.clearBrainCheck() }
                    } else {
                        Button("Try a sample reply…") { confirmingCheck = true }
                            .disabled(!keys.isSaved(provider.keyProvider) || selectedModel == nil || session.isStopped)
                    }
                } label: {
                    Text("Sample reply")
                    if let rehearsalStatus { Text(rehearsalStatus) }
                }
                switch keys.brainCheck {
                case .reply(let line): LabeledContent("Rehearsal line", value: line)
                case .failed(let message):
                    NoticeLabel(message)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("brain.rehearsal.error")
                case .idle, .running: EmptyView()
                }
            }
            #endif
            Section {
                ProviderKeyRow(provider: .elevenLabs, keys: keys)
            } header: {
                Text("Voice")
            } footer: {
                Text("Voice is the service that speaks your character’s replies. Spoken replies are not available yet, so the Dashboard plays a bundled sample offline. Saving a key only checks that it works.")
            }
        }
        .task { await keys.reload() }
        .onChange(of: provider) { keys.clearBrainCheck() }
        .onChange(of: modelID.wrappedValue) { keys.clearBrainCheck() }
        .onDisappear { keys.clearBrainCheck() }
        #if DEBUG
        .alert("Try a reply with \(provider.title)?", isPresented: $confirmingCheck) {
            Button("Cancel", role: .cancel) {}
            Button("Send sample") {
                if let selectedModel { keys.tryBrain(provider, model: selectedModel, session: session) }
            }
        } message: {
            Text("Send one made-up scene to \(selectedModel?.title ?? provider.title). Your API account may be charged. Only a built-in reply appears here. Your mic and Twitch chat stay out of this check.")
        }
        #endif
    }
}

private struct ProviderKeyRow: View {
    let provider: KeyProvider
    let keys: ProviderKeys
    @State private var editing = false
    @State private var confirmingRemoval = false
    @State private var removing = false
    @State private var error: String?

    var body: some View {
        LabeledContent {
            switch keys.state(for: provider) {
            case .saved:
                Button("Replace…") { editing = true }
                    .accessibilityLabel(name("Replace key"))
                Button("Remove…", role: .destructive) { confirmingRemoval = true }
                    .accessibilityLabel(name("Remove key"))
            case .absent:
                Button("Add key…") { editing = true }
                    .accessibilityLabel(name("Add key"))
            case .unavailable:
                Button("Try again") { Task { await keys.reload() } }
            case .checking, .verifying, .saving, .removing:
                ProgressView().controlSize(.small)
            }
        } label: {
            Text(provider.title)
            Text(keys.status(for: provider))
        }
        .disabled(removing)
        .sheet(isPresented: $editing) { KeyEditor(provider: provider, keys: keys) }
        .confirmationDialog("Remove the " + provider.title + " key from this Mac?", isPresented: $confirmingRemoval) {
            Button("Remove key", role: .destructive) {
                removing = true
                Task {
                    defer { removing = false }
                    do { try await keys.remove(provider); error = nil }
                    catch { self.error = error.localizedDescription }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        if let error { NoticeLabel(error) }
    }

    /// Starts with the button's visible words, so Voice Control finds it by what it shows, then names the provider.
    private func name(_ action: String) -> String { action + " for " + provider.title }
}

private struct KeyEditor: View {
    let provider: KeyProvider
    let keys: ProviderKeys
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var error: String?
    @State private var checkTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    private var saving: Bool { keys.state(for: provider) == .saving }

    var body: some View {
        VStack(alignment: .leading, spacing: EP.space4) {
            Text(provider.title + " API key")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            SecureField("Paste API key", text: $input)
                .focused($focused)
                .disabled(checkTask != nil)
            Text(provider.keyCheckNote)
                .font(.callout)
                .foregroundStyle(.secondary)
            Link("Manage keys at " + provider.title, destination: provider.manageKeysURL)
            if let error {
                NoticeLabel(error)
                    .accessibilityIdentifier("key-check-error")
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    checkTask?.cancel()
                    dismiss()
                }
                    .keyboardShortcut(.cancelAction)
                    .disabled(saving)
                Button(saving ? "Saving…" : checkTask == nil ? "Check and save" : "Checking…") {
                    error = nil
                    checkTask = Task {
                        defer { checkTask = nil }
                        do {
                            try await keys.save(input, for: provider)
                            input = ""
                            dismiss()
                        } catch is CancellationError {
                            return
                        } catch { self.error = error.localizedDescription }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .filledAccent()
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || checkTask != nil)
            }
        }
        .padding(EP.space6)
        .frame(width: 380)
        .interactiveDismissDisabled(saving)
        .onChange(of: error) { _, error in
            if let error { VoiceOverAnnouncer.shared.announce(error) }
        }
        .onAppear { focused = true }
        .onDisappear {
            checkTask?.cancel()
            input = ""
        }
    }
}

extension KeyProvider {
    /// What the key sheet says before the check runs. It names the one permission a restricted key needs, as the
    /// provider's own dashboard names it. OpenAI lists the model list permission as List models with Read (OpenAI
    /// role-based access guide, read 2026-12-16). Google AI Studio keys have no such setting.
    var keyCheckNote: String {
        let check = "EchoPaw sends this key to \(title) to check that it works. Nothing is generated."
        return switch self {
        case .openAI: check + " A restricted key needs read access to List models."
        case .gemini: check
        case .elevenLabs: check + " A restricted key needs Voices read access."
        }
    }
}
