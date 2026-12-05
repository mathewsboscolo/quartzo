import Foundation

var failures = 0
func check(_ condition: Bool, _ message: String, line: Int = #line) {
    if !condition {
        failures += 1
        print("FAIL line \(line): \(message)")
    }
}

let now = Date()
let sites = SyncContent(sites: ["x.com", "youtube.com"], schedules: [])

do {
    var ledger = SyncLedger()
    let remote = SyncConfig(content: SyncContent(sites: ["reddit.com"], schedules: []), updatedAt: now, device: "phone")
    check(ledger.decideConfig(local: sites, remote: remote, me: "mac") == .apply(remote.content), "a new remote config is applied")
    check(ledger.decideConfig(local: remote.content, remote: remote, me: "mac") == .nothing, "an applied config is not pushed back")
    let edited = SyncContent(sites: ["reddit.com", "x.com"], schedules: [])
    check(ledger.decideConfig(local: edited, remote: remote, me: "mac") == .push(edited), "a local edit is pushed")
    check(ledger.decideConfig(local: edited, remote: remote, me: "mac") == .nothing, "an edit is pushed once")
    let own = SyncConfig(content: edited, updatedAt: now.addingTimeInterval(5), device: "mac")
    check(ledger.decideConfig(local: edited, remote: own, me: "mac") == .nothing, "our own record is ignored")
}

do {
    var ledger = SyncLedger()
    let refused = SyncContent(sites: ["x.com"], schedules: [])
    let remote = SyncConfig(content: refused, updatedAt: now, device: "phone")
    check(ledger.decideConfig(local: sites, remote: remote, me: "mac") == .apply(refused), "removal from the phone is applied")
    check(ledger.decideConfig(local: sites, remote: remote, me: "mac") == .push(sites.normalized()),
          "if deep focus refused the removal, the local list wins and is pushed")
}

func session(_ id: String, active: Bool = true, device: String = "phone", updated: TimeInterval = 0) -> SyncSession {
    SyncSession(id: id, active: active, mode: "normal", name: "", startedAt: now, endsAt: now.addingTimeInterval(1800),
                updatedAt: now.addingTimeInterval(updated), device: device)
}

do {
    var ledger = SyncLedger()
    let remote = session("p1")
    check(ledger.decideSession(local: nil, remote: remote, me: "mac", now: now) == .start(remote), "a remote session starts here")
    var adopted = remote
    adopted.device = "mac"
    check(ledger.decideSession(local: adopted, remote: remote, me: "mac", now: now) == .nothing, "the adopted session is not pushed back")
    let stopped = session("p1", active: false, updated: 10)
    check(ledger.decideSession(local: adopted, remote: stopped, me: "mac", now: now) == .stop(stopped), "a remote stop ends it here")
    let decision = ledger.decideSession(local: adopted, remote: stopped, me: "mac", now: now)
    check(decision == .push(adopted), "if deep focus refused the stop, the running session is pushed again")
}

do {
    var ledger = SyncLedger()
    let local = session("m1", device: "mac")
    check(ledger.decideSession(local: local, remote: nil, me: "mac", now: now) == .push(local), "a local session is pushed")
    if case .push(let ended) = ledger.decideSession(local: nil, remote: nil, me: "mac", now: now) {
        check(!ended.active && ended.id == "m1", "stopping early pushes an inactive record")
    } else {
        check(false, "stopping early should push")
    }
    check(ledger.decideSession(local: nil, remote: nil, me: "mac", now: now) == .nothing, "the stop is pushed once")
}

do {
    var ledger = SyncLedger()
    let remote = session("p2")
    _ = ledger.decideSession(local: nil, remote: remote, me: "mac", now: now)
    ledger.startFailed()
    check(ledger.decideSession(local: nil, remote: remote, me: "mac", now: now) == .nothing,
          "a session that could not start here is not reported as stopped")
}

do {
    var ledger = SyncLedger()
    let old = SyncSession(id: "p3", active: true, mode: "normal", name: "", startedAt: now.addingTimeInterval(-7200),
                          endsAt: now.addingTimeInterval(-3600), updatedAt: now.addingTimeInterval(-7200), device: "phone")
    check(ledger.decideSession(local: nil, remote: old, me: "mac", now: now) == .nothing, "an expired session is ignored")
}

do {
    let s = SyncSchedule(id: "a", name: "Night", days: [5], start: "22:00", end: "02:00", mode: "normal", enabled: true)
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/New_York")!
    let sat1am = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 1))!
    let w = s.window(containing: sat1am, calendar: cal)
    check(w != nil && cal.component(.hour, from: w!.end) == 2, "a window crossing midnight belongs to the day it started")
    let dst = SyncSchedule(id: "b", name: "Morning", days: [0], start: "09:00", end: "10:00", mode: "normal", enabled: true)
    let w2 = dst.window(containing: cal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 9, minute: 30))!, calendar: cal)
    check(w2 != nil && cal.component(.hour, from: w2!.start) == 9, "windows use wall-clock time on DST days")
}

if failures > 0 {
    print("\(failures) check(s) failed")
    exit(1)
}
print("all sync checks passed")
