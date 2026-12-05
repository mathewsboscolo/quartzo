import Foundation

enum Fmt {
    static let dayShort = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]

    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(Int(seconds.rounded(.up)), 0)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    static func human(_ seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }

    static func hhmm(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    static func minutesLabel(_ m: Int) -> String {
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }

    static func days(_ days: [Int]) -> String {
        let set = Set(days)
        if set.count == 7 { return "every day" }
        if set == [1, 2, 3, 4, 5] { return "mon–fri" }
        if set == [0, 6] { return "weekends" }
        return days.sorted().map { dayShort[$0] }.joined(separator: ", ")
    }

    static func greeting(_ now: Date) -> String {
        let h = Calendar.current.component(.hour, from: now)
        return h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
    }
}
