import AppKit
import Observation
import SwiftUI

struct Toast: Equatable {
    let id = UUID()
    let message: String
    let isError: Bool
}

@MainActor
@Observable
final class Store {
    var status: Status?
    var history: [Entry] = []
    var daemonDown = false
    var toast: Toast?
    var now = Date()
    var serviceBusy = false
    let installedApps = AppCatalog.installedApps()

    @ObservationIgnored private var lastSeenBlockSeq: UInt64?
    @ObservationIgnored private var wasActive = false
    @ObservationIgnored private let shield = ShieldController()
    @ObservationIgnored private let browserGuard = BrowserGuard()
    @ObservationIgnored private let sync = SyncBridge()
    var syncState: SyncBridge.State = .waiting

    init() {
        syncState = sync.state
        browserGuard.onDenied = { [weak self] message in self?.show(message, isError: true) }
        Task { await self.run() }
    }

    private func run() async {
        await loadHistory()
        var tick = 0
        while !Task.isCancelled {
            now = Date()
            await send(Request(cmd: "status"), quiet: true)
            browserGuard.tick(status: status, now: now)
            if tick % 10 == 0 {
                await sync.tick(store: self)
                syncState = sync.state
            }
            tick += 1
            if tick % 60 == 0 { await loadHistory() }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    @discardableResult
    func send(_ request: Request, quiet: Bool = false) async -> Bool {
        do {
            let st = try await Task.detached { try Client.call(request) }.value
            daemonDown = false
            apply(st)
            return true
        } catch ClientError.daemonDown {
            daemonDown = true
            return false
        } catch {
            if !quiet { show(error.localizedDescription, isError: true) }
            return false
        }
    }

    func loadHistory() async {
        if let st = try? await Task.detached(operation: { try Client.call(Request(cmd: "history")) }).value {
            history = st.history ?? []
        }
    }

    private func apply(_ st: Status) {
        status = st
        if wasActive && !st.active {
            shield.hide()
            Task { await loadHistory() }
        }
        wasActive = st.active

        let seq = st.blockSeq ?? 0
        if let seen = lastSeenBlockSeq, seq != seen, seq > 0, st.active {
            shield.show(app: st.lastBlocked ?? "This app", store: self)
        }
        lastSeenBlockSeq = seq
    }

    func show(_ message: String, isError: Bool = false) {
        let t = Toast(message: message, isError: isError)
        toast = t
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if toast?.id == t.id { toast = nil }
        }
    }

    var serviceOutdated: Bool {
        guard let status, Service.bundledDaemon != nil, Service.appVersion != "dev" else { return false }
        guard let running = status.version, !running.isEmpty else { return true }
        return running != "dev" && running != Service.appVersion
    }

    func installService() async {
        serviceBusy = true
        defer { serviceBusy = false }
        do {
            try await Service.install()
            show("Quartzo service \(Service.appVersion) is running.")
            await send(Request(cmd: "status"), quiet: true)
        } catch ServiceError.canceled {
        } catch {
            show(error.localizedDescription, isError: true)
        }
    }

    func uninstallService() async {
        serviceBusy = true
        defer { serviceBusy = false }
        do {
            try await Service.uninstall()
            show("Quartzo service removed.")
        } catch ServiceError.canceled {
        } catch {
            show(error.localizedDescription, isError: true)
        }
    }

    func act(_ request: Request) {
        Task { await send(request) }
    }

    func start(minutes: Int, mode: Mode, name: String) async -> Bool {
        guard let st = status else { return false }
        if st.siteList.isEmpty && st.appList.isEmpty {
            show("Your block list is empty. Add something under Block list.", isError: true)
            return false
        }
        return await send(Request(cmd: "start", minutes: minutes, mode: mode.rawValue, name: name))
    }

    var stats: FocusStats { FocusStats(history: history, status: status, now: now) }

    var isLocked: Bool { status?.active == true && status?.sessionMode == .deep }

    var nextSchedule: (name: String, at: Date)? {
        let cal = Calendar.current
        var best: (name: String, at: Date)?
        for sc in status?.scheduleList ?? [] where sc.enabled {
            let parts = sc.start.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2 else { continue }
            for offset in 0..<8 {
                guard let day = cal.date(byAdding: .day, value: offset, to: now),
                      let at = cal.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day),
                      at > now,
                      sc.days.contains(cal.component(.weekday, from: at) - 1) else { continue }
                if best == nil || at < best!.at { best = (sc.name, at) }
                break
            }
        }
        return best
    }
}

struct DayFocus: Identifiable {
    let date: Date
    let focus: TimeInterval
    var id: Date { date }
}

struct FocusStats {
    var today: TimeInterval = 0
    var week: TimeInterval = 0
    var completed = 0
    var total = 0
    var streak = 0
    var days: [DayFocus] = []

    init(history: [Entry], status: Status?, now: Date) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let weekAgo = cal.date(byAdding: .day, value: -6, to: today)!
        var perDay: [Date: TimeInterval] = [:]
        for e in history {
            let f = e.focus
            perDay[cal.startOfDay(for: e.startedAt), default: 0] += f
            if e.startedAt >= today { self.today += f }
            if e.startedAt >= weekAgo {
                week += f
                total += 1
                if e.completed { completed += 1 }
            }
        }
        if let st = status, st.active, let started = st.startedAt {
            let f = max(now.timeIntervalSince(started), 0)
            self.today += f
            week += f
            perDay[today, default: 0] += f
        }
        var day = (perDay[today] ?? 0) >= 60 ? today : cal.date(byAdding: .day, value: -1, to: today)!
        while (perDay[day] ?? 0) >= 60 {
            streak += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        days = (0..<7).map { i in
            let d = cal.date(byAdding: .day, value: i, to: weekAgo)!
            return DayFocus(date: d, focus: perDay[d] ?? 0)
        }
    }

    var completionRate: Int? { total > 0 ? completed * 100 / total : nil }
}

enum AppCatalog {
    static var searchDirs: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities"]
            .map { URL(fileURLWithPath: $0) } + [home.appendingPathComponent("Applications")]
    }

    static func installedApps() -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for dir in searchDirs {
            let items = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
            for item in items where item.hasSuffix(".app") {
                let name = String(item.dropLast(4))
                if seen.insert(name.lowercased()).inserted { names.append(name) }
            }
        }
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func url(for app: String) -> URL? {
        if app.hasPrefix("/") { return URL(fileURLWithPath: app) }
        for dir in searchDirs {
            let url = dir.appendingPathComponent(app + ".app")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    @MainActor private static var icons: [String: NSImage] = [:]

    @MainActor static func icon(for app: String) -> NSImage? {
        if let cached = icons[app] { return cached }
        guard let url = url(for: app) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        icons[app] = image
        return image
    }
}
