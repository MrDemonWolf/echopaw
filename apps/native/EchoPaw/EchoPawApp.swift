//
//  EchoPawApp.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI

/// Starts EchoPaw, or a windowless host when the unit tests run inside the app.
@main
enum EchoPawMain {
    static func main() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            UnitTestHost.main()
            return
        }
        #endif
        EchoPawApp.main()
    }
}

#if DEBUG
/// Hosts the unit tests with no workspace, no Quick Start, no menu bar extra and no Dock icon, so a test run
/// does not put EchoPaw on the owner's screen. Tests build the views and models they need directly. A test
/// that shows the mascot panel on purpose still can.
private struct UnitTestHost: App {
    init() {
        BrandType.registerFonts()
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene { Settings { EmptyView() } }
}
#endif

struct EchoPawApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: EchoPawAppDelegate
    @AppStorage("windowAppearance") private var appearance = "system"
    private var scheme: ColorScheme? {
        switch appearance { case "light": .light; case "dark": .dark; default: nil }
    }
    @State private var session: PreviewSession
    @State private var mic: LocalMicrophone
    @State private var providerKeys: ProviderKeys
    @State private var twitch: TwitchConnections
    @State private var destination = WorkspacePage.dashboard
    @State private var shell: AppShell
    private let preferences: UserDefaults
    private let reset: EchoPawReset
    /// Tells VoiceOver about Stop, Resume, a lost output, a microphone blocker and Twitch outcomes for as long as the app
    /// runs, so they are heard with the workspace window closed too.
    private let announcements: StatusAnnouncements

    init() {
        BrandType.registerFonts()
        var domain = Bundle.main.bundleIdentifier ?? "com.mrdemonwolf.echopaw.dev"
        var service: String?
        var defaults = UserDefaults.standard
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        // Unit tests never reach here (see EchoPawMain), so only UI test launches use throwaway storage.
        let testID = environment["ECHOPAW_CONNECTION_TEST_ID"].flatMap(UUID.init(uuidString:))
        if let testID {
            let suite = "com.mrdemonwolf.echopaw.tests." + testID.uuidString
            let storage = UITestStorage(suite: suite, run: environment["ECHOPAW_TEST_STORAGE_RUN"])
            domain = suite
            service = suite
            defaults = storage.defaults
            // The UI test runner is sandboxed and cannot write to this app's temporary folder, so the
            // app seeds a saved character that will not open into its own throwaway test storage.
            if environment["ECHOPAW_TEST_UNREADABLE_CHARACTER"] == "1" {
                try? Data("not a character".utf8).write(to: storage.folder.appending(path: "character.plist"))
            }
        }
        #endif
        preferences = defaults
        _appearance = AppStorage(wrappedValue: "system", "windowAppearance", store: defaults)
        let session = PreviewSession(preferences: defaults, testSuite: service)
        let onMicrophoneActivity: (Bool) -> Void = { [weak session] in session?.setMicrophoneActivity($0) }
        #if DEBUG
        let mic = environment["ECHOPAW_TEST_FORBID_MIC_PERMISSION"] == "1"
            ? LocalMicrophone(authorize: { preconditionFailure("Quick Start requested microphone permission") },
                              preferences: defaults, activity: onMicrophoneActivity)
            : LocalMicrophone(preferences: defaults, activity: onMicrophoneActivity)
        #else
        let mic = LocalMicrophone(preferences: defaults, activity: onMicrophoneActivity)
        #endif
        session.onPlaybackChange = { [weak mic] in mic?.setPlaying($0) }
        // The still-off list hears mouth movement start from any control, also with the workspace closed.
        mic.onMouthListening = { [weak session] in session?.markBackOn(.listening) }
        _session = State(initialValue: session)
        _mic = State(initialValue: mic)
        let store = KeychainSecretStore(service: service)
        #if DEBUG
        let verification = service == nil
            ? ProviderKeyVerification()
            : ProviderKeyVerification { request in
                request.value(forHTTPHeaderField: "Authorization") == "Bearer ep-test-rejected" ? 401 : 200
            }
        #else
        let verification = ProviderKeyVerification()
        #endif
        #if DEBUG
        let rehearsal = service == nil ? BrainRehearsal() : BrainRehearsal { _ in (Data(), 503) }
        let keys = ProviderKeys(store: store, verification: verification, rehearsal: rehearsal)
        #else
        let keys = ProviderKeys(store: store, verification: verification)
        #endif
        session.onEmergencyStop = { [weak mic, weak keys] in
            mic?.stop()
            keys?.clearBrainCheck()
        }
        #if DEBUG
        // A synthetic device code lets UI tests see the Twitch sign-in waiting state without contacting Twitch.
        let twitchFixture = service != nil && environment["ECHOPAW_TEST_TWITCH_WAITING"] == "1"
        let twitchAPI = twitchFixture ? TwitchOAuth.waitingFixture : TwitchOAuth()
        // Under a test suite the app ignores the built-in and developer client IDs, so tests act the same on every Mac.
        let twitchClientID = service == nil
            ? TwitchClientID.bundled : TwitchClientID.testSuiteID(environment, waitingFixture: twitchFixture)
        let twitch = TwitchConnections(store: store, clientID: twitchClientID, defaults: defaults, api: twitchAPI)
        #else
        let twitch = TwitchConnections(store: store, clientID: TwitchClientID.bundled, defaults: defaults)
        #endif
        reset = EchoPawReset(preferences: defaults, domain: domain, keys: keys, twitch: twitch) {
            try await store.removeConnectionCredentials()
        }
        _providerKeys = State(initialValue: keys)
        _twitch = State(initialValue: twitch)
        announcements = StatusAnnouncements(session: session, mic: mic, twitch: twitch, preferences: defaults)
        // The shortcut only ever stops. It registers after launch, and only once the streamer turns it on in General.
        let stopShortcut = StopShortcut(preferences: defaults) { [weak session] in session?.emergencyStop() }
        let shell = AppShell(session: session, mic: mic, stopShortcut: stopShortcut)
        _shell = State(initialValue: shell)
        // A probe on 2026-12-16 showed the adaptor's delegate is the live one by now, so the Dock menu and the quit
        // question can reach the session before any window opens.
        appDelegate.shell = shell
    }

