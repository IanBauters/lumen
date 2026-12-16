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
                Divider()
                Button(T("Export for player…", "Exporteren voor speler…")) { model.exportForPlayer() }
                    .keyboardShortcut("e")
                    .disabled(model.show == nil)
            }
            CommandMenu(T("Show", "Show")) {
                Button(T("Show page", "Show-pagina")) { model.page = .show }
                    .keyboardShortcut("1")
                    .disabled(model.show == nil)
                Divider()
                Button("GO") { model.go() }
                    .disabled(model.show == nil || model.page != .show)
                Button("STOP") { model.stopAudio() }
                    .disabled(model.show == nil)
                Button("Blackout") { model.toggleBlackout() }
                    .keyboardShortcut("b")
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
        installKeys()
    }

    /// Space = GO and Esc = STOP on the Show page, so the mouse stays free for the on-screen controller.
    private var keyMonitor: Any?
    private func installKeys() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let model = AppModel.shared
            guard model.show != nil, model.page == .show,
                  event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return event }
            // Leave typing alone
            if let responder = event.window?.firstResponder, responder is NSText { return event }
            // Only the main window, not sheets or panels
            if let w = event.window, w.isSheet || w is NSPanel { return event }
            switch event.keyCode {
            case 49:            // space
                if !event.isARepeat { model.go() }
                return nil
            case 53:            // esc
                if !event.isARepeat { model.stopAudio() }
                return nil
            default:
                return event
            }
        }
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
