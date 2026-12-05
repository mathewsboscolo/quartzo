import Charts
import SwiftUI

struct StatsTab: View {
    @Environment(MobileStore.self) private var store

    var body: some View {
        let history = store.state.history
        let completed = history.filter(\.completed).count
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(title: "Stats", subtitle: "Your focus on this iPhone.")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        GlanceCard(value: Fmt.human(store.todayFocus), label: "today")
                        GlanceCard(value: Fmt.human(store.weekFocus), label: "last 7 days")
                        GlanceCard(value: "\(store.streak)", label: "day streak")
                        GlanceCard(value: history.isEmpty ? "—" : "\(completed * 100 / history.count)%", label: "sessions completed")
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Focus time per day").font(.system(size: 14, weight: .semibold))
                            Chart(days, id: \.day) { d in
                                BarMark(x: .value("Day", d.label), y: .value("Minutes", d.minutes))
                                    .foregroundStyle(LinearGradient(colors: [Theme.teal.opacity(0.8), Theme.violet], startPoint: .bottom, endPoint: .top))
                                    .cornerRadius(6)
                            }
                            .frame(height: 180)
                        }
                    }
                    if !history.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Recent sessions").font(.system(size: 14, weight: .semibold))
                                ForEach(history.suffix(10).reversed()) { e in
                                    HStack {
                                        Image(systemName: e.completed ? "checkmark.circle.fill" : "minus.circle")
                                            .foregroundStyle(e.completed ? Theme.teal : .secondary)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(e.name.isEmpty ? "Focus session" : e.name)
                                            Text("\(e.startedAt.formatted(date: .abbreviated, time: .shortened)) · \(Mode(e.mode).title)")
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(Fmt.human(e.focus)).monospacedDigit().foregroundStyle(e.completed ? Theme.teal : .secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var days: [(day: Date, label: String, minutes: Double)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: store.now)
        return (0..<7).reversed().compactMap { back in
            guard let day = cal.date(byAdding: .day, value: -back, to: today),
                  let next = cal.date(byAdding: .day, value: 1, to: day) else { return nil }
            let minutes = store.state.history.filter { $0.startedAt >= day && $0.startedAt < next }.reduce(0) { $0 + $1.focus } / 60
            let label = back == 0 ? "today" : Fmt.dayShort[cal.component(.weekday, from: day) - 1]
            return (day, label, minutes)
        }
    }
}