    var body: some Scene {
        Window("EchoPaw", id: DashboardView.windowID) {
            DashboardView(session: session, mic: mic, destination: $destination,
                          isResetting: shell.isResetting, resetApp: resetApp)
                .defaultAppStorage(preferences)
                .preferredColorScheme(scheme)
                .environment(providerKeys)
                .environment(twitch)
                .environment(shell.stopShortcut)
                .modifier(ShareOpenWorkspace(shell: shell))
                .task {
                    twitch.restore()
                    await providerKeys.reload()
                }
                .modifier(OfferOnboarding(preferences: preferences))
                .disabled(shell.isResetting)
                .windowFullScreenBehavior(.disabled)
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentSize)
        .defaultSize(width: 940, height: 710)
        .defaultLaunchBehavior(.presented)
        .commands {
            // Menu bar and menu bar extra items use Title Case. In-window buttons keep sentence case.
            CommandGroup(replacing: .appSettings) {
                OpenWorkspaceSettingsButton(destination: $destination)
            }
            // Replacing the group drops the system Help item, which said Help isn't available without a help book.
            CommandGroup(replacing: .help) {
                HelpMenuItems()
            }
            WorkspacePageCommands(destination: $destination)
            WorkspaceViewCommands()
            // Above Bring All to Front and the list of open windows, where Mac apps put their own window commands,
            // rather than below the window list, where they moved down as windows opened.
            // The toggling commands ignore a held key, so holding a shortcut never decides on or off by its length.
            CommandGroup(before: .windowArrangement) {
                Button(session.captureMenuTitle, action: DoubleClickGuard.ignoringKeyRepeat(session.toggleCapture))
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                    .disabled(session.character == nil || session.isStopped)
                Toggle("Use Green Screen", isOn: $session.usesChromaKey)
                #if DEBUG
                OpenGalleryButton()
                #endif
            }
            CommandMenu("Character") {
                Button(session.sampleMenuTitle, action: DoubleClickGuard.ignoringKeyRepeat(session.toggleTestOutput))
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                    .disabled(!session.canControlTestOutput)
                Button("Preview Blink", action: session.previewBlink)
                    .keyboardShortcut("b", modifiers: [.command, .shift])
                    .disabled(!session.canPreviewBlink)
                Divider()
                ChangeCharacterMenuItems(session: session) { destination = .character }
                Divider()
                CharacterLookMenuItems(session: session)
                Divider()
                RemoveImportedCharacterButton(session: session)
            }
            CommandMenu("Session") {
                Button(session.muteMenuTitle, action: DoubleClickGuard.ignoringKeyRepeat(session.toggleMute))
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                    .disabled(session.isStopped)
                ListeningMenuButton(mic: mic, session: session, preferences: preferences,
                                    isResetting: shell.isResetting,
                                    startTitle: "Start Listening", stopTitle: "Stop Listening")
                Divider()
                Button("Emergency Stop", action: session.emergencyStop)
                    .keyboardShortcut("k", modifiers: [.command, .shift])
                    .disabled(session.isStopped)
                Button(PreviewSession.resumeTitle, action: session.resume)
                    .disabled(!session.isStopped || shell.isResetting)
            }
        }

        Window("Quick Start", id: OnboardingView.windowID) {
            OnboardingView(session: session, destination: $destination)
                .defaultAppStorage(preferences)
                .preferredColorScheme(scheme)
                .modifier(ShareOpenWorkspace(shell: shell))
                .disabled(shell.isResetting)
                .windowFullScreenBehavior(.disabled)
        }
        .windowResizability(.contentMinSize)
        // At 420 points tall the welcome step scrolled and cut off its last line in the 2026-12-16 tour.
        .defaultSize(width: 560, height: 480)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        #if DEBUG
        Window("Component Gallery", id: "component-gallery") {
            ComponentGallery(session: session).preferredColorScheme(scheme)
                .windowFullScreenBehavior(.disabled)
        }
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)
        #endif

