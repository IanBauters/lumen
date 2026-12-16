import SwiftUI
import AppKit

@main
struct LumenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @ObservedObject private var model = AppModel.shared

    var body: some Scene {
        WindowGroup("Lumen") {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1100, minHeight: 720)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(T("New show…", "Nieuwe show…")) { model.newShow() }
                    .keyboardShortcut("n")
                Button(T("Open show…", "Show openen…")) { model.chooseShow() }
                    .keyboardShortcut("o")
                Button(T("Close show", "Show sluiten")) { model.closeShow() }
                    .keyboardShortcut("w", modifiers: [.command, .shift])
                    .disabled(model.show == nil)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var confirmedQuit = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        AppModel.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if confirmedQuit || AppModel.shared.show == nil { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = T("Quit Lumen?", "Lumen stoppen?")
        alert.informativeText = T("All lights controlled by Lumen will go dark.",
                                  "Alle lampen die Lumen stuurt gaan uit.")
        alert.addButton(withTitle: T("Quit", "Stoppen"))
        alert.addButton(withTitle: T("Cancel", "Annuleren"))
        if alert.runModal() == .alertFirstButtonReturn {
            confirmedQuit = true
            return .terminateNow
        }
        return .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.stop()
    }
}
