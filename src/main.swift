import AppKit
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate {
    let model = Model()
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 500),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Limbus Launcher"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: ContentView(model: model))
        window.center()
        model.start()

        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            // Renders the window's own view to a PNG for checking the layout.
            window.orderFrontRegardless()
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                let view = self.window.contentView!
                if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
                }
                print("installed=\(self.model.installedVersion ?? "none") store=\(self.model.storeVersion ?? "none") ipa=\(self.model.ipaVersion ?? "none") broken=\(self.model.brokenLinks()) playcover=\(self.model.playCover?.path ?? "none") news=\(self.model.news.count)")
                NSApp.terminate(nil)
            }
            return
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        model.log("launcher opened")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !model.busy { return .terminateNow }
        model.message = "Still moving game data. Quit after it finishes."
        return .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) { model.stop() }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)

let menu = NSMenu()
let appItem = NSMenuItem()
menu.addItem(appItem)
let appMenu = NSMenu()
appMenu.addItem(withTitle: "Quit Limbus Launcher", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
appItem.submenu = appMenu
app.mainMenu = menu
app.run()
