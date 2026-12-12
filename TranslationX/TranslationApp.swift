import AppKit
import SwiftUI

@main
struct TranslationApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            Color.clear
                .frame(width: 1, height: 1)
                .onAppear {
                    appDelegate.closeLaunchWindow()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = AppSettings()
    let session = TranslatorSession()
    let speech = SpeechService()
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusBar = StatusBarController(settings: settings, session: session, speech: speech)
        closeLaunchWindow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func closeLaunchWindow() {
        DispatchQueue.main.async {
            for window in NSApp.windows where window.frame.width <= 20 && window.frame.height <= 20 {
                window.alphaValue = 0
                window.orderOut(nil)
            }
        }
    }
}

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let speech: SpeechService

    init(settings: AppSettings, session: TranslatorSession, speech: SpeechService) {
        self.speech = speech
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        popover = NSPopover()
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "translate", accessibilityDescription: "翻译")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.setAccessibilityLabel("TranslationX")
            button.toolTip = "TranslationX"
            button.target = self
            button.action = #selector(handleClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let panel = TranslatorPanel(settings: settings, session: session, speech: speech)
        popover.behavior = .transient
        popover.animates = false
        popover.contentSize = NSSize(width: 420, height: 560)
        popover.contentViewController = NSHostingController(rootView: panel)
        popover.delegate = self
    }

    @objc private func handleClick(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(sender)
            showQuitMenu()
            return
        }
        togglePopover()
    }

    private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate()
        }
    }

    private func showQuitMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        let quit = NSMenuItem(
            title: "退出",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quit.target = NSApp
        menu.addItem(quit)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height), in: button)
    }

    func popoverDidClose(_ notification: Notification) {
        speech.stop()
    }
}
