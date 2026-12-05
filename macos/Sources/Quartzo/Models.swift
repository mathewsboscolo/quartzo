import Foundation

enum Mode: String, CaseIterable, Identifiable, Codable {
    case normal, wait, deep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: "Normal"
        case .wait: "Wait"
        case .deep: "Deep"
        }
    }

    var label: String { self == .deep ? "Deep focus" : title }

    var detail: String {
        switch self {
        case .normal: "Pause and stop whenever you want."
        case .wait: "To pause or stop, wait 15s and confirm."
        case .deep: "No breaks, no giving up until the end."
        }
    }

    var level: Int {
        switch self {
        case .normal: 1
        case .wait: 2
        case .deep: 3
        }
    }
}

struct Request: Encodable {
    var cmd: String
    var minutes: Int?
    var mode: String?
    var name: String?
    var kind: String?
    var value: String?
    var schedule: Schedule?
    var until: String?
    var remote: Bool?
}

struct Schedule: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var days: [Int]
    var start: String
    var end: String
    var mode: String
    var enabled: Bool

    static func draft() -> Schedule {
        Schedule(id: "", name: "", days: [1, 2, 3, 4, 5], start: "09:00", end: "12:00", mode: "normal", enabled: true)
    }

    var sessionMode: Mode { Mode(rawValue: mode) ?? .normal }
}

struct Status: Decodable {
    var version: String?
    var active: Bool
    var mode: String?
    var name: String?
    var scheduleId: String?
    var startedAt: Date?
    var endsAt: Date?
    var breakUntil: Date?
    var blocks: Int?
    var pending: String?
    var pendingReadyAt: Date?
    var pendingUntil: Date?
    var sites: [String]?
    var apps: [String]?
    var schedules: [Schedule]?
    var lastBlocked: String?
    var lastBlockedAt: Date?
    var blockSeq: UInt64?
    var history: [Entry]?

    var sessionMode: Mode { Mode(rawValue: mode ?? "") ?? .normal }
    var siteList: [String] { sites ?? [] }
    var appList: [String] { apps ?? [] }
    var scheduleList: [Schedule] { schedules ?? [] }

    func onBreak(_ now: Date) -> Bool {
        guard active, let until = breakUntil else { return false }
        return until > now
    }

    func remaining(_ now: Date) -> TimeInterval {
        guard active, let end = endsAt else { return 0 }
        return max(end.timeIntervalSince(now), 0)
    }

    func pendingAction(_ now: Date) -> String? {
        guard let pending, let until = pendingUntil, until > now else { return nil }
        return pending
    }
}

struct Entry: Decodable, Identifiable {
    var name: String?
    var mode: String
    var scheduleId: String?
    var startedAt: Date
    var endedAt: Date
    var plannedEnd: Date
    var breakSecs: Int?
    var completed: Bool
    var blocks: Int?

    var id: Date { startedAt }
    var sessionMode: Mode { Mode(rawValue: mode) ?? .normal }

    var focus: TimeInterval {
        max(endedAt.timeIntervalSince(startedAt) - Double(breakSecs ?? 0), 0)
    }
}

struct Response: Decodable {
    var ok: Bool
    var error: String?
    var status: Status?
}
