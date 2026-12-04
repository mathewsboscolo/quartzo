import SwiftUI

struct FocusView: View {
    @Environment(Store.self) private var store

    var body: some View {
        if store.status?.active == true {
            LiveSessionView()
        } else {
            SessionSetupView()
        }
    }
}

struct SessionSetupView: View {
    @Environment(Store.self) private var store
    @State private var minutes = 25
    @State private var mode: Mode = .normal
    @State private var intent = ""
    private let presets = [15, 25, 50, 90, 180]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Fmt.greeting(store.now), subtitle: "Time to protect your time.")

            Card(padding: 24) {
                VStack(spacing: 22) {
                    TextField("What are you focusing on?", text: $intent)
                        .textFieldStyle(.plain)
                        .font(.system(size: 17, weight: .medium))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 14)
                        .padding(.horizontal, 16)
                        .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border))
                        .onSubmit(start)

                    HStack(alignment: .top, spacing: 28) {
                        DurationDial(minutes: $minutes, now: store.now)
                            .frame(width: 230)

                        VStack(alignment: .leading, spacing: 18) {
                            VStack(alignment: .leading, spacing: 9) {
                                SectionLabel(text: "Duration")
                                FlowLayout(spacing: 6) {
                                    ForEach(presets, id: \.self) { m in
                                        Button(Fmt.minutesLabel(m)) {
                                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { minutes = m }
                                        }
                                        .buttonStyle(ChipStyle(selected: minutes == m))
                                    }
                                }
                            }
                            VStack(alignment: .leading, spacing: 9) {
                                SectionLabel(text: "Difficulty")
                                ModeList(mode: $mode)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button(action: start) {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill").font(.system(size: 12))
                            Text("Start focus")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                }
            }

            GlanceRow()
        }
    }

    private func start() {
        Task {
            if await store.start(minutes: minutes, mode: mode, name: intent.trimmingCharacters(in: .whitespaces)) {
                intent = ""
            }
        }
    }
}

struct DurationDial: View {
    @Binding var minutes: Int
    let now: Date
    private let step = 5
    private let maxMinutes = 240

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().stroke(.white.opacity(0.06), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: max(0.02, min(Double(minutes) / Double(maxMinutes), 1)))
                    .stroke(Theme.ringGradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: Theme.violet.opacity(0.55), radius: 10)
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: minutes)
                Circle()
                    .fill(RadialGradient(colors: [Theme.violet.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 100))
                    .padding(14)
                VStack(spacing: 2) {
                    Text(Fmt.clock(Double(minutes) * 60))
                        .font(.system(size: 44, weight: .thin))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(minutes)))
                        .animation(.snappy, value: minutes)
                    Text("ends \(Fmt.hhmm(now.addingTimeInterval(Double(minutes) * 60)))")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .frame(width: 200, height: 200)

            HStack(spacing: 10) {
                stepButton("minus", enabled: minutes > step) { minutes = max(step, (minutes - 1) / step * step) }
                Text("\(step) min steps").font(.system(size: 11.5)).foregroundStyle(.tertiary)
                stepButton("plus", enabled: minutes < maxMinutes) { minutes = min(maxMinutes, (minutes / step + 1) * step) }
            }
        }
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { action() }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.06), in: Circle())
                .overlay(Circle().strokeBorder(Theme.border))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .buttonRepeatBehavior(.enabled)
    }
}

struct ModeList: View {
    @Binding var mode: Mode

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Mode.allCases) { m in
                let selected = mode == m
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { mode = m }
                } label: {
                    HStack(spacing: 12) {
                        LevelBars(level: m.level)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.title).font(.system(size: 13.5, weight: .semibold))
                            Text(m.detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        ZStack {
                            Circle().strokeBorder(selected ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.border), lineWidth: 1.5)
                            if selected { Circle().fill(Theme.gradient).padding(4) }
                        }
                        .frame(width: 18, height: 18)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(selected ? Color.white.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(selected ? AnyShapeStyle(Theme.gradient.opacity(0.7)) : AnyShapeStyle(Theme.border))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct ModePicker: View {
    @Binding var mode: Mode
    var compact = false

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Mode.allCases) { m in
                Button {
                    mode = m
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            LevelBars(level: m.level)
                            Text(m.title).font(.system(size: 13.5, weight: .semibold))
                        }
                        if !compact {
                            Text(m.detail)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: compact ? 0 : 52, alignment: .topLeading)
                    .padding(12)
                    .background(mode == m ? Color.white.opacity(0.05) : .clear,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(mode == m ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.border),
                                          lineWidth: mode == m ? 1.5 : 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct LevelBars: View {
    let level: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i <= level ? Theme.violet : Color.white.opacity(0.18))
                    .frame(width: 4, height: 10)
            }
        }
    }
}

struct GlanceRow: View {
    @Environment(Store.self) private var store

