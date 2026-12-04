import AppKit
import SwiftUI

struct BlockListView: View {
    enum Kind: String, CaseIterable, Identifiable {
        case sites, apps
        var id: String { rawValue }
        var title: String { self == .sites ? "Sites" : "Apps" }
        func title(count: Int) -> String { count > 0 ? "\(title) · \(count)" : title }
        var request: String { self == .sites ? "site" : "app" }
    }

    @Environment(Store.self) private var store
    @State private var kind: Kind = .sites
    @State private var input = ""

    private static let suggestedSites = ["youtube.com", "instagram.com", "tiktok.com", "x.com", "reddit.com", "facebook.com",
                                         "netflix.com", "twitch.tv", "linkedin.com", "news.google.com"]
    private static let suggestedApps = ["Slack", "Discord", "WhatsApp", "Telegram", "Messages", "Mail", "Steam", "Spotify", "TV", "Music"]

    var body: some View {
        let items = kind == .sites ? (store.status?.siteList ?? []) : (store.status?.appList ?? [])
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "Block list", subtitle: "What stays out while you focus.") {
                SegmentedChips(options: [
                    (Kind.sites, Kind.sites.title(count: store.status?.siteList.count ?? 0)),
                    (Kind.apps, Kind.apps.title(count: store.status?.appList.count ?? 0)),
                ], selection: $kind)
            }

            Card {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        TextField(kind == .sites ? "youtube.com" : "App name, e.g. Slack", text: $input)
                            .textFieldStyle(.plain)
                            .padding(10)
                            .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.border))
                            .onSubmit { add(input) }
                        Button("Add") { add(input) }
                            .buttonStyle(ChipStyle(selected: true))
                        if kind == .apps {
                            Button("Choose…", action: chooseApp)
                                .buttonStyle(ChipStyle(selected: false))
                        }
                    }

                    let suggestions = suggestions(excluding: items)
                    if !suggestions.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(suggestions, id: \.self) { s in
                                Button("+ \(s)") { add(s) }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 4)
                                    .overlay(Capsule().strokeBorder(Theme.border, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                            }
                        }
                    }

                    if items.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: kind == .sites ? "globe" : "app.dashed")
                                .font(.system(size: 26, weight: .light))
                                .foregroundStyle(Theme.gradient)
                            Text(kind == .sites ? "No sites on the list yet." : "No apps on the list yet.")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 34)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(items, id: \.self) { item in
                                BlockRow(item: item, isApp: kind == .apps, locked: store.isLocked) {
                                    store.act(Request(cmd: "remove", kind: kind.request, value: item))
                                }
                            }
                        }
                    }

                    Text(hint).font(.system(size: 12)).foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var hint: String {
        if store.isLocked { return "Deep focus: you can add, but not remove, until the session ends." }
        return kind == .sites
            ? "We block the domain, its www., m., mobile. and web. prefixes, and the API and CDN domains of popular sites."
            : "Blocked apps are closed as soon as they open, during sessions."
    }

    private func suggestions(excluding items: [String]) -> [String] {
        let have = Set(items.map { $0.lowercased() })
        if kind == .sites {
            return Self.suggestedSites.filter { !have.contains($0) }.prefix(8).map { $0 }
        }
        let query = input.trimmingCharacters(in: .whitespaces).lowercased()
        let pool = query.isEmpty
            ? Self.suggestedApps.filter { name in store.installedApps.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
            : store.installedApps.filter { $0.lowercased().contains(query) }
        return pool.filter { !have.contains($0.lowercased()) }.prefix(8).map { $0 }
    }

    private func add(_ value: String) {
        let v = value.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty else { return }
        Task {
            if await store.send(Request(cmd: "add", kind: kind.request, value: v)) { input = "" }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.prompt = "Block"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            add(url.deletingPathExtension().lastPathComponent)
        }
    }
}

struct BlockRow: View {
    let item: String
    let isApp: Bool
    let locked: Bool
    let remove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            ItemAvatar(item: item, isApp: isApp)
            Text(item).lineLimit(1).truncationMode(.middle)
            Spacer()
            if !locked {
                Button(action: remove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(hover ? Theme.danger : .secondary)
                .opacity(hover ? 1 : 0)
                .help("Remove")
            }
        }
        .padding(8)
        .background(Color.white.opacity(hover ? 0.06 : 0.03), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border))
        .onHover { hover = $0 }
    }
}
