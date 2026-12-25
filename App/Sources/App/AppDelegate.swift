import AppKit

/// Closing the window quits. During setup, the app waits for it to finish, and Quit asks first.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var library: Library?
    private var controllers: ControllerInput?

    func attach(_ library: Library) {
        guard self.library == nil else { return }
        self.library = library
        controllers = ControllerInput(library: library)
        // Another open copy of the launcher may be in the middle of setup.
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if copies.count <= 1 { library.recoverInterruptedSetup() }
        library.onSetupFinished = {
            if !NSApp.windows.contains(where: \.isVisible) { NSApp.terminate(nil) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { library?.isSettingUp != true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard library?.isSettingUp == true else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Setup is still copying files"
        alert.informativeText = "If you quit now, you’ll need to run Setup again."
        alert.addButton(withTitle: "Keep Working")
        alert.addButton(withTitle: "Quit Anyway")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}
