import AppKit
import SwiftUI

@main
struct QuartzoApp: App {
    @State private var store = Store()

    var body: some Scene {
        Window("Quartzo", id: "main") {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 860, minHeight: 600)
        }
        .defaultSize(width: 1000, height: 700)
        .windowToolbarStyle(.unified(showsTitle: false))

        MenuBarExtra {
            MenuBarView()
                .environment(store)
                .preferredColorScheme(.dark)
        } label: {
            MenuBarLabel().environment(store)
        }
        .menuBarExtraStyle(.window)
    }
}

enum Section: String, CaseIterable, Identifiable {
    case focus, blocks, schedules, stats
    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: "Focus"
        case .blocks: "Block list"
        case .schedules: "Schedules"
        case .stats: "Stats"
        }
    }

    var icon: String {
        switch self {
        case .focus: "scope"
        case .blocks: "nosign"
        case .schedules: "calendar"
        case .stats: "chart.bar.fill"
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var section: Section?

    init(initial: Section = .focus) {
        _section = State(initialValue: initial)
    }

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $section) { s in
                Label(s.title, systemImage: s.icon).tag(s)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 240)
            .safeAreaInset(edge: .top) {
                HStack(spacing: 10) {
                    Gem(size: 22)
                    Text("Quartzo").font(.system(size: 16, weight: .semibold))
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
            .safeAreaInset(edge: .bottom) {
                StatusPill().padding(12)
            }
        } detail: {
            ZStack {
                AppBackground()
                ScrollView {
                    UpdateBanner()
                        .frame(maxWidth: 760)
                        .padding(.horizontal, 32)
                        .padding(.top, store.serviceOutdated ? 20 : 0)
                    Group {
                        switch section ?? .focus {
                        case .focus: FocusView()
                        case .blocks: BlockListView()
                        case .schedules: SchedulesView()
                        case .stats: StatsView()
                        }
                    }
                    .frame(maxWidth: 760)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                }
            }
            .overlay(alignment: .bottom) { ToastView() }
            .overlay { if store.daemonDown { DaemonDownView() } }
        }
        .onAppear { NSApp.activate(ignoringOtherApps: true) }
        .task { if Snapshot.directory != nil { await Snapshot.run(store: store) } }
    }
}

struct StatusPill: View {
    @Environment(Store.self) private var store

    var body: some View {
        let st = store.status
        let now = store.now
        let (label, color, time): (String, Color, String) = {
            guard let st, st.active else { return ("Ready", .gray, "") }
            if st.onBreak(now), let until = st.breakUntil {
                return ("Break", Theme.amber, Fmt.clock(until.timeIntervalSince(now)))
            }
            return ("Focusing", Theme.teal, Fmt.clock(st.remaining(now)))
        }()
        HStack(spacing: 9) {
            Circle().fill(color).frame(width: 8, height: 8).shadow(color: color, radius: st?.active == true ? 5 : 0)
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(time).monospacedDigit()
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border))
    }
}

struct ToastView: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let t = store.toast {
            Text(t.message)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(t.isError ? Color(red: 0.16, green: 0.1, blue: 0.12) : Color(red: 0.08, green: 0.15, blue: 0.13),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder((t.isError ? Theme.danger : Theme.teal).opacity(0.35)))
                .padding(.bottom, 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(t.id)
        }
    }
}

struct DaemonDownView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ZStack {
            Theme.background.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 12) {
                Gem(size: 60)
                Text("Set up Quartzo").font(.title2.weight(.semibold))
                Text("Quartzo blocks sites and apps with a small background service that keeps running even if you quit the app. Installing it needs your admin password once.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                if Service.bundledDaemon != nil {
                    Button(store.serviceBusy ? "Installing…" : "Install service") {
                        Task { await store.installService() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(width: 220)
                    .disabled(store.serviceBusy)
                    .padding(.top, 6)
                } else {
                    Text("Run `sudo quartzo install` and this window will come back on its own.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(40)
        }
    }
}

struct UpdateBanner: View {
    @Environment(Store.self) private var store

    var body: some View {
        if store.serviceOutdated {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.violet)
                Text("The background service is \(store.status?.version.map { "version \($0)" } ?? "an older version"); this app is \(Service.appVersion).")
                    .font(.system(size: 12.5))
                Spacer()
                Button(store.serviceBusy ? "Updating…" : "Update service") {
                    Task { await store.installService() }
                }
                .disabled(store.serviceBusy)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.violet.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.violet.opacity(0.3)))
        }
    }
}
