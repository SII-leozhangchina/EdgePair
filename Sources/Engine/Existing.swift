import Darwin
import Foundation
import UniversalControl

struct Existing {
  let previous: Values
  let ends: Set<String>
  init(_ values: Values) throws {
    let c = try validated(values)
    guard c.links().count == 1, let raw = values["Configuration"] else {
      throw Failure("Missing single link")
    }
    _ = try History(raw)
    let link = c.links()[0].link
    ends = [code(link.display1.deviceID), code(link.display2.deviceID)]
    try require(ends.count == 2, "Ambiguous link")
    previous = values
  }

  // No intermediate blank layout. The only new record restates the current
  // relationship. The daemon decides whether to send and accept that change.
  func restated() throws -> Values {
    let a = try validated(previous)
    let link = a.links()[0].link
    let new = try pair(a.addingLinks([link]))
    let b = try validated(new)
    let first = a.merging(b)
    let second = b.merging(a)
    guard let data = new["Configuration"], try History(data).index[a.digest] != nil,
      a.digest != b.digest, first.digest == b.digest, second.digest == b.digest,
      same(b, link), same(first, link), same(second, link)
    else { throw Failure("Unverified same-link update") }
    return new
  }
}

extension Engine {
  func live(_ users: Users, _ agent: Int, _ expected: Values) throws -> [Row] {
    let rows = try ucRows(agent, ["--last", "2h"])
    try check(users, agent)
    try require(try latest() == expected, "Preferences changed")
    return rows
  }

  func connectedSince(_ since: String, _ rows: [Row], _ other: String, _ agent: Int) -> Bool {
    guard let event = newLink(rows, pid: agent, since: since, peer: other)
    else { return false }
    report.links = try? validated(readPair()).links().count
    report.lastChange = event.time
    report.status = .connected
    report.direction = nil
    send(.recovered)
    return true
  }

  // Once the system starts its own connection, this attempt is read-only.
  // Its layout may change before the matching connected record is delivered.
  func systemAttempt(
    _ users: Users, _ agent: Int, _ rows: [Row], _ since: String,
    _ pair: Set<String>, _ known: String?
  ) throws -> Bool {
    guard let last = latestConnection(rows), last.time >= since else { return false }
    try require(
      last.pid == agent && !cancelledByUser(rows, pid: agent, since: since), "Changed session")
    guard let target = last.msg.components(separatedBy: " -> ").last,
      let other = ids(target).first, pair.contains(other), known == nil || known == other
    else { throw Failure("Uncertain target") }
    if connectedSince(since, rows, other, agent) { return true }
    try require(
      target == "[\(other) (pending)]" || target == "[\(other) (connecting)]",
      "Unexpected transition")
    report.status = .changing
    send(.activeLink)
    for _ in 0..<12 {
      sleep(2)
      let current = try ucRows(agent, ["--start", String(since.prefix(19))])
      try check(users, agent)
      try require(!cancelledByUser(current, pid: agent, since: since), "Session or intent changed")
      if connectedSince(since, current, other, agent) { return true }
    }
    throw Failure("Automatic connection unconfirmed")
  }

