import SwiftUI

struct SchedulesTab: View {
    @Environment(MobileStore.self) private var store
    @State private var editing: SyncSchedule?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .bottom) {
                        PageHeader(title: "Schedules", subtitle: "Sessions that start on their own.")
                        Button("+ New") { editing = SyncSchedule(id: "", name: "", days: [1, 2, 3, 4, 5], start: "09:00",
                                                                 end: "12:00", mode: "normal", enabled: true) }
                            .buttonStyle(ChipStyle(selected: true))
                    }
                    if store.state.schedules.isEmpty {
                        Card {
                            VStack(spacing: 8) {
                                Image(systemName: "calendar.badge.clock").font(.system(size: 30)).foregroundStyle(Theme.gradient)
                                Text("No schedules yet").font(.headline)
                                Text("Create routines like “mon–fri, 9am to 12pm”. They sync with your Mac.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(store.state.schedules) { schedule in
                        Button { editing = schedule } label: { row(schedule) }.buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(item: $editing) { schedule in
            ScheduleEditor(schedule: schedule)
                .presentationDetents([.large])
        }
    }

    private func row(_ s: SyncSchedule) -> some View {
        Card {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.name.isEmpty ? "Untitled" : s.name).font(.system(size: 16, weight: .semibold))
                    Text("\(Fmt.days(s.days)) · \(s.start)–\(s.end) · \(Mode(s.mode).label)")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { s.enabled }, set: { on in
                    var copy = s
                    copy.enabled = on
                    store.saveSchedule(copy)
                }))
                .labelsHidden()
            }
        }
        .opacity(s.enabled ? 1 : 0.6)
    }
}

extension SyncSchedule {
    static func date(fromClock s: String) -> Date {
        let m = minutes(s) ?? 0
        return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
    }

    static func clock(from date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

struct ScheduleEditor: View {
    @Environment(MobileStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var schedule: SyncSchedule

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name, e.g. Deep work", text: $schedule.name)
                Section("Days") {
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { d in
                            let on = schedule.days.contains(d)
                            Button(String(Fmt.dayShort[d].prefix(2)).capitalized) {
                                if on { schedule.days.removeAll { $0 == d } } else { schedule.days.append(d) }
                            }
                            .buttonStyle(ChipStyle(selected: on))
                        }
                    }
                }
                Section("Time") {
                    DatePicker("Starts", selection: Binding(get: { SyncSchedule.date(fromClock: schedule.start) },
                                                            set: { schedule.start = SyncSchedule.clock(from: $0) }),
                               displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: Binding(get: { SyncSchedule.date(fromClock: schedule.end) },
                                                          set: { schedule.end = SyncSchedule.clock(from: $0) }),
                               displayedComponents: .hourAndMinute)
                }
                Section("Difficulty") {
                    Picker("Mode", selection: Binding(get: { Mode(schedule.mode) }, set: { schedule.mode = $0.rawValue })) {
                        ForEach(Mode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if !schedule.id.isEmpty {
                    Section {
                        Button("Delete schedule", role: .destructive) {
                            store.removeSchedule(schedule.id)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(schedule.id.isEmpty ? "New schedule" : "Edit schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        schedule.name = schedule.name.trimmingCharacters(in: .whitespaces)
                        if schedule.name.isEmpty { schedule.name = "Focus" }
                        store.saveSchedule(schedule)
                        dismiss()
                    }
                    .disabled(schedule.days.isEmpty || schedule.start == schedule.end)
                }
            }
        }
    }
}
