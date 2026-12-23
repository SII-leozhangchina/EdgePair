import Darwin
import Foundation
import UniversalControl

// Read-only inspection by default. This process has no private entitlements.
final class Engine {
  var report = Report()
  var beganWrite = false
  var allowedScanner = false
  let host = Host()
  var wake: NativeWake?

  func waitForPeer(
    _ state: PeerEvidence?, _ rows: [Row], _ agent: Int, _ since: String, empty: Bool
  ) throws {
    let receipt = state?.lastReceipt(rows, pid: agent, since: since)
    let next: Phase
    switch state?.direction {
    case .oneWay: next = .waitingForList
    case .inUse: next = .activeLink
    case .mutual: next = .checkingGroup
    default: next = empty ? .waiting : .waitingPeer
    }
    if report.phase != next || receipt != report.lastReceipt {
      report.lastReceipt = receipt
      send(next)
    }
    let seconds = state?.nextCheck(empty: empty, now: stamp()) ?? 4
    try wake?.wait(seconds)
  }

  func send(_ phase: Phase) {
    report.phase = phase
    if let data = try? JSONEncoder().encode(report) {
      FileHandle.standardOutput.write(data + Data([10]))
    }
  }

  func check(_ users: Users, _ agent: Int, inspection: Bool = false) throws {
    if !inspection {
      report.localSwitch = LocalSwitch.read()
      try require(report.localSwitch == .normal, "Native setting changed")
    }
    if !beganWrite { try wake?.check() }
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
    guard let agent = pid("UniversalControl"), users.baseline
    else {
      throw Failure("Not eligible")
    }
    try check(users, agent, inspection: true)
    let display = try Receiver.read()
    report.receiverBusy = display.busy
    if report.links == 0 && report.status == .empty && !LocalSwitch.managed && !display.ambiguous,
      (try? DisplayRecovery(values, rows, agent, display)) != nil,
      display.busy || (report.localSwitch == .normal && display.endedWithUCOn(rows, agent, stamp()))
    {
      report.canRepairDisplay = true
      return (users, agent, rows, values)
    }
    if display.busy { return (users, agent, rows, values) }
    if report.localSwitch != .normal {
      report.canEnable =
        report.links == 1 && (try? Existing(values)) != nil
        && LocalSwitch.canEnable(
          rows, agent, setting: report.localSwitch, forced: LocalSwitch.managed)
      return (users, agent, rows, values)
    }
    if LocalSwitch.daemon(rows, agent)?.msg == "=== Universal Control Disabled ===" {
      report.localSwitch = .unknown
      return (users, agent, rows, values)
    }
    if let plan = try? Plan(values, rows), plan.gate.disconnected(rows, agent) {
      report.canRecover = true
      report.ready = plan.gate.ready(rows, agent, asOf: stamp())
    }
    if report.links == 1, let plan = try? Existing(values) {
      if let state = PeerEvidence.read(rows, pid: agent, pair: plan.ends, now: stamp()) {
        report.lastView = state.time
        report.direction = state.direction
        report.stall = stalled(state, rows, agent) != nil
        report.canStart =
          state.direction != .inUse && (report.status == .unknown || report.status == .empty)
      } else if report.status == .unknown || report.status == .empty {
        // No matching view. Only wait for a fresh reciprocal view from this session.
        report.canStart = true
      }
    }
    if report.links == 1, let s = uniqueBackup(values), safeToUndo(rows, s, agent) {
      report.canUndo = true
    }
    return (users, agent, rows, values)
  }

  func safeToUndo(_ rows: [Row], _ s: Snapshot, _ agent: Int) -> Bool {
    guard let last = try? emptySince(rows), last.pid == agent else { return false }
    guard let id = undoPeer(last), s.endpoints.contains(id) else { return false }
    if let layout = rows.last(where: {
      $0.pid == agent && $0.time >= last.time && $0.msg.hasPrefix("Display Layout Links:")
    }), layout.msg != "Display Layout Links: []" {
      return false
    }
    return true
  }