    var body: some View {
        let stats = store.stats
        let next = store.nextSchedule
        HStack(spacing: 12) {
            GlanceCard(value: Fmt.human(stats.today), label: "focused today")
            GlanceCard(value: stats.streak == 1 ? "1 day" : "\(stats.streak) days", label: "streak")
            GlanceCard(value: next.map { nextLabel($0.at) } ?? "—", label: next.map { "next: \($0.name)" } ?? "no schedules")
        }
    }

    private func nextLabel(_ at: Date) -> String {
        let cal = Calendar.current
        let diff = cal.dateComponents([.day], from: cal.startOfDay(for: store.now), to: cal.startOfDay(for: at)).day ?? 0
        let day = diff == 0 ? "" : diff == 1 ? "tomorrow " : Fmt.dayShort[cal.component(.weekday, from: at) - 1] + " "
        return day + Fmt.hhmm(at)
    }
}

struct GlanceCard: View {
    let value: String
    let label: String
    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.system(size: 20, weight: .semibold)).monospacedDigit().lineLimit(1)
                Text(label).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct LiveSessionView: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let st = store.status {
            let now = store.now
            let onBreak = st.onBreak(now)
            let (progress, remaining): (Double, TimeInterval) = {
                if onBreak, let until = st.breakUntil {
                    let left = until.timeIntervalSince(now)
                    return (left / 300, left)
                }
                guard let start = st.startedAt, let end = st.endsAt else { return (0, 0) }
                let left = end.timeIntervalSince(now)
                return (left / max(end.timeIntervalSince(start), 1), left)
            }()

            VStack(spacing: 10) {
                Text(onBreak ? "Break" : (st.name?.isEmpty == false ? st.name! : "Focusing"))
                    .font(.system(size: 22, weight: .semibold))
                SessionBadges(status: st)
                ZStack {
                    ProgressRing(progress: progress, onBreak: onBreak)
                        .frame(width: 270, height: 270)
                    VStack(spacing: 2) {
                        Text(Fmt.clock(remaining))
                            .font(.system(size: 54, weight: .thin))
                            .monospacedDigit()
                        Text(onBreak ? "of break" : "left").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 18)
                SessionControls()
                    .frame(maxWidth: 480)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
    }
}

struct SessionBadges: View {
    @Environment(Store.self) private var store
    let status: Status

    var body: some View {
        HStack(spacing: 8) {
            badge(status.sessionMode.label, highlight: true)
            if let end = status.endsAt { badge("until \(Fmt.hhmm(end))") }
            if let id = status.scheduleId {
                badge("schedule · \(status.scheduleList.first { $0.id == id }?.name ?? "?")")
            }
            if let n = status.blocks, n > 0 {
                badge("\(n) \(n == 1 ? "attempt" : "attempts") blocked")
            }
        }
    }

    private func badge(_ text: String, highlight: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(highlight ? Theme.violet : .secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(highlight ? Theme.violet.opacity(0.35) : Theme.border))
    }
}

struct SessionControls: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let st = store.status, st.active {
            let now = store.now
            let mode = st.sessionMode
            let onBreak = st.onBreak(now)
            let pending = st.pendingAction(now)
            let ready = (st.pendingReadyAt ?? now) <= now
            let wait = Int(((st.pendingReadyAt ?? now).timeIntervalSince(now)).rounded(.up))

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    if mode == .deep {
                        EmptyView()
                    } else if onBreak {
                        Button("Back to focus") { store.act(Request(cmd: "resume")) }
                            .buttonStyle(PrimaryButtonStyle())
                    } else if let pending {
                        Button("Keep focusing") { store.act(Request(cmd: "cancel")) }
                            .buttonStyle(PrimaryButtonStyle())
                        if ready {
                            Button(pending == "stop" ? "Confirm stop" : "Confirm break") {
                                store.act(Request(cmd: pending, minutes: 5))
                            }
                            .buttonStyle(GhostButtonStyle(tint: Theme.danger))
                        } else {
                            Button("Take a breath… \(wait)s") {}
                                .buttonStyle(GhostButtonStyle())
                                .disabled(true)
                        }
                    } else {
                        Button("5 min break") { store.act(Request(cmd: "break", minutes: 5)) }
                            .buttonStyle(GhostButtonStyle())
                        Button("Stop") { store.act(Request(cmd: "stop")) }
                            .buttonStyle(GhostButtonStyle())
                    }
                }
                if let note = note(mode: mode, onBreak: onBreak, pending: pending, ready: ready) {
                    Text(note)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func note(mode: Mode, onBreak: Bool, pending: String?, ready: Bool) -> String? {
        if mode == .deep { return "🔒 Deep focus: no breaks and no giving up. You've got this." }
        if onBreak { return "Blocking comes back on its own when the break ends." }
        if let pending {
            let what = pending == "stop" ? "stop" : "take a break"
            return ready ? "Are you sure you want to \(what)?" : "Before you \(what), take a deep breath. Is it still worth it?"
        }
        return mode == .wait ? "Wait mode: pausing or stopping asks for a 15s breather." : nil
    }
}
