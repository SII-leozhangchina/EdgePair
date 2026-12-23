import Foundation

// Only retain times and event types. Receiver logs may contain names.
struct Receiver {
  var open: Bool = false
  var started: String?
  var ended: String?
  var completed: [(begin: String, end: String)] = []
  var ambiguous = false
  var holdsDisplay = false
  // A live power assertion vetoes a write even if the start event aged out.
  // An absent assertion alone is never proof that AirPlay ended.
  static func hasAssertion(_ text: String, _ cc: Int) -> Bool {
    text.split(separator: "\n").contains { line in
      line.contains("pid \(cc)(ControlCenter):")
        && (line.contains("named: \"AirPlay active\"")
          || line.contains("named: \"com.apple.airplay.audio\""))
    }
  }
  static func read() throws -> Receiver {
    guard let cc = pid("ControlCenter") else { throw Failure("No active Control Center") }
    let image = "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter"
    let queryText =
      "process == \"ControlCenter\" AND userID == \(getuid()) AND processIdentifier == \(cc) AND processImagePath == \"\(image)\" AND category == \"AirPlayReceiverCore\" AND (eventMessage CONTAINS \"AirPlay session started:\" OR eventMessage CONTAINS \"AirPlay session ended:\")"
    let rows = try query(["--last", "6h"], queryText)
    let power = try shell("/usr/bin/pmset", ["-g", "assertions"])
    var result = decode(rows, cc)
    result.holdsDisplay = hasAssertion(String(decoding: power, as: UTF8.self), cc)
    try require(pid("ControlCenter") == cc, "Changed receiver process")
    return result
  }
  static func decode(_ rows: [Row], _ cc: Int) -> Receiver {
    var state = Receiver()
    for r in rows.filter({ $0.pid == cc && $0.cat == "AirPlayReceiverCore" }).sorted(by: {
      $0.time < $1.time
    }) {
      if r.msg.contains("AirPlay session started:") {
        if state.open { state.ambiguous = true }
        state.started = r.time
        state.open = true
      } else if r.msg.contains("AirPlay session ended:") {
        if state.open, let start = state.started, start < r.time {
          state.completed.append((start, r.time))
        }
        state.ended = r.time
        state.open = false
      }
    }
    return state
  }
  var busy: Bool { open || ambiguous || holdsDisplay }
  func endedWithUCOn(_ events: [Row], _ agent: Int, _ now: String) -> Bool {
    guard !busy, let end = ended, completed.last?.end == end,
      (0...7200).contains(PeerEvidence.elapsed(end, now) ?? -1),
      let enabled = LocalSwitch.daemon(events, agent),
      enabled.msg == "=== Universal Control Enabled ===", closeTimes(end, enabled.time)
    else { return false }
    return true
  }
  func permitsRepair(_ events: [Row], _ agent: Int, _ now: String) -> Bool {
    guard endedWithUCOn(events, agent, now), let end = ended else { return false }
    return (PeerEvidence.elapsed(end, now) ?? -1) >= 3
  }
}

extension Receiver {
  // Only for a new, explicit run. A lock or switch during a run still cancels it.
  func completedUnlock(_ events: [Row], since: String, agent: Int) -> Bool {
    let changes = events.filter { $0.time >= since && $0.msg.hasPrefix("Login Status:") }
    if changes.isEmpty { return true }
    guard !busy, let end = ended, changes.count == 2, changes[0].time > end,
      changes[1].time > changes[0].time,
      changes.allSatisfy({ $0.pid == agent && $0.cat == "LOGN" }),
      changes[0].msg == "Login Status: 'unlocked' -> 'locked'",
      changes[1].msg == "Login Status: 'locked' -> 'unlocked'"
    else { return false }
    return true
  }
}
