import FamilyControls
import Foundation
import Observation

@MainActor
@Observable
final class MobileStore {
    var state = StateStore.load()
    var now = Date()
    var authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    var toast: String?
    var syncLabel = "iCloud sync starting…"
    var pending: (action: String, at: Date)?

    @ObservationIgnored private let cloud = CloudSync()
    @ObservationIgnored private var ledger = SyncLedger.load()
    @ObservationIgnored private var syncing = false
    @ObservationIgnored private var subscribed = UserDefaults.standard.bool(forKey: "quartzo.sync.subscribed")

    static let waitDelay: TimeInterval = 15
    static let confirmWindow: TimeInterval = 60

    var session: MobileSession? { state.session }
    var isLocked: Bool { session?.isDeep == true }

    init() {
        Activities.sync(state.schedules)
        reconcile()
        Task { await loop() }
    }

    private func loop() async {
        var tick = 0
        while !Task.isCancelled {
            now = Date()
            if let s = state.session, s.endsAt <= now || (s.breakUntil.map { $0 <= now } ?? false) { reconcile() }
            if let p = pending, now.timeIntervalSince(p.at) > Self.waitDelay + Self.confirmWindow { pending = nil }
            if tick % 15 == 0 { await sync() }
            tick += 1
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func reconcile() {
        var fresh = StateStore.load()
        SessionEngine.reconcile(now: Date(), in: &fresh)
        state = fresh
        StateStore.save(state)
    }

    private func commit() {
        StateStore.save(state)
        Task { await sync() }
    }

    func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(3))
            if toast == message { toast = nil }
        }
    }

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            show("Screen Time access is needed to block apps: \(error.localizedDescription)")
        }
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    }

    func start(minutes: Int, mode: Mode, name: String) {
        guard session == nil else { return }
        guard state.hasBlocks else {
            show("Your block list is empty. Add apps or sites first.")
            return
        }
        let start = Date()
        let s = MobileSession(id: "ios-\(Int(start.timeIntervalSince1970))-\(SyncDevice.id.prefix(8))", mode: mode.rawValue,
                              name: name, startedAt: start, endsAt: start.addingTimeInterval(Double(minutes) * 60))
        SessionEngine.begin(s, in: &state)
        pending = nil
        commit()
    }

    func requestStop() { request("stop") }
    func requestBreak() { request("break") }

    func resume() {
        SessionEngine.endBreak(at: Date(), in: &state)
        commit()
    }

    func cancelPending() { pending = nil }

    var pendingReady: Bool {
        guard let p = pending else { return false }
        return now.timeIntervalSince(p.at) >= Self.waitDelay
    }

    var pendingWait: Int {
        guard let p = pending else { return 0 }
        return max(Int((Self.waitDelay - now.timeIntervalSince(p.at)).rounded(.up)), 0)
    }

    private func request(_ action: String) {
        guard let s = session else { return }
        if s.isDeep {
            show(action == "stop" ? "Deep focus: you can't stop until the end." : "Deep focus: no breaks until the end.")
            return
        }
        if Mode(s.mode) == .wait {
            guard pending?.action == action, pendingReady else {
                if pending?.action != action { pending = (action, Date()) }
                return
            }
        }
        pending = nil
        if action == "stop" {
            SessionEngine.finish(completed: false, at: Date(), in: &state)
        } else {
            SessionEngine.startBreak(minutes: 5, at: Date(), in: &state)
        }
        commit()
    }

    func addSite(_ raw: String) -> Bool {
        guard let site = Self.normalizeSite(raw) else {
            show("That doesn't look like a website.")
            return false
        }
        guard !state.sites.contains(site) else { return true }
        guard state.sites.count < Shields.maxWebDomains else {
            show("iOS can block up to \(Shields.maxWebDomains) websites.")
            return false
        }
        state.sites.append(site)
        reapply()
        commit()
        return true
    }

    func removeSite(_ site: String) {
        guard !isLocked else {
            show("Deep focus: you can't remove blocks during the session.")
            return
        }
        state.sites.removeAll { $0 == site }
        reapply()
        commit()
    }

    func setSelection(_ selection: FamilyActivitySelection) {
        let old = state.selection
        if isLocked && (!old.applicationTokens.isSubset(of: selection.applicationTokens)
                        || !old.categoryTokens.isSubset(of: selection.categoryTokens)
                        || !old.webDomainTokens.isSubset(of: selection.webDomainTokens)) {
            show("Deep focus: you can add, but not remove, until the session ends.")
            return
        }
        state.selection = selection
        reapply()
        StateStore.save(state)
    }

    func saveSchedule(_ schedule: SyncSchedule) {
        var s = schedule
        if s.id.isEmpty { s.id = UUID().uuidString.lowercased().prefix(8).description }
        if let running = session, running.isDeep, running.scheduleID == s.id {
            show("Deep focus: this schedule is running, edit it later.")
            return
        }
        if let i = state.schedules.firstIndex(where: { $0.id == s.id }) {
            state.schedules[i] = s
        } else {
            state.schedules.append(s)
        }
        Activities.sync(state.schedules)
        commit()
    }

    func removeSchedule(_ id: String) {
        if let running = session, running.isDeep, running.scheduleID == id {
            show("Deep focus: this schedule is running, change it later.")
            return
        }
        state.schedules.removeAll { $0.id == id }
        Activities.sync(state.schedules)
        commit()
    }

    private func reapply() {
        guard let s = session, !s.onBreak(Date()) else { return }
        Shields.apply(state, deep: s.isDeep)
    }

    static func normalizeSite(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = s.range(of: "://") { s = String(s[r.upperBound...]) }
        s = String(s.prefix { $0 != "/" && $0 != "?" && $0 != "#" })
        if s.hasPrefix("www.") { s.removeFirst(4) }
        guard s.contains("."), !s.hasPrefix("."), !s.hasSuffix("."), !s.contains(" ") else { return nil }
        return s
    }

    var todayFocus: TimeInterval {
        let start = Calendar.current.startOfDay(for: now)
        return state.history.filter { $0.startedAt >= start }.reduce(0) { $0 + $1.focus } + liveFocus
    }

    var weekFocus: TimeInterval {
        guard let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: now)) else { return 0 }
        return state.history.filter { $0.startedAt >= start }.reduce(0) { $0 + $1.focus } + liveFocus
    }

    private var liveFocus: TimeInterval {
        guard let s = session else { return 0 }
        return max(now.timeIntervalSince(s.startedAt) - Double(s.breakSecs) + (s.breakUntil.map { max($0.timeIntervalSince(now), 0) } ?? 0), 0)
    }

    var streak: Int {
        let cal = Calendar.current
        let days = Set(state.history.filter { $0.focus >= 60 }.map { cal.startOfDay(for: $0.startedAt) })
        var day = cal.startOfDay(for: now)
        if !days.contains(day) && session == nil { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        var count = 0
        while days.contains(day) || (count == 0 && session != nil && day == cal.startOfDay(for: now)) {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    func sync() async {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        guard await cloud.accountAvailable() else {
            syncLabel = "iCloud sync off: sign in to iCloud"
            return
        }
        do {
            if !subscribed {
                try await cloud.subscribeToChanges()
                subscribed = true
                UserDefaults.standard.set(true, forKey: "quartzo.sync.subscribed")
            }
            let remote = try await cloud.fetch()
            let me = SyncDevice.id
            let now = Date()
            state = StateStore.load()

            switch ledger.decideConfig(local: SyncContent(sites: state.sites, schedules: state.schedules), remote: remote.config, me: me) {
            case .nothing: break
            case .push(let content): try await cloud.save(SyncConfig(content: content, updatedAt: now, device: me))
            case .apply(let content):
                state.sites = isLocked ? Array(Set(content.sites).union(state.sites)).sorted() : content.sites
                state.schedules = content.schedules
                Activities.sync(state.schedules)
                reapply()
            }

            let local = state.session.flatMap { s -> SyncSession? in
                guard s.isManual else { return nil }
                return SyncSession(id: s.id, active: true, mode: s.mode, name: s.name, startedAt: s.startedAt,
                                   endsAt: s.endsAt, updatedAt: now, device: me)
            }
            switch ledger.decideSession(local: local, remote: remote.session, me: me, now: now) {
            case .nothing: break
            case .push(let s): try await cloud.save(s)
            case .start(let s):
                if state.session == nil {
                    SessionEngine.begin(MobileSession(id: s.id, mode: s.mode, name: s.name, startedAt: now, endsAt: s.endsAt), in: &state)
                } else {
                    ledger.startFailed()
                }
            case .stop:
                if state.session?.isDeep == false {
                    SessionEngine.finish(completed: false, at: now, in: &state)
                }
            }
            StateStore.save(state)
            ledger.save()
            syncLabel = "Synced with iCloud at \(Fmt.hhmm(now))"
        } catch {
            syncLabel = "iCloud sync error: \(error.localizedDescription)"
        }
    }
}
