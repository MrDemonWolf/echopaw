//
//  EchoPawAppDelegate.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Carbon.HIToolbox
import SwiftUI

/// App state that AppKit asks about outside any window: the Dock menu, a Dock click, the quit question and Reset.
@MainActor
@Observable
final class AppShell {
    let session: PreviewSession
    let mic: LocalMicrophone
    let stopShortcut: StopShortcut
    /// Set while Reset runs, so the quit it ends with never asks a question.
    var isResetting = false
    /// Opens the workspace window or brings it forward. A scene hands it over, because only SwiftUI can open a scene.
    @ObservationIgnored var openWorkspace: (() -> Void)?

    init(session: PreviewSession, mic: LocalMicrophone, stopShortcut: StopShortcut) {
        self.session = session
        self.mic = mic
        self.stopShortcut = stopShortcut
    }

    var isWorkspaceVisible: Bool {
        NSApp.windows.contains { $0.identifier?.rawValue == DashboardView.windowID && $0.isVisible }
    }
}

/// The AppKit hooks SwiftUI has no scene API for. SwiftUI's own app delegate forwards these calls here, measured on
/// macOS 27.0.1 on 2026-12-16 with a probe app: applicationDockMenu, applicationShouldTerminate and
/// applicationShouldHandleReopen all reached the adaptor's delegate. Still to check by hand on macOS 15 and 26: the
/// real Dock menu, and a Dock click while only the mascot window shows.
@MainActor
final class EchoPawAppDelegate: NSObject, NSApplicationDelegate {
    var shell: AppShell?
    /// How long a power-off notice keeps the quit question away. Logout, restart and shutdown post the notice before
    /// they ask apps to quit, but a cancelled logout posts nothing, so the notice lapses on its own and the next quit in
    /// this run asks again. Two minutes covers the 60-second restart and shutdown countdown and apps quitting one after
    /// another. A real logout, restart or shutdown also names itself in its quit event, which `isSystemQuit` reads with
    /// no time limit, so a slower one still never waits on the question.
    static let powerOffGrace = Duration.seconds(120)
    /// When the last power-off notice arrived, or nil.
    private var powerOffNoticeAt: ContinuousClock.Instant?
    private let now: () -> ContinuousClock.Instant
    private var powerOffObserver: NSObjectProtocol?
    /// The Dock keeps only a weak link to item targets, so the menu's actions stay alive here.
    private var dockMenu: DockMenu?

    override init() {
        now = { ContinuousClock.now }
        super.init()
    }

    /// For tests, which move the clock instead of waiting.
    init(now: @escaping () -> ContinuousClock.Instant) {
        self.now = now
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        powerOffObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemWillPowerOff() }
        }
        shell?.stopShortcut.start()
        // The guard starts noting when each click reaches the app, so even the first press knows a leftover click.
        _ = DoubleClickGuard.shared
    }

    func systemWillPowerOff() {
        powerOffNoticeAt = now()
    }

    /// True for `powerOffGrace` after a power-off notice.
    private var systemIsEnding: Bool {
        guard let powerOffNoticeAt else { return false }
        return powerOffNoticeAt.duration(to: now()) < Self.powerOffGrace
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        guard let shell else { return nil }
        let menu = DockMenu(shell: shell)
        dockMenu = menu
        return menu.make()
    }

    /// A Dock click opens the workspace whenever it is not showing. AppKit may count the mascot panel as a visible
    /// window (not measured), and then a click would do nothing while the character is on stream.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let shell, !shell.isWorkspaceVisible, let open = shell.openWorkspace else { return true }
        open()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        terminateReply(for: NSAppleEventManager.shared().currentAppleEvent) { $0.ask() }
    }

    /// Asks through `ask` only when something is live and the quit is the streamer's own.
    func terminateReply(for event: NSAppleEventDescriptor?,
                        ask: (QuitQuestion) -> Bool) -> NSApplication.TerminateReply {
        guard let shell else { return .terminateNow }
        let question = QuitQuestion(mascotVisible: shell.session.isCaptureVisible, listening: shell.mic.state != .off)
        let systemQuit = systemIsEnding || QuitQuestion.isSystemQuit(event)
        guard question.isNeeded, !shell.isResetting, !systemQuit else { return .terminateNow }
        return ask(question) ? .terminateNow : .terminateCancel
    }
}

/// The Dock menu, a second path to Emergency stop while OBS or a game is in front. The Dock hides behind a full-screen
/// game, so it adds a path and guarantees nothing. It has no Resume, which stays in the banner and the Session menu.
@MainActor
final class DockMenu: NSObject {
    private let shell: AppShell

