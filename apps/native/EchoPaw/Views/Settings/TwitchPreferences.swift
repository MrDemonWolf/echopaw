//
//  TwitchPreferences.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

extension TwitchConnectionState {
    var summary: String {
        switch self {
        case .disconnected: "Not connected"
        case .checking: "Checking account…"
        case .requestingCode: "Requesting code…"
        case .waiting: "Waiting for approval"
        case .connected(let login): "Connected as " + login
        case .problem: "Needs attention"
        }
    }
}

/// Why a Connect button is disabled, shown beside it and read as its VoiceOver hint.
/// Whether the button is enabled still comes from `TwitchConnections.canConnect`, so a missing reason never enables it.
enum TwitchConnectBlocker: Equatable {
    case otherSignIn
    case clientID

    init?(hasSavedClientID: Bool, hasUnsavedID: Bool, otherSignInActive: Bool) {
        // The client ID field is locked during a sign-in, so finishing that sign-in comes first.
        if otherSignInActive {
            self = .otherSignIn
        } else if !hasSavedClientID || hasUnsavedID {
            self = .clientID
        } else {
            return nil
        }
    }

    var reason: String {
        switch self {
        case .otherSignIn: "Finish or cancel the other sign-in first."
        case .clientID: "Save a client ID above to connect."
        }
    }
}

struct TwitchPreferences: View {
    @Environment(TwitchConnections.self) private var twitch
    @State private var clientID = ""
    @State private var error: String?
    private static let developerConsole = URL(string: "https://dev.twitch.tv/console/apps")!

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("Client ID", text: $clientID, prompt: Text("Paste client ID"))
                        .accessibilityLabel("Client ID")
                        .autocorrectionDisabled()
                        .disabled(!twitch.canEditClientID)
                    Button("Save client ID") {
                        do {
                            try twitch.saveClientID(clientID)
                            clientID = twitch.clientID
                            error = nil
                        } catch { self.error = error.localizedDescription }
                    }
                    .disabled(clientID == twitch.clientID || !twitch.canEditClientID)
                    .accessibilityLabel("Save Twitch client ID")
                }
                if let error { Label(error, systemImage: "exclamationmark.triangle") }
            } header: {
                Text("Twitch application")
            } footer: {
                VStack(alignment: .leading, spacing: EP.space1) {
                    Text(twitch.canEditClientID
                         ? "Both accounts use the client ID from the same public Twitch app."
                         : "Cancel sign-in and disconnect saved accounts before changing the client ID.")
                    Link("Open Twitch developer console", destination: Self.developerConsole)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(TwitchRole.allCases, id: \.self) { role in
                TwitchAccountSection(role: role, twitch: twitch, hasUnsavedID: clientID != twitch.clientID)
            }
        }
        .onAppear { clientID = twitch.clientID }
    }
}

private struct TwitchAccountSection: View {
    let role: TwitchRole
    let twitch: TwitchConnections
    let hasUnsavedID: Bool
    @State private var confirmingRemoval = false

    var body: some View {
        let state = twitch.state(for: role)
        Section {
            switch state {
            case .waiting(let code, let url, let expiry):
                Text(state.summary)
                Link("Open Twitch to approve", destination: url)
                // Keyed by the code, so every new sign-in starts hidden with Copy code reset.
                TwitchSignInCodeRow(code: code).id(code)
                Text("Approve in your browser by \(expiry.formatted(date: .omitted, time: .shortened)). Check which Twitch account is signed in.")
                    .font(.callout)
                cancel
            case .requestingCode:
                status(state) { cancel }
            case .checking:
                status(state) {
                    ProgressView().controlSize(.small).accessibilityLabel("Checking " + role.rawValue)
                }
            case .connected:
                status(state) { disconnect }
            case .problem(let message):
                if twitch.hasSavedAccount(role) {
                    status(state) {
                        Button("Check again") { twitch.retryValidation(role) }
                        disconnect
                    }
                } else {
                    connectRow(state)
                }
                Label(message, systemImage: "exclamationmark.triangle").font(.callout)
            case .disconnected:
                connectRow(state)
            }
        } header: {
            Text(role == .broadcaster ? "Broadcaster account" : "Bot account")
        } footer: {
            Text(role == .broadcaster
                 ? "Sign in as the channel owner to identify your channel."
                 : "Sign in as a different Twitch user for your bot. EchoPaw requests read-only chat access. Live chat is off.")
        }
        .confirmationDialog("Disconnect the Twitch " + role.rawValue + " account?", isPresented: $confirmingRemoval) {
            Button("Disconnect", role: .destructive) { twitch.disconnect(role) }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// One row: the account status on the left, its actions on the right.
    private func status(_ state: TwitchConnectionState, reason: String? = nil,
                        @ViewBuilder actions: () -> some View) -> some View {
        LabeledContent {
            actions()
        } label: {
            Text(state.summary)
            // The streamer has to act on this reason, so it keeps full contrast.
            if let reason { Text(reason).foregroundStyle(.primary) }
        }
    }

    private func connectRow(_ state: TwitchConnectionState) -> some View {
        let disabled = hasUnsavedID || !twitch.canConnect(role)
        let otherSignIn = twitch.activeSignIn.map { $0 != role } ?? false
        let reason = disabled
            ? TwitchConnectBlocker(hasSavedClientID: !twitch.clientID.isEmpty, hasUnsavedID: hasUnsavedID,
                                   otherSignInActive: otherSignIn)?.reason
            : nil
        return status(state, reason: reason) {
            Button("Connect " + role.rawValue) { twitch.connect(role) }
                .disabled(disabled)
                .help(reason ?? "")
                .accessibilityHint(reason ?? "")
        }
    }

    private var cancel: some View {
        Button("Cancel sign-in") { twitch.cancel(role) }
    }

    private var disconnect: some View {
        Button("Disconnect…", role: .destructive) { confirmingRemoval = true }
    }
}
