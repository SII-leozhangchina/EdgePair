import Darwin
import Foundation
import UniversalControl

// Read-only inspection by default. This process has no private entitlements.
final class Engine {
  var report = Report()
  var beganWrite = false
  let host = Host()

  func send(_ phase: Phase) {
    report.phase = phase
    if let data = try? JSONEncoder().encode(report) {
      FileHandle.standardOutput.write(data + Data([10]))
    }
  }

  func check(_ users: Users, _ agent: Int) throws {
    let now = Users()
    try require(now.baseline && now == users && pid("UniversalControl") == agent, "Session changed")
  }

  func inspect() throws -> (Users, Int, [Row], Values) {
    let users = Users()
    let rows = (try? accountRows()) ?? []
    report = Report.inspect(users, rows: rows, host: host)
    try require(
      host.supported && MemoryLayout<Link>.size == 70
        && MemoryLayout<UniversalControlDeviceID>.size == 16, "Unsupported host")
    let values = try readPair()
    report.links = try validated(values).links().count
    guard let agent = pid("UniversalControl"), users.baseline, let loss = try? emptySince(rows),
      loss.pid == agent
    else {
      throw Failure("Not eligible")
    }
    try check(users, agent)
    if let plan = try? Plan(values, rows) {
      report.canRecover = true
      report.ready = plan.gate.ready(rows, agent, asOf: stamp())
    }
    if report.links == 1, let s = uniqueBackup(values), safeToUndo(rows, s, agent) {
      report.canUndo = true
    }
    return (users, agent, rows, values)
  }

  func safeToUndo(_ rows: [Row], _ s: Snapshot, _ agent: Int) -> Bool {
    guard let last = try? emptySince(rows), last.pid == agent else { return false }
    let candidates = ids(last.msg)
    return candidates.count == 1 && s.endpoints.contains(candidates[0])
  }

  func begin() {
    for sig in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] { signal(sig, SIG_IGN) }
    beganWrite = true
    send(.writing)
  }

  func restore(_ users: Users, _ agent: Int, _ current: Values) throws {
    guard report.canUndo, let s = uniqueBackup(current) else { throw Failure("No matching backup") }
    try require(safeToUndo(try accountRows(), s, agent), "No longer empty")
    try check(users, agent)
    begin()
    try checkedSet(s.addition, s.original, read: latest, write: publish)
    report.links = 0
    report.canUndo = false
    send(.restored)
  }

  func observe(_ plan: Plan, _ snapshot: Snapshot, _ users: Users, _ agent: Int, _ since: String)
    throws
  {
    send(.observing)
    let start = ProcessInfo.processInfo.systemUptime
    let deadline = Date().addingTimeInterval(25)
    while ProcessInfo.processInfo.systemUptime - start < 25 && Date() < deadline {
      sleep(2)
      try check(users, agent)
      let recent = try ucRows(agent, ["--last", "40s"])
      if confirmed(recent, plan, agent, since) { return }
    }
    let rows = try accountRows()
    try check(users, agent)
    if confirmed(rows, plan, agent, since) { return }
    guard let last = try? emptySince(rows), last.pid == agent,
      last.time == plan.loss || ids(last.msg) == [plan.remote]
    else { throw Failure("No clear disconnection") }
    if try latest() != plan.prior {
      try checkedSet(snapshot.addition, snapshot.original, read: latest, write: publish)
    }
    report.links = 0
    report.status = .empty
    send(.rolledBack)
  }

  func confirmed(_ rows: [Row], _ plan: Plan, _ agent: Int, _ since: String) -> Bool {
    guard let last = latestConnection(rows), last.pid == agent, last.time >= since,
      peerID(last.msg) == plan.remote, classify(last.msg) == .connected
    else { return false }
    report.status = .connected
    report.lastChange = last.time
    send(.recovered)
    return true
  }

  func recover(_ users: Users, _ agent: Int, _ original: [Row], _ values: Values) throws {
    try require(report.canRecover, "Recovery unavailable")
    let plan = try Plan(values, original)
    let start = ProcessInfo.processInfo.systemUptime
    let deadline = Date().addingTimeInterval(1800)
    var rows = original
    let started = stamp()
    var previous = Date().addingTimeInterval(-6)
    send(.waiting)
    while ProcessInfo.processInfo.systemUptime - start < 1800 && Date() < deadline {
      try check(users, agent)
      try require(try readPair() == plan.prior, "Layout changed")
      let now = Date()
      let startTime = String(stamp(previous.addingTimeInterval(-2)).prefix(19))
      let fresh = try ucRows(agent, ["--start", startTime])
      previous = now
      let known = Set(rows.suffix(1000).map { $0.time + "|" + $0.msg })
      rows.append(contentsOf: fresh.filter { !known.contains($0.time + "|" + $0.msg) })
      rows.sort { $0.time < $1.time }
      let last = try emptySince(rows)
      try require(
        last.time == plan.loss
          && !rows.contains { $0.time >= started && $0.msg.contains("Login Status:") },
        "State changed")
      if plan.gate.ready(rows, agent, asOf: stamp()) {
        let b = try plan.candidate()
        let s = try save(plan.prior, b)
        let reviewed = try accountRows()
        try check(users, agent)
        try require(
          Date() < deadline && plan.gate.ready(reviewed, agent, asOf: stamp()), "Peer state changed"
        )
        begin()
        let issued = stamp()
        try checkedSet(s.original, s.addition, read: latest, write: publish)
        report.links = 1
        try observe(plan, s, users, agent, issued)
        return
      }
      sleep(4)
    }
    send(.expired)
  }

  func run() {
    _ = umask(0o077)
    let args = Array(CommandLine.arguments.dropFirst())
    guard
      args == ["recover", "--confirm-layout-change"] || args == ["undo", "--confirm-layout-change"]
    else {
      _ = try? inspect()
      send(.inspected)
      return
    }
    do {
      try require(host.supported && Users().baseline, "Unsupported system or session")
      try withLock {
        let (users, agent, rows, values) = try inspect()
        if args.first == "undo" {
          try restore(users, agent, values)
        } else {
          try recover(users, agent, rows, values)
        }
      }
    } catch { send(beganWrite ? .uncertain : .stopped) }
  }
}
@main struct Main { static func main() { Engine().run() } }
