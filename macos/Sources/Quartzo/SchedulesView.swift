import SwiftUI

struct SchedulesView: View {
    struct Editing: Identifiable {
        let id = UUID()
        var schedule: Schedule
        var isNew: Bool
    }

    @Environment(Store.self) private var store
    @State private var editing: Editing?

    var body: some View {
        let schedules = store.status?.scheduleList ?? []
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(title: "Schedules", subtitle: "Sessions that start on their own, every week.") {
                Button("+ New") { editing = Editing(schedule: .draft(), isNew: true) }
                    .buttonStyle(ChipStyle(selected: true))
            }

            if schedules.isEmpty {
                Card(padding: 32) {
                    VStack(spacing: 6) {
                        Image(systemName: "calendar.badge.clock").font(.system(size: 30)).foregroundStyle(Theme.violet)
                        Text("No schedules yet").font(.headline)
                        Text("Create routines like “mon–fri, 9am to 12pm” and Quartzo starts the session on its own.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            ForEach(schedules) { sc in
                ScheduleRow(schedule: sc) { editing = Editing(schedule: sc, isNew: false) }
            }
        }
        .sheet(item: $editing) { e in
            ScheduleEditor(schedule: e.schedule, isNew: e.isNew)
                .environment(store)
                .preferredColorScheme(.dark)
        }
    }
}

struct ScheduleRow: View {
    @Environment(Store.self) private var store
    let schedule: Schedule
    let edit: () -> Void

    var body: some View {
        let st = store.status
        let running = st?.active == true && st?.scheduleId == schedule.id
        let locked = running && st?.sessionMode == .deep
        HStack(spacing: 16) {
            Text("\(schedule.start)–\(schedule.end)")
                .font(.system(size: 17, weight: .semibold))
                .monospacedDigit()
                .frame(width: 118, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(schedule.name).fontWeight(.semibold)
                Text("\(Fmt.days(schedule.days)) · \(schedule.sessionMode.label)\(running ? " · running now" : "")")
                    .font(.system(size: 12.5))
                    .foregroundStyle(running ? Theme.teal : .secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { schedule.enabled },
                set: { _ in store.act(Request(cmd: "schedule_toggle", value: schedule.id)) }))
                .toggleStyle(.switch)
                .tint(Theme.violet)
                .labelsHidden()
                .disabled(locked)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(running ? Theme.teal.opacity(0.4) : Theme.border))
        .opacity(schedule.enabled ? 1 : 0.55)
        .contentShape(Rectangle())
        .onTapGesture { if !locked { edit() } }
        .contextMenu {
            Button("Edit…", action: edit).disabled(locked)
            Button("Delete", role: .destructive) {
                store.act(Request(cmd: "schedule_remove", value: schedule.id))
            }
            .disabled(locked)
        }
    }
}

struct ScheduleEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var schedule: Schedule
    let isNew: Bool

    private let weekOrder = [1, 2, 3, 4, 5, 6, 0]
    private let letters = ["S", "M", "T", "W", "T", "F", "S"]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(isNew ? "New schedule" : "Edit schedule").font(.title2.weight(.semibold))

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Name")
                TextField("Deep work", text: $schedule.name)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Days")
                HStack(spacing: 6) {
                    ForEach(weekOrder, id: \.self) { d in
                        let on = schedule.days.contains(d)
                        Button(letters[d]) {
                            if on { schedule.days.removeAll { $0 == d } } else { schedule.days.append(d) }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .foregroundStyle(on ? Theme.background : .secondary)
                        .background(on ? Color.white : .clear, in: Circle())
                        .overlay(Circle().strokeBorder(on ? .clear : Theme.border))
                        .help(Fmt.dayShort[d])
                    }
                }
            }

            HStack(spacing: 24) {
                timePicker("Starts", value: $schedule.start)
                timePicker("Ends", value: $schedule.end)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Difficulty")
                ModePicker(mode: Binding(get: { schedule.sessionMode }, set: { schedule.mode = $0.rawValue }), compact: true)
            }

            HStack(spacing: 10) {
                if !isNew {
                    Button("Delete") {
                        store.act(Request(cmd: "schedule_remove", value: schedule.id))
                        dismiss()
                    }
                    .buttonStyle(GhostButtonStyle(tint: Theme.danger))
                }
                Button("Cancel") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(28)
        .frame(width: 480)
        .background(AppBackground())
    }

    private func timePicker(_ label: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: label)
            DatePicker(label, selection: Binding(
                get: { Fmt.date(fromClock: value.wrappedValue) },
                set: { value.wrappedValue = Fmt.hhmm($0) }), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.field)
        }
    }

    private func save() {
        var s = schedule
        if s.name.trimmingCharacters(in: .whitespaces).isEmpty { s.name = "Focus" }
        Task {
            if await store.send(Request(cmd: "schedule_save", schedule: s)) {
                store.show("Schedule saved.")
                dismiss()
            }
        }
    }
}
