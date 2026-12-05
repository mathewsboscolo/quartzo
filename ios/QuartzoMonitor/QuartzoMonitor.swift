import DeviceActivity
import Foundation

final class QuartzoMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard let id = Activities.scheduleID(of: activity) else { return }
        var state = StateStore.load()
        let now = Date()
        guard state.session == nil,
              let schedule = state.schedules.first(where: { $0.id == id && $0.enabled }),
              let window = schedule.window(containing: now.addingTimeInterval(5)) else { return }
        let session = MobileSession(id: "schedule-\(id)-\(Int(window.start.timeIntervalSince1970))", mode: schedule.mode,
                                    name: schedule.name, startedAt: now, endsAt: window.end, scheduleID: id)
        SessionEngine.begin(session, in: &state)
        StateStore.save(state)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        var state = StateStore.load()
        if let id = Activities.scheduleID(of: activity) {
            guard state.session?.scheduleID == id else { return }
            SessionEngine.finish(completed: true, at: Date(), in: &state)
        } else {
            SessionEngine.reconcile(now: Date().addingTimeInterval(5), in: &state)
        }
        StateStore.save(state)
    }

    override func intervalWillEndWarning(for activity: DeviceActivityName) {
        super.intervalWillEndWarning(for: activity)
        guard activity == Activities.sessionEnd || activity == Activities.breakEnd else { return }
        var state = StateStore.load()
        SessionEngine.reconcile(now: Date().addingTimeInterval(5), in: &state)
        StateStore.save(state)
    }
}