  func refreshExisting(
    _ users: Users, _ agent: Int, _ plan: Existing, _ state: PeerEvidence,
    _ started: String
  ) throws {
    let new = try plan.restated()
    let backup = try save(plan.previous, new)
    let rows = try ucRows(agent, ["--last", "2h"])
    try check(users, agent)
    if try systemAttempt(users, agent, rows, started, plan.ends, state.peer) { return }
    try require(try latest() == plan.previous, "Preferences changed")
    try require(state.safeForRefresh(rows, pid: agent, now: stamp()), "State changed")
    try require(
      !cancelledByUser(rows, pid: agent, since: started),
      "Login changed")
    try begin()
    let issued = stamp()
    try checkedSet(backup.original, backup.addition, read: latest, write: publish)
    report.attempted = true
    send(.observing)
    let end = Date().addingTimeInterval(25)
    repeat {
      sleep(2)
      try check(users, agent)
      let recent = try ucRows(agent, ["--start", String(issued.prefix(19))])
      if connectedSince(issued, recent, state.peer, agent) { return }
      if !report.peerReplied
        && recent.contains(where: {
          $0.time >= issued && $0.msg.hasPrefix("IDS \(state.peer): Receive Message: clock:")
        })
      {
        report.peerReplied = true
        send(.observing)
      }
    } while Date() < end
    let final = try ucRows(agent, ["--last", "2h"])
    try check(users, agent)
    if connectedSince(issued, final, state.peer, agent) { return }
    guard
      !final.contains(where: {
        $0.time >= issued
          && ($0.msg.contains("update connections:") || $0.msg.hasPrefix("Login Status:")
            || $0.msg == "=== Universal Control Disabled ==="
            || inputActivity($0.msg)
            || $0.msg.contains("XPC: Disconnect"))
      }),
      let last = PeerEvidence.read(final, pid: agent, pair: plan.ends, now: stamp()),
      last.peer == state.peer && (last.direction == .oneWay || last.direction == .mutual),
      last.quiet(final, pid: agent, now: stamp())
    else { throw Failure("Ambiguous state, protected current value") }
    if try latest() != backup.original {
      try checkedSet(backup.addition, backup.original, read: latest, write: publish)
    }
    report.refreshedBack = true
    report.direction = last.direction
    send(last.direction == .oneWay ? .noGroup : .rolledBack)
  }

  func runExisting(
    _ users: Users, _ agent: Int, _ original: [Row], _ values: Values, activated: String? = nil
  ) throws {
    let plan = try Existing(values)
    let started = activated ?? stamp()
    let initial = PeerEvidence.read(original, pid: agent, pair: plan.ends, now: started)
    try require(initial?.direction != .inUse, "Possible active input")
    var other = initial?.peer
    let deadline = Date().addingTimeInterval(1800)
    let uptime = ProcessInfo.processInfo.systemUptime
    var recent = original.filter { $0.pid == agent }
    var from = Date().addingTimeInterval(activated == nil ? -5 : -30)
    send(.checkingPeer)
    if let initial, initial.direction == .localLost {
      _ = try resetIfStillStalled(users, agent, values, initial)
    }
    while Date() < deadline && ProcessInfo.processInfo.systemUptime - uptime < 1800 {
      let start = String(stamp(from).prefix(19))
      from = Date().addingTimeInterval(-2)
      let more = try ucRows(agent, ["--start", start])
      let known = Set(recent.suffix(2000).map { $0.time + "|" + $0.msg })
      recent += more.filter { !known.contains($0.time + "|" + $0.msg) }
      recent.sort { $0.time < $1.time }
      try check(users, agent)
      if try systemAttempt(users, agent, recent, started, plan.ends, other) { return }
      try require(try readPair() == values, "Layout changed")
      try require(
        !recent.contains(where: {
          $0.time >= started
            && ($0.msg.hasPrefix("Login Status:") || $0.msg.contains("XPC: Disconnect")
              || $0.msg == "=== Universal Control Disabled ===")
        }),
        "Session or intent changed")
      if let state = PeerEvidence.read(recent, pid: agent, pair: plan.ends, now: stamp()) {
        if let knownPeer = other { try require(state.peer == knownPeer, "Peer changed") }
        other = state.peer
        report.direction = state.direction
        report.lastView = state.time
        if (initial != nil || state.time >= started)
          && state.safeForRefresh(recent, pid: agent, now: stamp())
        {
          try refreshExisting(users, agent, plan, state, started)
          return
        }
        try waitForPeer(state, recent, agent, started, empty: false)
      } else {
        report.direction = nil
        try waitForPeer(nil, recent, agent, started, empty: false)
      }
    }
    send(.expired)
  }
}
