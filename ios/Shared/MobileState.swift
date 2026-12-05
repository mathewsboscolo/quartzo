import FamilyControls
import Foundation

enum AppGroup {
    static let id = "group.com.quartzo"
}

struct MobileSession: Codable, Equatable {
    var id: String
    var mode: String
    var name: String
    var startedAt: Date
    var endsAt: Date
    var scheduleID: String?
    var breakUntil: Date?
    var breakSecs = 0

    var isDeep: Bool { mode == "deep" }
    var isManual: Bool { scheduleID == nil }

    func onBreak(_ now: Date) -> Bool { breakUntil.map { $0 > now } ?? false }
    func remaining(_ now: Date) -> TimeInterval { max(endsAt.timeIntervalSince(now), 0) }
}

struct MobileEntry: Codable, Identifiable {
    var name: String
    var mode: String
    var scheduleID: String?
    var startedAt: Date
    var endedAt: Date
    var plannedEnd: Date
    var breakSecs: Int
    var completed: Bool

    var id: Date { startedAt }
    var focus: TimeInterval { max(endedAt.timeIntervalSince(startedAt) - Double(breakSecs), 0) }
}

struct MobileState: Codable {
    static let defaultSites = ["youtube.com", "instagram.com", "x.com", "twitter.com", "facebook.com", "tiktok.com", "reddit.com"]

    var sites: [String] = MobileState.defaultSites
    var schedules: [SyncSchedule] = []
    var selection = FamilyActivitySelection()
    var session: MobileSession?
    var history: [MobileEntry] = []

    var hasBlocks: Bool {
        !sites.isEmpty || !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }
}

enum StateStore {
    private static let key = "state"
    private static var defaults: UserDefaults { UserDefaults(suiteName: AppGroup.id) ?? .standard }

    static func load() -> MobileState {
        guard let data = defaults.data(forKey: key),
              let state = try? JSONDecoder().decode(MobileState.self, from: data) else { return MobileState() }
        return state
    }

    static func save(_ state: MobileState) {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
    }
}
