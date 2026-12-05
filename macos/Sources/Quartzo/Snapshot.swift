import AppKit
import SwiftUI

@MainActor
enum Snapshot {
    static var directory: URL? {
        ProcessInfo.processInfo.environment["QUARTZO_SNAPSHOT"].map { URL(fileURLWithPath: $0) }
    }

    static func run(store: Store) async {
        guard let dir = directory else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? await Task.sleep(for: .seconds(2.5))
        for section in Section.allCases {
            render(RootView(initial: section), size: CGSize(width: 1000, height: 700), store: store,
                   to: dir.appendingPathComponent("\(section.rawValue).png"))
        }
        render(MenuBarView().frame(width: 340), size: CGSize(width: 340, height: 330), store: store,
               to: dir.appendingPathComponent("menubar.png"))
        render(ShieldView(app: "Calculator") {}, size: CGSize(width: 460, height: 540), store: store,
               to: dir.appendingPathComponent("shield.png"))
        (NSApp.delegate as? QuitGuard)?.allowQuit = true
        NSApp.terminate(nil)
    }

    private static func render<V: View>(_ view: V, size: CGSize, store: Store, to url: URL) {
        let host = NSHostingView(rootView: view.environment(store).preferredColorScheme(.dark))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        guard let image = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(window.windowNumber),
                                                  [.boundsIgnoreFraming, .bestResolution]) else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
        window.orderOut(nil)
    }
}
