import AppKit
import ServiceManagement
import SwiftUI

struct MenuBarLabel: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let st = store.status, st.active {
            let now = store.now
            if st.onBreak(now), let until = st.breakUntil {
                Image(systemName: "pause.fill")
                Text(Fmt.clock(until.timeIntervalSince(now))).monospacedDigit()
            } else {
                Image(systemName: "diamond.fill")
                Text(Fmt.clock(st.remaining(now))).monospacedDigit()
            }
        } else {
            Image(systemName: store.daemonDown ? "exclamationmark.triangle" : "diamond")
        }
    }
}

struct MenuBarView: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow
    @State private var mode: Mode = .normal
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Gem(size: 20)
                Text("Quartzo").font(.system(size: 15, weight: .semibold))
                Spacer()
                StatusPill().fixedSize()
            }

            if store.daemonDown {
                Text("The background service is not installed yet.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                if Service.bundledDaemon != nil {
                    Button(store.serviceBusy ? "Installing…" : "Install service") {
                        Task { await store.installService() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(store.serviceBusy)
                }
            } else if let st = store.status, st.active {
                activeSession(st)
            } else {
                quickStart
            }

            Divider()

            Label(store.syncState.label, systemImage: "icloud")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack {
                Toggle("Open at login", isOn: $openAtLogin)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                    .onChange(of: openAtLogin) { _, on in setLoginItem(on) }
                Spacer()
                Button("Open Quartzo") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .buttonStyle(ChipStyle(selected: true))
                Menu {
                    if store.serviceOutdated {
                        Button("Update service") { Task { await store.installService() } }
                    }
                    Button("Uninstall service…") { Task { await store.uninstallService() } }
                        .disabled(store.daemonDown || store.isLocked)
                    Divider()
                    Button(store.status?.active == true ? "Quit Quartzo (after the session)" : "Quit Quartzo") {
                        NSApp.terminate(nil)
                    }
                    .disabled(store.status?.active == true)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .font(.system(size: 12))
        }
        .padding(16)
        .frame(width: 340)
        .background(AppBackground())
    }

    @ViewBuilder
    private func activeSession(_ st: Status) -> some View {
        let now = store.now
        let onBreak = st.onBreak(now)
        VStack(alignment: .leading, spacing: 10) {
            Text(onBreak ? "Break" : (st.name?.isEmpty == false ? st.name! : "Focusing"))
                .font(.system(size: 15, weight: .semibold))
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.clock(onBreak ? (st.breakUntil ?? now).timeIntervalSince(now) : st.remaining(now)))
                    .font(.system(size: 34, weight: .thin))
                    .monospacedDigit()
                Spacer()
                if let end = st.endsAt {
                    Text("until \(Fmt.hhmm(end)) · \(st.sessionMode.label)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            if let start = st.startedAt, let end = st.endsAt {
                GradientBar(progress: now.timeIntervalSince(start) / max(end.timeIntervalSince(start), 1),
                            tint: onBreak ? Theme.amber : nil)
            }
            SessionControls()
        }
    }

    private var quickStart: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Quick start")
            SegmentedChips(options: Mode.allCases.map { ($0, $0.title) }, selection: $mode, expand: true)
            HStack(spacing: 8) {
                ForEach([25, 50, 90], id: \.self) { m in
                    Button(Fmt.minutesLabel(m)) {
                        Task { await store.start(minutes: m, mode: mode, name: "") }
                    }
                    .buttonStyle(GhostButtonStyle())
                }
            }
            if let next = store.nextSchedule {
                Text("Next schedule: \(next.name) at \(Fmt.hhmm(next.at))")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func setLoginItem(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            store.show("Could not change the login item: \(error.localizedDescription)", isError: true)
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
