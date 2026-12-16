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
        case .requestingCode: "Getting a sign-in code…"
        case .waiting: "Waiting for approval"
        case .connected(let login): "Connected as " + login
        case .problem: "Needs attention"
        }
    }
}

/// Why a Connect button is disabled, shown beside it and read as its VoiceOver hint.
/// Whether the button is enabled still comes from `TwitchConnections.canConnect`, so a missing reason never enables it.
enum TwitchConnectBlocker: Equatable {
    case notConfigured
    case otherSignIn

    init?(hasClientID: Bool, otherSignInActive: Bool) {
        // Without a built-in client ID no sign-in can start, so that reason comes first.
        if !hasClientID {
            self = .notConfigured
        } else if otherSignInActive {
            self = .otherSignIn
        } else {
            return nil
        }
    }

    var reason: String {
        switch self {
        case .notConfigured: "Twitch sign-in is not set up in this build. Use a build from GitHub to connect."
        case .otherSignIn: "Finish or cancel the other sign-in first."
        }
    }
}

/// Both accounts sign in with the public client ID built into the app, so this page has no client ID field.
struct TwitchPreferences: View {
    @Environment(TwitchConnections.self) private var twitch

    var body: some View {
        Form {
            ForEach(TwitchRole.allCases, id: \.self) { role in
                TwitchAccountSection(role: role, twitch: twitch)
            }
        }
    }
}

private struct TwitchAccountSection: View {
    let role: TwitchRole
    let twitch: TwitchConnections
    @State private var confirmingRemoval = false

    /// The waiting row's label: when the code expires, and which account the browser should show.
    static func approveBy(_ expiry: Date, role: TwitchRole) -> String {
        "Approve in your browser by \(expiry.formatted(date: .omitted, time: .shortened)). "
            + "Check that Twitch shows your \(role.rawValue) account."
    }

    var body: some View {
        let state = twitch.state(for: role)
        Section {
            switch state {
            case .waiting(let code, let url, let expiry):
                Text(state.summary)
                Link("Open Twitch to approve", destination: url)
                // Keyed by the code, so every new sign-in starts hidden with Copy code reset.
                TwitchSignInCodeRow(code: code).id(code)
                // The deadline is the row's label and Cancel sign-in sits on its trailing side, like every other
                // settings row. It was the only left-aligned button on the settings pages (design review round 2,
                // C12).
                LabeledContent {
                    cancel
                } label: {
                    Text(Self.approveBy(expiry, role: role))
                        .accessibilityIdentifier("twitch.approveBy")
                }
            case .requestingCode:
                status(state) { cancel }
            case .checking:
                status(state) {
                    ProgressView().controlSize(.small).accessibilityLabel("Checking " + role.rawValue + " account")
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
                NoticeLabel(message)
            case .disconnected:
                connectRow(state)
            }
        } header: {
            Text(role == .broadcaster ? "Broadcaster account" : "Bot account")
        } footer: {
            Text(role == .broadcaster
                 ? "Sign in with the account that owns your channel. EchoPaw uses it only to know which channel is yours."
                 : "Sign in with a different Twitch account for your bot. EchoPaw asks only to read chat, and does not read or send chat yet.")
        }
        .confirmationDialog("Disconnect the Twitch " + role.rawValue + " account?", isPresented: $confirmingRemoval) {
            Button("Disconnect", role: .destructive) { twitch.disconnect(role) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("EchoPaw signs out of this account and removes it from this Mac.")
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
        let disabled = !twitch.canConnect(role)
        let otherSignIn = twitch.activeSignIn.map { $0 != role } ?? false
        let reason = disabled
            ? TwitchConnectBlocker(hasClientID: twitch.clientID != nil, otherSignInActive: otherSignIn)?.reason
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
