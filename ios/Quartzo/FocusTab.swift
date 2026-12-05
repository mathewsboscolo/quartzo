import SwiftUI

struct FocusTab: View {
    @Environment(MobileStore.self) private var store

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                Group {
                    if let session = store.session {
                        LiveSessionView(session: session)
                    } else {
                        SessionSetupView()
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct SessionSetupView: View {
    @Environment(MobileStore.self) private var store
    @State private var minutes = 25
    @State private var mode: Mode = .normal
    @State private var intent = ""
    private let presets = [15, 25, 50, 90, 180]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: Fmt.greeting(store.now), subtitle: "Time to protect your time.")

            TextField("What are you focusing on?", text: $intent)
                .font(.system(size: 17, weight: .medium))
                .multilineTextAlignment(.center)
                .padding(.vertical, 15)
                .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.border))
                .submitLabel(.done)

            DurationDial(minutes: $minutes, now: store.now)
                .frame(maxWidth: .infinity)

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { m in
                        Button(Fmt.minutesLabel(m)) {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { minutes = m }
                        }
                        .buttonStyle(ChipStyle(selected: minutes == m))
                    }
                }
            }
            .scrollIndicators(.hidden)

            VStack(alignment: .leading, spacing: 9) {
                SectionLabel(text: "Difficulty")
                ModeList(mode: $mode)
            }

            Button {
                store.start(minutes: minutes, mode: mode, name: intent.trimmingCharacters(in: .whitespaces))
                intent = ""
            } label: {
                Label("Start focus", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle())

            HStack(spacing: 10) {
                GlanceCard(value: Fmt.human(store.todayFocus), label: "focused today")
                GlanceCard(value: store.streak == 1 ? "1 day" : "\(store.streak) days", label: "streak")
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
        HStack(spacing: 22) {
            stepButton("minus", enabled: minutes > step) { minutes = max(step, (minutes - 1) / step * step) }
            ZStack {
                Circle().stroke(.white.opacity(0.06), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: max(0.02, min(Double(minutes) / Double(maxMinutes), 1)))
                    .stroke(Theme.ringGradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: Theme.violet.opacity(0.55), radius: 10)
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: minutes)
                VStack(spacing: 2) {
                    Text(Fmt.clock(Double(minutes) * 60))
                        .font(.system(size: 42, weight: .thin))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(minutes)))
                        .animation(.snappy, value: minutes)
                    Text("ends \(Fmt.hhmm(now.addingTimeInterval(Double(minutes) * 60)))")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 190, height: 190)
            stepButton("plus", enabled: minutes < maxMinutes) { minutes = min(maxMinutes, (minutes / step + 1) * step) }
        }
        .sensoryFeedback(.selection, trigger: minutes)
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { action() }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.06), in: Circle())
                .overlay(Circle().strokeBorder(Theme.border))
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
        VStack(spacing: 8) {
            ForEach(Mode.allCases) { m in
                let selected = mode == m
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { mode = m }
                } label: {
                    HStack(spacing: 12) {
                        LevelBars(level: m.level)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.title).font(.system(size: 15, weight: .semibold))
                            Text(m.detail).font(.system(size: 12.5)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(selected ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.border))
                    }
                    .padding(14)
                    .background(selected ? Color.white.opacity(0.06) : Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(selected ? AnyShapeStyle(Theme.gradient.opacity(0.7)) : AnyShapeStyle(Theme.border)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.selection, trigger: mode)
    }
}

struct GlanceCard: View {
    let value: String
    let label: String

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.system(size: 20, weight: .semibold)).monospacedDigit().lineLimit(1)
                Text(label).font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
        }
    }
}

struct LiveSessionView: View {
    @Environment(MobileStore.self) private var store
    let session: MobileSession

    var body: some View {
        let now = store.now
        let onBreak = session.onBreak(now)
        let (progress, remaining): (Double, TimeInterval) = {
            if onBreak, let until = session.breakUntil {
                let left = until.timeIntervalSince(now)
                return (left / 300, left)
            }
            let total = max(session.endsAt.timeIntervalSince(session.startedAt), 1)
            return (session.remaining(now) / total, session.remaining(now))
        }()

        VStack(spacing: 14) {
            Text(onBreak ? "Break" : (session.name.isEmpty ? "Focusing" : session.name))
                .font(.system(size: 24, weight: .semibold))
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                badge(Mode(session.mode).label, highlight: true)
                badge("until \(Fmt.hhmm(session.endsAt))")
                if session.scheduleID != nil { badge("scheduled") }
            }
            ZStack {
                ProgressRing(progress: progress, onBreak: onBreak, lineWidth: 14)
                    .frame(width: 270, height: 270)
                VStack(spacing: 2) {
                    Text(Fmt.clock(remaining))
                        .font(.system(size: 56, weight: .thin))
                        .monospacedDigit()
                    Text(onBreak ? "of break" : "left").foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 22)
            controls(onBreak: onBreak)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    @ViewBuilder
    private func controls(onBreak: Bool) -> some View {
        let mode = Mode(session.mode)
        VStack(spacing: 12) {
            if mode == .deep {
                Text("🔒 Deep focus: no breaks and no giving up. You've got this.")
            } else if onBreak {
                Button("Back to focus") { store.resume() }.buttonStyle(PrimaryButtonStyle())
                Text("Blocking comes back on its own when the break ends.")
            } else if let pending = store.pending {
                HStack(spacing: 10) {
                    Button("Keep focusing") { store.cancelPending() }.buttonStyle(PrimaryButtonStyle())
                    if store.pendingReady {
                        Button(pending.action == "stop" ? "Confirm stop" : "Confirm break") {
                            pending.action == "stop" ? store.requestStop() : store.requestBreak()
                        }
                        .buttonStyle(GhostButtonStyle(tint: Theme.danger))
                    } else {
                        Button("Breathe… \(store.pendingWait)s") {}.buttonStyle(GhostButtonStyle()).disabled(true)
                    }
                }
                Text(store.pendingReady ? "Are you sure?" : "Take a deep breath. Is it still worth it?")
            } else {
                HStack(spacing: 10) {
                    Button("5 min break") { store.requestBreak() }.buttonStyle(GhostButtonStyle())
                    Button("Stop") { store.requestStop() }.buttonStyle(GhostButtonStyle())
                }
                if mode == .wait { Text("Wait mode: pausing or stopping asks for a 15s breather.") }
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }

    private func badge(_ text: String, highlight: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 12.5))
            .foregroundStyle(highlight ? Theme.violet : .secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(highlight ? Theme.violet.opacity(0.35) : Theme.border))
    }
}
