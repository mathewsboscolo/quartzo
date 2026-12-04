import Charts
import SwiftUI

struct StatsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let stats = store.stats
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "Stats", subtitle: "Your focus over the last 7 days. Everything stays on your Mac.")

            HStack(spacing: 12) {
                KPI(value: Fmt.human(stats.today), label: "today")
                KPI(value: Fmt.human(stats.week), label: "last 7 days")
                KPI(value: "\(stats.streak)", label: "day streak")
                KPI(value: stats.completionRate.map { "\($0)%" } ?? "—", label: "sessions completed")
            }

            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Focus time per day").font(.headline)
                    Chart(stats.days) { d in
                        BarMark(
                            x: .value("Day", label(for: d.date)),
                            y: .value("Minutes", d.focus / 60),
                            width: .ratio(0.55))
                            .foregroundStyle(Theme.barGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .annotation(position: .top) {
                                if d.focus >= 60 {
                                    Text(Fmt.human(d.focus)).font(.system(size: 11)).monospacedDigit()
                                }
                            }
                    }
                    .chartXScale(domain: stats.days.map { label(for: $0.date) })
                    .chartYAxis {
                        AxisMarks { v in
                            AxisGridLine().foregroundStyle(Theme.border)
                            AxisValueLabel { if let m = v.as(Double.self) { Text(Fmt.human(m * 60)) } }
                        }
                    }
                    .frame(height: 200)
                }
            }

            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Recent sessions").font(.headline).padding(.bottom, 4)
                    let recent = Array(store.history.suffix(8).reversed())
                    if recent.isEmpty {
                        Text("No sessions yet. The first one is the hardest.")
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    }
                    ForEach(recent) { e in SessionRow(entry: e) }
                }
            }
        }
    }

    private func label(for date: Date) -> String {
        Calendar.current.isDateInToday(date) ? "today" : Fmt.dayShort[Calendar.current.component(.weekday, from: date) - 1]
    }
}

struct KPI: View {
    let value: String
    let label: String
    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.system(size: 24, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }
}

struct SessionRow: View {
    let entry: Entry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.completed ? "checkmark" : "minus")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(entry.completed ? Theme.background : .secondary)
                .frame(width: 30, height: 30)
                .background(entry.completed ? Theme.teal : Color.white.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name?.isEmpty == false ? entry.name! : "Focus session")
                Text(meta).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.human(entry.focus))
                .monospacedDigit()
                .foregroundStyle(entry.completed ? Theme.teal : .secondary)
        }
        .padding(.vertical, 4)
    }

    private var meta: String {
        let cal = Calendar.current
        let when: String
        if cal.isDateInToday(entry.startedAt) {
            when = "today, \(Fmt.hhmm(entry.startedAt))"
        } else {
            let c = cal.dateComponents([.month, .day, .weekday], from: entry.startedAt)
            when = String(format: "%@ %02d/%02d, %@", Fmt.dayShort[(c.weekday ?? 1) - 1], c.month ?? 0, c.day ?? 0, Fmt.hhmm(entry.startedAt))
        }
        var parts = [when, entry.sessionMode.label]
        if let b = entry.blocks, b > 0 { parts.append("\(b) blocked") }
        return parts.joined(separator: " · ")
    }
}
