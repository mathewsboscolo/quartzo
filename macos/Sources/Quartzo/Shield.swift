import AppKit
import SwiftUI

@MainActor
final class ShieldController {
    private var window: NSWindow?

    func show(app: String, store: Store) {
        let view = ShieldView(app: app) { [weak self] in self?.hide() }
            .environment(store)
            .preferredColorScheme(.dark)
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 540),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window = w
        }
        window?.contentView = NSHostingView(rootView: view)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func hide() {
        window?.orderOut(nil)
    }
}

struct ShieldView: View {
    let app: String
    let close: () -> Void
    @Environment(Store.self) private var store
    @State private var quote = Quotes.all.randomElement()!

    var body: some View {
        let st = store.status
        VStack(spacing: 0) {
            Gem(size: 92, glowing: true)
                .padding(.bottom, 26)
            Text("\(app) is blocked")
                .font(.system(size: 22, weight: .semibold))
            Text("You are in a focus session.")
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            Text(Fmt.clock(st?.remaining(store.now) ?? 0))
                .font(.system(size: 44, weight: .thin))
                .monospacedDigit()
                .padding(.top, 18)
            if let end = st?.endsAt {
                Text([st?.name, "free at \(Fmt.hhmm(end))"].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Text("“\(quote.text)”").italic()
                Text(quote.author).font(.caption).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 360)
            .padding(.vertical, 24)
            Button("Back to focus", action: close)
                .buttonStyle(PrimaryButtonStyle())
                .frame(width: 200)
                .keyboardShortcut(.defaultAction)
        }
        .padding(34)
        .frame(width: 460, height: 540)
        .background(AppBackground())
    }
}

enum Quotes {
    struct Quote { let text: String; let author: String }

    static let all = [
        Quote(text: "Where your attention goes, your life goes.", author: "proverb"),
        Quote(text: "Focus means saying no to a thousand good ideas.", author: "attributed to Steve Jobs"),
        Quote(text: "It is not that we have a short time to live, but that we waste a lot of it.", author: "Seneca"),
        Quote(text: "The secret of getting ahead is getting started.", author: "attributed to Mark Twain"),
        Quote(text: "Do one thing at a time, and do it well.", author: "proverb"),
        Quote(text: "Small steps every day add up to long journeys.", author: "proverb"),
    ]
}
