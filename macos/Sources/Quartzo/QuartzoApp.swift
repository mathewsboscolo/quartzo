import AppKit
import SwiftUI

@main
struct QuartzoApp: App {
    @NSApplicationDelegateAdaptor private var quitGuard: QuitGuard
    private var store: Store { quitGuard.store }

    var body: some Scene {
        Window("Quartzo", id: "main") {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 860, minHeight: 600)
        }
        .defaultSize(width: 1000, height: 700)
        .windowStyle(.hiddenTitleBar)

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
    @State private var section: Section

    init(initial: Section = .focus) {
        _section = State(initialValue: initial)
    }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(section: $section)
                .frame(width: 216)
            Rectangle().fill(Theme.border).frame(width: 1)
            ScrollView {
                VStack(spacing: 0) {
                    UpdateBanner()
                        .padding(.top, store.serviceOutdated ? 8 : 0)
                    Group {
                        switch section {
                        case .focus: FocusView()
                        case .blocks: BlockListView()
                        case .schedules: SchedulesView()
                        case .stats: StatsView()
                        }
                    }
                    .padding(.vertical, 28)
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 36)
                .padding(.top, 16)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            .overlay(alignment: .bottom) { ToastView() }
        }
        .background(AppBackground())
        .ignoresSafeArea()
        .overlay { if store.daemonDown { DaemonDownView() } }
        .onAppear { NSApp.activate(ignoringOtherApps: true) }
        .task { if Snapshot.directory != nil { await Snapshot.run(store: store) } }
    }
}

struct Sidebar: View {
    @Binding var section: Section
    @Namespace private var ns

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Gem(size: 24)
                Text("Quartzo").font(.system(size: 17, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .padding(.top, 52)
            .padding(.bottom, 26)

            VStack(spacing: 4) {
                ForEach(Section.allCases) { s in
                    item(s)
                }
            }
            .padding(.horizontal, 12)

            Spacer()
            StatusPill().padding(14)
        }
        .frame(maxHeight: .infinity)
        .background(.black.opacity(0.22))
    }

    private func item(_ s: Section) -> some View {
        let selected = section == s
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { section = s }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: s.icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(selected ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(.secondary))
                    .frame(width: 20)
                Text(s.title)
                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .primary : .secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.white.opacity(0.07))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Theme.gradient).frame(width: 3, height: 16).offset(x: -1)
                        }
                        .matchedGeometryEffect(id: "selection", in: ns)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                VStack(alignment: .leading, spacing: 1) {
                    Text("Quartzo was updated").font(.system(size: 13, weight: .semibold))
                    Text("Update the background service to finish (asks for your password).")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .help("Service \(store.status?.version ?? "unknown") · app \(Service.appVersion)")
                Spacer()
                Button(store.serviceBusy ? "Updating…" : "Update service") {
                    Task { await store.installService() }
                }
                .disabled(store.serviceBusy)
                .buttonStyle(ChipStyle(selected: true))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.violet.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.violet.opacity(0.3)))
        }
    }
}
