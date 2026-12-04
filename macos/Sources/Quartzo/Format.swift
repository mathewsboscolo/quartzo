import Foundation

enum Fmt {
    static let dayShort = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]

    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    static func human(_ seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60)h" : String(format: "%dh %02dm", m / 60, m % 60)
    }

    static func hhmm(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func minutesLabel(_ m: Int) -> String {
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }

    static func days(_ days: [Int]) -> String {
        let sorted = days.sorted()
        if sorted.count == 7 { return "every day" }
        if sorted == [1, 2, 3, 4, 5] { return "mon–fri" }
        if sorted == [0, 6] { return "weekends" }
        return sorted.map { dayShort[$0] }.joined(separator: ", ")
    }

    static func greeting(_ now: Date) -> String {
        let h = Calendar.current.component(.hour, from: now)
        return h < 5 ? "Up late" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
    }

    static func date(fromClock s: String) -> Date {
        let parts = s.split(separator: ":").compactMap { Int($0) }
        let cal = Calendar.current
        return cal.date(bySettingHour: parts.first ?? 9, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
    }

    static func clockString(_ date: Date) -> String { hhmm(date) }
}
