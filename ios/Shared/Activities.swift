import DeviceActivity
import Foundation

enum Activities {
    static let sessionEnd = DeviceActivityName("quartzo.session")
    static let breakEnd = DeviceActivityName("quartzo.break")
    private static let schedulePrefix = "quartzo.schedule."
    private static let center = DeviceActivityCenter()
    private static let minimumInterval: TimeInterval = 15 * 60

    static func fire(_ name: DeviceActivityName, at date: Date, now: Date = Date()) throws {
        center.stopMonitoring([name])
        let calendar = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let short = date.timeIntervalSince(now) < minimumInterval + 60
        let end = short ? date.addingTimeInterval(minimumInterval) : date
        let schedule = DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(parts, from: now),
            intervalEnd: calendar.dateComponents(parts, from: end),
            repeats: false,
            warningTime: short ? DateComponents(minute: Int(minimumInterval / 60)) : nil
        )
        try center.startMonitoring(name, during: schedule)
    }

    static func cancel(_ names: DeviceActivityName...) {
        center.stopMonitoring(names)
    }

    static func scheduleID(of activity: DeviceActivityName) -> String? {
        let raw = activity.rawValue
        guard raw.hasPrefix(schedulePrefix) else { return nil }
        let rest = raw.dropFirst(schedulePrefix.count)
        guard let dot = rest.lastIndex(of: ".") else { return nil }
        return String(rest[..<dot])
    }

    static func sync(_ schedules: [SyncSchedule]) {
        let old = center.activities.filter { $0.rawValue.hasPrefix(schedulePrefix) }
        if !old.isEmpty { center.stopMonitoring(old) }
        for schedule in schedules where schedule.enabled {
            guard let sm = schedule.startMinutes, let em = schedule.endMinutes else { continue }
            let crosses = em <= sm
            let days = Set(schedule.days)
            if days.count == 7 {
                start(schedule, suffix: "all",
                      from: DateComponents(hour: sm / 60, minute: sm % 60),
                      to: DateComponents(hour: em / 60, minute: em % 60))
                continue
            }
            for day in days.sorted() {
                start(schedule, suffix: String(day),
                      from: DateComponents(hour: sm / 60, minute: sm % 60, weekday: day + 1),
                      to: DateComponents(hour: em / 60, minute: em % 60, weekday: (crosses ? (day + 1) % 7 : day) + 1))
            }
        }
    }

    private static func start(_ schedule: SyncSchedule, suffix: String, from: DateComponents, to: DateComponents) {
        let name = DeviceActivityName(schedulePrefix + schedule.id + "." + suffix)
        do {
            try center.startMonitoring(name, during: DeviceActivitySchedule(intervalStart: from, intervalEnd: to, repeats: true))
        } catch {
            NSLog("Quartzo: could not schedule %@: %@", schedule.name, error.localizedDescription)
        }
    }
}
