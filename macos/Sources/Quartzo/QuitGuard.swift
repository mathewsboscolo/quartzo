import AppKit

@MainActor
final class QuitGuard: NSObject, NSApplicationDelegate {
    let store = Store()
    private var systemIsShuttingDown = false
    var allowQuit = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemIsShuttingDown = true }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !allowQuit, !systemIsShuttingDown, let status = store.status, status.active else {
            return .terminateNow
        }
        let alert = NSAlert()
        alert.messageText = "Quartzo stays open during a session"
        let end = status.endsAt.map { " at \(Fmt.hhmm($0))" } ?? ""
        alert.informativeText = status.sessionMode == .deep
            ? "Deep focus is on. You can quit Quartzo when the session ends\(end)."
            : "Quartzo shows the block screens while you focus. End the session first if you want to quit."
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        return .terminateCancel
    }
}
