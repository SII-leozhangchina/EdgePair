import Darwin
import Foundation

extension Engine {
  func serviceMatches(_ service: Int) -> Bool {
    guard service > 1, service < Int(Int32.max), getuid() == geteuid(), getuid() != 0,
      pid("sharingd") == service,
      let text = cmd("/bin/launchctl", "print", "gui/\(getuid())/com.apple.sharingd"),
      text.contains("program = /usr/libexec/sharingd\n"),
      text.contains("state = running\n"), text.contains("pid = \(service)\n"),
      let process = cmd(
        "/bin/ps", "-p", String(service), "-o", "uid=", "-o", "etime=", "-o", "comm=")
    else { return false }
    let fields = process.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    return fields.count == 3 && fields[0] == String(getuid())
      && fields[2] == "/usr/libexec/sharingd" && Stall.oldEnough(fields[1])
  }

  func stalled(_ state: PeerEvidence, _ rows: [Row], _ agent: Int) -> Int? {
    guard state.direction == .localLost, let service = pid("sharingd"), serviceMatches(service)
    else { return nil }
    let terms = [
      "[NearbyInfo] Rescan timer", "BLE NearbyInfo found", "BLE NearbyInfo changed",
      "[NearbyInfo] Bluetooth scanning", "[NearbyInfo] Start scan", "Transfer started",
      "Transfer in progress", "Sending file", "Receiving file", "AirDrop transfer", "File transfer",
    ]
    let filter = terms.map { "eventMessage CONTAINS \"\($0)\"" }.joined(separator: " OR ")
    let source =
      "process == \"sharingd\" AND userID == \(getuid()) AND processIdentifier == \(service)"
    guard let nearby = try? query(["--last", "21m"], source + " AND (" + filter + ")"),
      Stall.evidence(nearby, uc: rows.filter { $0.pid == agent }, view: state, now: stamp())
    else { return nil }
    return service
  }

  func resetIfStillStalled(_ users: Users, _ agent: Int, _ values: Values, _ expected: PeerEvidence)
    throws -> Bool
  {
    guard allowedScanner, report.stall, expected.direction == .localLost else { return false }
    let rows = try live(users, agent, values)
    guard let state = PeerEvidence.read(rows, pid: agent, pair: expected.endpoints, now: stamp()),
      expected.time == state.time && state.peer == expected.peer,
      let service = stalled(state, rows, agent)
    else { return false }
    let fresh = try live(users, agent, values)
    guard let next = PeerEvidence.read(fresh, pid: agent, pair: expected.endpoints, now: stamp()),
      next.time == state.time && next.direction == .localLost,
      next.peer == expected.peer, stalled(next, fresh, agent) == service, serviceMatches(service)
    else { return false }
    try check(users, agent)
    try require(try !Receiver.read().busy, "AirPlay in progress")
    try check(users, agent)
    try require(serviceMatches(service), "Service changed")
    allowedScanner = false
    try require(kill(pid_t(service), SIGTERM) == 0, "Could not request service exit")
    report.scanReset = true
    send(.scannerRestart)
    for _ in 0..<16 {
      usleep(500000)
      try check(users, agent)
      if let new = pid("sharingd"), new != service { return true }
    }
    throw Failure("No verified relaunch")
  }
}