    init(shell: AppShell) {
        self.shell = shell
    }

    /// Built fresh each time the Dock asks, so titles and dimming match the session right now.
    func make() -> NSMenu {
        let session = shell.session
        let menu = NSMenu()
        menu.autoenablesItems = false
        add("Emergency Stop", #selector(stop), enabled: !session.isStopped, to: menu)
        menu.addItem(.separator())
        add(session.captureMenuTitle, #selector(toggleMascotWindow),
            enabled: session.character != nil && !session.isStopped && !shell.isResetting, to: menu)
        add(session.muteMenuTitle, #selector(toggleMute), enabled: !session.isStopped && !shell.isResetting, to: menu)
        menu.addItem(.separator())
        add("Open EchoPaw", #selector(openWorkspace), enabled: true, to: menu)
        return menu
    }

    private func add(_ title: String, _ action: Selector, enabled: Bool, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        menu.addItem(item)
    }

    @objc private func stop() { shell.session.emergencyStop() }
    @objc private func toggleMascotWindow() { shell.session.toggleCapture() }
    @objc private func toggleMute() { shell.session.toggleMute() }

    /// The shell's action also brings EchoPaw forward.
    @objc private func openWorkspace() { shell.openWorkspace?() }
}

/// The question before quitting while the character is in the mascot window or the microphone is listening.
/// Command-Q on the wrong app mid-stream would otherwise take the character off stream. Cancel answers both Return
/// and Escape. Reset, logout, restart and shutdown never ask.
struct QuitQuestion {
    let mascotVisible: Bool
    let listening: Bool

    var isNeeded: Bool { mascotVisible || listening }

    static let title = "Quit EchoPaw?"
    static let cancelTitle = "Cancel"
    static let quitTitle = "Quit"

    var message: String {
        switch (mascotVisible, listening) {
        case (true, true):
            "The mascot window is open and the microphone is listening. Quitting closes the mascot window, so OBS "
                + "stops showing your character, and stops listening."
        case (true, false):
            "The mascot window is open. Quitting closes it, so OBS stops showing your character."
        default:
            "The microphone is listening. Quitting stops it."
        }
    }

    /// Cancel comes first, so it is the default button and Return chooses it. Quit has no key.
    @MainActor
    func makeAlert() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = Self.title
        alert.informativeText = message
        // NSAlert gives a first button titled Cancel the Escape key and no default button, measured 2026-12-16, so
        // set Return here and let `ask()` route Escape.
        alert.addButton(withTitle: Self.cancelTitle).keyEquivalent = "\r"
        alert.addButton(withTitle: Self.quitTitle).keyEquivalent = ""
        return alert
    }

    /// True when the streamer chose Quit. Quit can come from the Dock menu or the menu bar item while OBS is in front,
    /// and `runModal` does not bring the app forward, so EchoPaw comes forward first or the question would wait behind
    /// OBS where the streamer cannot see it. Both steps are parameters so a test can check their order.
    @MainActor
    func ask(activate: () -> Void = { NSApp.activate() },
             run: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) -> Bool {
        let alert = makeAlert()
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard Self.isEscape(event), event.window === alert.window else { return event }
            alert.buttons.first?.performClick(nil)
            return nil
        }
        defer { escape.map(NSEvent.removeMonitor) }
        activate()
        return run(alert) == .alertSecondButtonReturn
    }

    static func isEscape(_ event: NSEvent) -> Bool {
        event.type == .keyDown && event.keyCode == UInt16(kVK_Escape)
            && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
    }

    /// True when logout, restart, shutdown or a system Quit All sent the quit. These must never wait on a question.
    static func isSystemQuit(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == AEEventClass(kCoreEventClass),
              event.eventID == AEEventID(kAEQuitApplication) else { return false }
        let keyword = AEKeyword(kAEQuitReason)
        guard let reason = event.attributeDescriptor(forKeyword: keyword) ?? event.paramDescriptor(forKeyword: keyword)
        else { return false }
        let systemReasons: Set<OSType> = [OSType(kAEQuitAll), OSType(kAELogOut), OSType(kAEReallyLogOut),
                                          OSType(kAEShowRestartDialog), OSType(kAERestart),
                                          OSType(kAEShowShutdownDialog), OSType(kAEShutDown)]
        return systemReasons.contains(reason.enumCodeValue)
    }
}

/// Hands the scene's open window action to the shell, so the Dock menu and a Dock click can open the workspace.
struct ShareOpenWorkspace: ViewModifier {
    let shell: AppShell
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            shell.openWorkspace = { [openWindow] in
                openWindow(id: DashboardView.windowID)
                NSApp.activate()
            }
        }
    }
}