  func begin() throws {
    try require(try !Receiver.read().busy, "AirPlay receiver changed")
    try require(LocalSwitch.read() == .normal, "Switch changed before write")
    try wake?.check()
    for sig in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] { signal(sig, SIG_IGN) }
    wake?.close()
    wake = nil
    beganWrite = true
    send(.writing)
  }

  func restore(_ users: Users, _ agent: Int, _ current: Values) throws {
    guard report.canUndo, let s = uniqueBackup(current) else { throw Failure("No matching backup") }
    try require(safeToUndo(try accountRows(), s, agent), "No longer empty")
    try check(users, agent)
    try begin()
    try checkedSet(s.addition, s.original, read: latest, write: publish)
    report.links = try validated(s.original).links().count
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
    guard !cancelledByUser(rows, pid: agent, since: since),
      !rows.contains(where: { $0.pid == agent && $0.time >= since && inputActivity($0.msg) }),
      let last = try? emptySince(rows), last.pid == agent,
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
    guard let last = newLink(rows, pid: agent, since: since, peer: plan.remote)
    else { return false }
    report.direction = nil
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
      let now = Date()
      let startTime = String(stamp(previous.addingTimeInterval(-2)).prefix(19))
      let fresh = try ucRows(agent, ["--start", startTime])
      previous = now
      let known = Set(rows.suffix(1000).map { $0.time + "|" + $0.msg })
      rows.append(contentsOf: fresh.filter { !known.contains($0.time + "|" + $0.msg) })
      rows.sort { $0.time < $1.time }
      try check(users, agent)
      try require(!cancelledByUser(rows, pid: agent, since: started), "State changed")
      if try systemAttempt(users, agent, rows, started, plan.gate.endpoints, plan.remote) { return }
      try require(
        plan.gate.disconnected(rows, agent) && (try readPair()) == plan.prior, "State changed")
      let peer = plan.gate.current(rows, agent, asOf: stamp())
      report.direction = peer?.direction
      report.lastView = peer?.time
      if plan.gate.ready(rows, agent, asOf: stamp()) {
        let b = try plan.candidate()
        let s = try save(plan.prior, b)
        let reviewed = try accountRows()
        try check(users, agent)
        try require(!cancelledByUser(reviewed, pid: agent, since: started), "User intent changed")
        if try systemAttempt(users, agent, reviewed, started, plan.gate.endpoints, plan.remote) {
          return
        }
        try require(
          Date() < deadline && plan.gate.ready(reviewed, agent, asOf: stamp()), "Peer state changed"
        )
        try begin()
        let issued = stamp()
        try checkedSet(s.original, s.addition, read: latest, write: publish)
        report.attempted = true
        report.links = 1
        try observe(plan, s, users, agent, issued)
        return
      }
      try waitForPeer(peer, rows, agent, started, empty: true)
    }
    send(.expired)
  }

  func run() {
    _ = umask(0o077)
    var args = Array(CommandLine.arguments.dropFirst())
    let display = args == ["after-display", "--confirm-restore-link"]
    let enable = args == ["start", "--confirm-native-recovery", "--enable-local-uc"]
    if enable { args.removeLast() }
    if args == ["start", "--confirm-native-recovery", "--allow-idle-scanner-restart"] {
      allowedScanner = true
      args.removeLast()
    }
    guard
      display || args == ["recover", "--confirm-layout-change"]
        || args == ["undo", "--confirm-layout-change"]
        || args == ["start", "--confirm-native-recovery"]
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
          return
        }
        let token = ProcessInfo.processInfo.beginActivity(
          options: [.idleDisplaySleepDisabled, .userInitiated],
          reason: "User requested an EdgePair Universal Control recovery")
        defer { ProcessInfo.processInfo.endActivity(token) }
        wake = NativeWake(agent)
        defer {
          wake?.close()
          wake = nil
        }
        if display {
          try afterDisplay(users, agent, rows, values)
        } else if enable {
          let since = try enableLocal(users, agent, values)
          try runExisting(users, agent, rows, values, activated: since)
        } else if args.first == "start" && report.canStart {
          try runExisting(users, agent, rows, values)
        } else {
          try require(report.canRecover && args.first == "recover", "Unavailable")
          try recover(users, agent, rows, values)
        }
      }
    } catch {
      report.localSwitch = LocalSwitch.read()
      if report.phase == .enabling {
        send(.enableUnconfirmed)
      } else {
        send(beganWrite ? .uncertain : .stopped)
      }
    }
  }
}
@main struct Main { static func main() { Engine().run() } }