        // Not removable: it is a safety path. Every item keeps its place, so the menu does not shift as states change.
        MenuBarExtra {
            if shell.isResetting {
                Text("Resetting EchoPaw…")
            } else {
                PreviewMenu(session: session, mic: mic, preferences: preferences)
            }
        } label: {
            if session.isStopped {
                Label(PreviewSession.stoppedMenuBarLabel, systemImage: "stop.circle")
            } else if mic.state != .off {
                Label("EchoPaw, microphone: \(mic.state.rawValue)", systemImage: "mic.fill")
            } else {
                Label("EchoPaw", image: "MenuBarMark")
            }
        }
    }

    private func resetApp() async throws {
        guard !shell.isResetting else { throw CredentialError.busy }
        shell.isResetting = true
        do { try await reset.run(stopping: session.emergencyStop) }
        catch {
            shell.isResetting = false
            throw error
        }
        // The shell is still resetting, so this quit skips the quit question.
        NSApp.terminate(nil)
    }
}

private struct OpenWorkspaceSettingsButton: View {
    @Environment(\.openWindow) private var openWindow
    @Binding var destination: WorkspacePage

    var body: some View {
        Button("Settings…") {
            if !WorkspacePage.settings.contains(destination) {
                destination = .general
            }
            openWindow(id: DashboardView.windowID)
        }
        .keyboardShortcut(",", modifiers: .command)
    }
}

private struct PreviewMenu: View {
    @Environment(\.openWindow) private var openWindow
    let session: PreviewSession
    let mic: LocalMicrophone
    let preferences: UserDefaults

    var body: some View {
        Button("Open EchoPaw") {
            openWindow(id: DashboardView.windowID)
            NSApp.activate()
        }
        OpenOnboardingButton()
        Button(session.captureMenuTitle, action: session.toggleCapture)
            .disabled(session.character == nil || session.isStopped)
        Divider()
        // A menu shows text as a dimmed line, so the state reads as status, not as a command.
        Text("Microphone: \(mic.state.rawValue)")
        ListeningMenuButton(mic: mic, session: session, preferences: preferences, isResetting: false,
                            startTitle: "Start Microphone Listening", stopTitle: "Stop Microphone Listening")
        Divider()
        Button(session.sampleMenuTitle, action: session.toggleTestOutput)
            .disabled(!session.canControlTestOutput)
        Button(session.muteMenuTitle, action: session.toggleMute)
            .disabled(session.isStopped)
        // Keep the safety actions apart from mute, as the Session menu does. Both stay put and dim when they do not
        // apply, so a stop never turns the slot under the pointer into Resume.
        Divider()
        Button("Emergency Stop", action: session.emergencyStop)
            .disabled(session.isStopped)
        Button(PreviewSession.resumeTitle, action: session.resume)
            .disabled(!session.isStopped)
        Divider()
        Button("Quit EchoPaw") { NSApp.terminate(nil) }
    }
}

