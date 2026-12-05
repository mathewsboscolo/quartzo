import Foundation

struct SyncSchedule: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var days: [Int]
    var start: String
    var end: String
    var mode: String
    var enabled: Bool

    var startMinutes: Int? { Self.minutes(start) }
    var endMinutes: Int? { Self.minutes(end) }

    static func minutes(_ clock: String) -> Int? {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }

    func window(containing now: Date, calendar: Calendar = .current) -> (start: Date, end: Date)? {
        guard let sm = startMinutes, let em = endMinutes else { return nil }
        for back in [0, 1] {
            guard let day = calendar.date(byAdding: .day, value: -back, to: now) else { continue }
            guard days.contains(calendar.component(.weekday, from: day) - 1) else { continue }
            let d = calendar.dateComponents([.year, .month, .day], from: day)
            guard let start = calendar.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: sm / 60, minute: sm % 60)),
                  let end = calendar.date(from: DateComponents(year: d.year, month: d.month, day: (d.day ?? 1) + (em <= sm ? 1 : 0),
                                                               hour: em / 60, minute: em % 60))
            else { continue }
            if now >= start && now < end { return (start, end) }
        }
        return nil
    }
}

struct SyncContent: Codable, Equatable {
    var sites: [String]
    var schedules: [SyncSchedule]

    func normalized() -> SyncContent {
        SyncContent(sites: Array(Set(sites)).sorted(), schedules: schedules.sorted { $0.id < $1.id })
    }
}

struct SyncConfig: Codable {
    var content: SyncContent
    var updatedAt: Date
    var device: String
}

struct SyncSession: Codable, Equatable {
    var id: String
    var active: Bool
    var mode: String
    var name: String
    var startedAt: Date
    var endsAt: Date
    var updatedAt: Date
    var device: String

    func isRunning(at now: Date) -> Bool { active && endsAt > now }
}

enum SyncDevice {
    private static let key = "quartzo.sync.device"

    static var id: String {
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }
}

struct SyncLedger: Codable {
    enum ConfigDecision: Equatable {
        case nothing
        case apply(SyncContent)
        case push(SyncContent)
    }

    enum SessionDecision: Equatable {
        case nothing
        case start(SyncSession)
        case stop(SyncSession)
        case push(SyncSession)
    }

    var configSeen: Date?
    var configPushed: SyncContent?
    var sessionSeen: Date?
    var sessionPushed: SyncSession?

    private static let key = "quartzo.sync.ledger"

    static func load() -> SyncLedger {
        guard let data = UserDefaults.standard.data(forKey: key),
              let ledger = try? JSONDecoder().decode(SyncLedger.self, from: data) else { return SyncLedger() }
        return ledger
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    mutating func decideConfig(local: SyncContent, remote: SyncConfig?, me: String) -> ConfigDecision {
        let local = local.normalized()
        if let remote, remote.device != me, configSeen.map({ remote.updatedAt > $0 }) ?? true {
            configSeen = remote.updatedAt
            let content = remote.content.normalized()
            configPushed = content
            return content == local ? .nothing : .apply(content)
        }
        if local != configPushed {
            configPushed = local
            return .push(local)
        }
        return .nothing
    }

    mutating func decideSession(local: SyncSession?, remote: SyncSession?, me: String, now: Date) -> SessionDecision {
        if let remote, remote.device != me, sessionSeen.map({ remote.updatedAt > $0 }) ?? true {
            sessionSeen = remote.updatedAt
            sessionPushed = remote
            if remote.isRunning(at: now), local == nil { return .start(remote) }
            if !remote.active, let local, local.id == remote.id { return .stop(remote) }
            return .nothing
        }
        if let local {
            if sessionPushed?.id != local.id || sessionPushed?.active != true {
                sessionPushed = local
                return .push(local)
            }
        } else if var pushed = sessionPushed, pushed.isRunning(at: now) {
            pushed.active = false
            pushed.updatedAt = now
            pushed.device = me
            sessionPushed = pushed
            return .push(pushed)
        }
        return .nothing
    }

    mutating func startFailed() {
        sessionPushed = nil
    }
}
