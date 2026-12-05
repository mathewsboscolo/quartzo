import Foundation
import Security

@MainActor
final class SyncBridge {
    enum State: Equatable {
        case off(String)
        case waiting
        case synced(Date)
        case failed(String)

        var label: String {
            switch self {
            case .off(let why): "iCloud sync off: \(why)"
            case .waiting: "iCloud sync starting…"
            case .synced(let at): "Synced with iCloud at \(Fmt.hhmm(at))"
            case .failed(let why): "iCloud sync error: \(why)"
            }
        }
    }

    private(set) var state: State
    private let cloud: CloudSync?
    private var ledger = SyncLedger.load()
    private var running = false
    private let linkKey = "quartzo.sync.link"

    init() {
        if Self.hasCloudKitEntitlement {
            cloud = CloudSync()
            state = .waiting
        } else {
            cloud = nil
            state = .off("this build is not signed for iCloud")
        }
    }

    static var hasCloudKitEntitlement: Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        return SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil) != nil
    }

    func tick(store: Store) async {
        guard let cloud, !running, let status = store.status else { return }
        running = true
        defer { running = false }
        guard await cloud.accountAvailable() else {
            state = .off("sign in to iCloud in System Settings")
            return
        }
        do {
            let remote = try await cloud.fetch()
            let me = SyncDevice.id
            let now = Date()

            let content = SyncContent(sites: status.siteList, schedules: status.scheduleList.map(SyncSchedule.init))
            switch ledger.decideConfig(local: content, remote: remote.config, me: me) {
            case .nothing: break
            case .apply(let remoteContent): await apply(remoteContent, over: content, store: store)
            case .push(let local): try await cloud.save(SyncConfig(content: local, updatedAt: now, device: me))
            }

            switch ledger.decideSession(local: localSession(status, me: me, now: now), remote: remote.session, me: me, now: now) {
            case .nothing: break
            case .push(let session): try await cloud.save(session)
            case .start(let session):
                let ok = await store.send(Request(cmd: "start", mode: session.mode, name: session.name,
                                                  until: ISO8601DateFormatter().string(from: session.endsAt)), quiet: true)
                if ok, let started = store.status?.startedAt {
                    UserDefaults.standard.set(["start": started.timeIntervalSince1970, "id": session.id], forKey: linkKey)
                } else {
                    ledger.startFailed()
                }
            case .stop:
                await store.send(Request(cmd: "stop", remote: true), quiet: true)
            }
            ledger.save()
            state = .synced(now)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func localSession(_ status: Status, me: String, now: Date) -> SyncSession? {
        guard status.active, status.scheduleId == nil, let start = status.startedAt, let end = status.endsAt else { return nil }
        var id = "mac-\(Int(start.timeIntervalSince1970))-\(me.prefix(8))"
        if let link = UserDefaults.standard.dictionary(forKey: linkKey),
           let linkedStart = link["start"] as? Double, abs(linkedStart - start.timeIntervalSince1970) < 1,
           let linkedID = link["id"] as? String {
            id = linkedID
        }
        return SyncSession(id: id, active: true, mode: status.mode ?? Mode.normal.rawValue, name: status.name ?? "",
                           startedAt: start, endsAt: end, updatedAt: now, device: me)
    }

    private func apply(_ remote: SyncContent, over local: SyncContent, store: Store) async {
        let have = Set(local.sites), want = Set(remote.sites)
        for site in want.subtracting(have).sorted() {
            await store.send(Request(cmd: "add", kind: "site", value: site), quiet: true)
        }
        for site in have.subtracting(want).sorted() {
            await store.send(Request(cmd: "remove", kind: "site", value: site), quiet: true)
        }
        let current = Dictionary(local.schedules.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for schedule in remote.schedules where current[schedule.id] != schedule {
            await store.send(Request(cmd: "schedule_save", schedule: Schedule(schedule)), quiet: true)
        }
        let remoteIDs = Set(remote.schedules.map(\.id))
        for id in current.keys where !remoteIDs.contains(id) {
            await store.send(Request(cmd: "schedule_remove", value: id), quiet: true)
        }
    }
}

extension SyncSchedule {
    init(_ s: Schedule) {
        self.init(id: s.id, name: s.name, days: s.days, start: s.start, end: s.end, mode: s.mode, enabled: s.enabled)
    }
}

extension Schedule {
    init(_ s: SyncSchedule) {
        self.init(id: s.id, name: s.name, days: s.days, start: s.start, end: s.end, mode: s.mode, enabled: s.enabled)
    }
}