/// Starts or stops microphone listening from a menu, under the same rules as the button on the Microphone page. One
/// item swaps its title, so the menu keeps its shape. Listening still starts off at launch.
private struct ListeningMenuButton: View {
    let mic: LocalMicrophone
    let session: PreviewSession
    let isResetting: Bool
    let startTitle: String
    let stopTitle: String
    @AppStorage private var followsVoice: Bool

    /// Menus do not inherit the window's preferences store, so read the Microphone page settings from it directly.
    init(mic: LocalMicrophone, session: PreviewSession, preferences: UserDefaults, isResetting: Bool,
         startTitle: String, stopTitle: String) {
        self.mic = mic
        self.session = session
        self.isResetting = isResetting
        self.startTitle = startTitle
        self.stopTitle = stopTitle
        _followsVoice = AppStorage(wrappedValue: true, LocalMicrophone.Keys.followsVoice, store: preferences)
    }

    /// The shared Start listening rule, and never while Reset runs.
    private var canStart: Bool {
        !isResetting && mic.canStartListening(followsVoice: followsVoice, isStopped: session.isStopped)
    }

    var body: some View {
        Button(mic.state == .off ? startTitle : stopTitle) {
            if mic.state != .off {
                mic.stop()
            } else if canStart {
                mic.startListening(followsVoice: followsVoice)
            }
        }
        .disabled(mic.state == .off && !canStart)
    }
}

/// View menu items that open each workspace page, numbered in sidebar order. Command-1 to Command-7 were free: the
/// 2026-12-16 menu probe found no other Command-digit shortcut, and no in-window control uses one.
private struct WorkspacePageCommands: Commands {
    @Binding var destination: WorkspacePage

    /// Sidebar order, with Title Case names for the menu.
    private static let pages: [(page: WorkspacePage, title: String)] = [
        (.dashboard, "Dashboard"), (.character, "Character"), (.audio, "Output"), (.microphone, "Microphone"),
        (.twitch, "Twitch"), (.apiKeys, "API Keys"), (.general, "General"),
    ]

