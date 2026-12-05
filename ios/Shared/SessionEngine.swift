import Foundation

enum SessionEngine {
    static func begin(_ session: MobileSession, in state: inout MobileState) {
        state.session = session
        Shields.apply(state, deep: session.isDeep)
        guard session.isManual else { return }
        do {
            try Activities.fire(Activities.sessionEnd, at: session.endsAt)
        } catch {
            NSLog("Quartzo: could not schedule the session end: %@", error.localizedDescription)
        }
    }

    static func finish(completed: Bool, at now: Date, in state: inout MobileState) {
        guard let s = state.session else { return }
        var breakSecs = s.breakSecs
        if let until = s.breakUntil, until > now { breakSecs -= Int(until.timeIntervalSince(now)) }
        state.history.append(MobileEntry(name: s.name, mode: s.mode, scheduleID: s.scheduleID, startedAt: s.startedAt,
                                         endedAt: min(now, s.endsAt), plannedEnd: s.endsAt,
                                         breakSecs: max(breakSecs, 0), completed: completed))
        if state.history.count > 2000 { state.history.removeFirst(state.history.count - 2000) }
        state.session = nil
        Shields.clear()
        Activities.cancel(Activities.sessionEnd, Activities.breakEnd)
    }

    static func startBreak(minutes: Int, at now: Date, in state: inout MobileState) {
        guard var s = state.session else { return }
        let until = now.addingTimeInterval(Double(minutes) * 60)
        s.breakUntil = until
        s.breakSecs += minutes * 60
        state.session = s
        Shields.clear()
        do {
            try Activities.fire(Activities.breakEnd, at: until)
        } catch {
            NSLog("Quartzo: could not schedule the break end: %@", error.localizedDescription)
        }
    }

    static func endBreak(at now: Date, in state: inout MobileState) {
        guard var s = state.session, let until = s.breakUntil else { return }
        if until > now { s.breakSecs -= Int(until.timeIntervalSince(now)) }
        s.breakUntil = nil
        state.session = s
        Shields.apply(state, deep: s.isDeep)
        Activities.cancel(Activities.breakEnd)
    }

    static func reconcile(now: Date, in state: inout MobileState) {
        guard let s = state.session else { return }
        if s.endsAt <= now {
            finish(completed: true, at: s.endsAt, in: &state)
        } else if let until = s.breakUntil, until <= now {
            endBreak(at: now, in: &state)
        } else if !s.onBreak(now) {
            Shields.apply(state, deep: s.isDeep)
        }
    }
}