    var body: some Commands {
        // SwiftUI separates this group from the toolbar and sidebar items below it.
        CommandGroup(before: .toolbar) {
            ForEach(Array(Self.pages.enumerated()), id: \.offset) { index, entry in
                OpenPageButton(title: entry.title, page: entry.page, destination: $destination)
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
    }
}

private struct OpenPageButton: View {
    @Environment(\.openWindow) private var openWindow
    let title: String
    let page: WorkspacePage
    @Binding var destination: WorkspacePage

    var body: some View {
        Button(title) {
            destination = page
            openWindow(id: DashboardView.windowID)
        }
    }
}

/// Help points at the guides on GitHub until the docs site is live (round 2, C13).
private struct HelpMenuItems: View {
    @Environment(\.openURL) private var openURL

    static let guides = URL(string: "https://github.com/MrDemonWolf/echopaw/tree/main/apps/docs/src/content/docs")!
    static let privacy = URL(
        string: "https://github.com/MrDemonWolf/echopaw/blob/main/apps/docs/src/content/docs/reference/privacy.md"
    )!
    static let issues = URL(string: "https://github.com/MrDemonWolf/echopaw/issues")!

    var body: some View {
        // The system Help item used Command-?, so EchoPaw Help keeps it.
        Button("EchoPaw Help") { openURL(Self.guides) }
            .keyboardShortcut("?", modifiers: .command)
        // UI tests open Quick Start from here by this title.
        OpenOnboardingButton()
        Divider()
        Button("Privacy Policy") { openURL(Self.privacy) }
        Button("Report an Issue") { openURL(Self.issues) }
    }
}

/// View menu commands for the workspace panes. They act on the focused workspace window and are disabled elsewhere.
/// Stock `SidebarCommands` would skip the AppKit sidebar path that keeps the window from resizing.
private struct WorkspaceViewCommands: Commands {
    @FocusedValue(\.workspacePanes) private var panes

    var body: some Commands {
        CommandGroup(before: .sidebar) {
            Button(panes?.sidebarTitle ?? "Hide Sidebar") { panes?.toggleSidebar() }
                .keyboardShortcut("s", modifiers: [.control, .command])
                .disabled(panes == nil)
            Button(panes?.inspectorTitle ?? "Hide Inspector") { panes?.toggleInspector() }
                .keyboardShortcut("i", modifiers: [.control, .command])
                .disabled(panes?.inspectorTitle == nil)
        }
    }
}

/// Title Case versions of the session titles that in-window buttons show in sentence case. The Dock menu uses them too.
extension PreviewSession {
    var captureMenuTitle: String { isCaptureVisible ? "Hide Mascot Window" : "Show Mascot Window" }
    var sampleMenuTitle: String { audio.isPlaying ? "Stop Sample Line" : "Play Sample Line" }
    var muteMenuTitle: String { isMuted ? "Unmute Speech" : "Mute Speech" }
}

#if DEBUG
/// A UI test's throwaway storage: preferences in a suite named for the test, the saved character in a folder in this
/// app's temporary folder, and Keychain items under the suite name. Each UI test passes a fixed suite name, so reruns
/// reuse one suite and one folder instead of adding a suite to ~/Library/Preferences on every launch, and a new run
/// ID, which empties everything the first time an app instance launches. Relaunches of that instance keep the
/// storage, as the tests that relaunch need. A launch with no run ID keeps what is there, so only a new suite name
/// starts it empty, as before run IDs. Only a name under com.mrdemonwolf.echopaw.tests. reaches here.
///
/// The suite has a plain name, not an absolute path. A domain named by a path read back stale values in a relaunched
/// app: a write reached the file, but the same process still read the old value and sent no change, so `@AppStorage`
/// never redrew. Quick Start stayed on its first step after Get started (CI run 49902097891), and a probe on macOS
/// 27.0.1 (Xcode 27.3) showed the same, while a plain name worked (2026-12-16).
struct UITestStorage {
    let folder: URL
    let defaults: UserDefaults

    init(suite: String, run: String?) {
        let files = FileManager.default
        folder = files.temporaryDirectory.appending(path: suite, directoryHint: .isDirectory)
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let defaults = UserDefaults(suiteName: suite) else {
            preconditionFailure("UI test preferences \(suite) could not be opened")
        }
        self.defaults = defaults
        let marker = folder.appending(path: "run")
        let previous = try? String(contentsOf: marker, encoding: .utf8)
        let run = run ?? previous ?? UUID().uuidString
        guard previous != run else { return }
        // Empty the domain through cfprefsd, which keeps a cached copy.
        defaults.removePersistentDomain(forName: suite)
        let items = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for item in items { try? files.removeItem(at: item) }
        Self.removeKeychainItems(service: suite)
        Self.forgetWindowLayout(in: .standard)
        try? Data(run.utf8).write(to: marker)
    }

    /// Forgets every window frame and sidebar split that AppKit saved for this app, the mascot panel's place included.
    /// They live in the app's own preferences, outside the test suite, so one test's window size carried into the next
    /// test's launch (CI run 49902097891, 2026-12-16). A new run then starts at the default size with the sidebar
    /// shown. A local UI test run also clears the Debug app's own saved layout.
    static func forgetWindowLayout(in defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix("NSWindow Frame ") || key.hasPrefix("NSSplitView Subview Frames ") {
            defaults.removeObject(forKey: key)
        }
    }

    /// Deletes this suite's Keychain items. It looks first, so a run with none never asks the Keychain to delete.
    private static func removeKeychainItems(service: String) {
        let items: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        var lookup = items
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        guard SecItemCopyMatching(lookup as CFDictionary, nil) == errSecSuccess else { return }
        _ = SecItemDelete(items as CFDictionary)
    }
}

private struct OpenGalleryButton: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View { Button("Show Component Gallery") { openWindow(id: "component-gallery") } }
}
#endif
