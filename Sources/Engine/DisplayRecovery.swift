import Foundation
import UniversalControl

// Correlate one previous working pair, an actual receiver interval, a remote
// layout deletion, and the final idle state. Do not loosen the normal write gate.
struct DisplayRecovery {
  let prior: Values
  let target: String
  let home: String
  let loss: String
  let blank: Config
  let old: Config
  var ends: Set<String> { [target, home] }
  static func tag(_ c: Config) -> String {
    c.digest.prefix(4).map { String(format: "%02X", $0) }.joined()
  }
  init(_ values: Values, _ events: [Row], _ agent: Int, _ receiver: Receiver) throws {
    let last = try emptySince(events)
    let rows = events.filter { $0.pid == agent }
    let conn = rows.filter { $0.msg.contains("update connections:") }
    guard last.pid == agent, last.cat == "CONN",
      let peer = ids(last.msg).first,
      last.msg == "Disconnected \(peer), update connections: [\(peer) (disconnecting)] -> []"
        || last.msg == "Connection severed, update connections: [\(peer) (disconnecting)] -> []",
      let active = conn.last(where: { classify($0.msg) == .connected }), peerID(active.msg) == peer,
      active.time < last.time, let data = values["Configuration"]
    else { throw Failure("No complete connection history") }
    let blank = try validated(values)
    let history = try History(data)
    try require(blank.links().isEmpty && history.path.count > 1, "No removed link")
    let old = try history.at(history.path[1])
    try require(old.links().count == 1, "Ambiguous previous layout")
    let link = old.links()[0].link
    let a = code(link.display1.deviceID)
    let b = code(link.display2.deviceID)
    try require(a != b && (a == peer || b == peer), "Peer mismatch")
    let home = a == peer ? b : a
    let segment = rows.filter { $0.time >= active.time }
    guard
      let change = segment.last(where: {
        $0.cat == "SYNC" && $0.msg.hasPrefix("Configuration Changed:")
      }),
      change.msg.hasPrefix("Configuration Changed: \(Self.tag(old)):["),
      change.msg.hasSuffix("] -> \(Self.tag(blank)):[]"),
      change.msg.contains("\(a):\(UUID(uuid: link.display1.displayUUID.rawValue).uuidString)"),
      change.msg.contains("\(b):\(UUID(uuid: link.display2.displayUUID.rawValue).uuidString)"),
      !change.msg.contains("private"),
      segment.contains(where: {
        $0.cat == "SYNC" && $0.msg == "IDS \(peer): New Config: \(Self.tag(blank)) (Not Merged)"
          && near($0, change)
      }),
      let session = receiver.completed.last(where: {
        $0.begin > active.time && (0...20).contains(PeerEvidence.elapsed($0.end, change.time) ?? -1)
      }),
      segment.contains(where: {
        $0.cat == "ENBL" && $0.msg == "=== Universal Control Disabled ==="
          && closeTimes($0.time, session.begin)
      }),
      segment.contains(where: {
        $0.cat == "ENBL" && $0.msg == "=== Universal Control Enabled ==="
          && closeTimes($0.time, session.end)
      }),
      segment.contains(where: {
        $0.cat == "CONN" && $0.msg.contains("[\(peer) (connected)] -> [\(peer) (disconnecting)]")
          && closeTimes($0.time, session.begin)
      }),
      segment.contains(where: {
        $0.cat == "EVNT" && $0.time < session.begin && $0.msg.contains("Target Ready:")
          && ids($0.msg).first == peer
      }),
      receiver.completedUnlock(events, since: active.time, agent: agent),
      !segment.contains(where: {
        $0.msg.contains("XPC: Disconnect")
          || ($0.time >= session.begin && inputActivity($0.msg))
      }),
      !events.contains(where: {
        $0.time >= active.time && $0.pid != agent
          && ($0.msg.contains("update connections:") || inputActivity($0.msg))
      })
    else { throw Failure("No verified AirPlay deletion") }
    for r in conn where r.time >= active.time {
      guard r.cat == "CONN", let ends = r.msg.components(separatedBy: "update connections: ").last,
        !ends.contains("private"), Set(ids(ends)) == [peer],
        ends.components(separatedBy: " -> ").count == 2,
        ends.components(separatedBy: " -> ").allSatisfy({ str in
          str == "[]"
            || ["pending", "connecting", "connected", "disconnecting"].contains(where: {
              str == "[\(peer) (\($0))]"
            })
        })
      else { throw Failure("Additional connection") }
    }
    self.prior = values
    self.target = peer
    self.home = home
    self.loss = last.time
    self.blank = blank
    self.old = old
  }
  func ready(_ events: [Row], _ agent: Int, _ receiver: Receiver, _ now: String) -> Bool {
    guard receiver.permitsRepair(events, agent, now), let end = receiver.ended,
      let last = try? emptySince(events),
      last.pid == agent, last.time == loss
    else { return false }
    if idleExchange(events, agent, receiver, now) { return true }
    guard let state = PeerEvidence.read(events, pid: agent, pair: ends, now: now),
      state.peer == target, state.time > loss, state.time >= end,
      state.quiet(events, pid: agent, now: now),
      !events.contains(where: {
        $0.time >= end
          && ($0.msg.contains("XPC: Disconnect") || $0.msg.hasPrefix("Login Status:")
            || inputActivity($0.msg))
      })
    else { return false }
    let fresh = events.filter { $0.pid == agent && $0.time >= end }
    return fresh.contains(where: { $0.msg == "Display Layout Links: []" })
      && fresh.contains(where: { $0.msg.hasPrefix("IDS \(target): Receive Message: clock:") })
      && fresh.contains(where: {
        $0.msg.hasPrefix("IDS \(target): Remote Connected Devices: [[[\(target)]:")
      })
  }
  func candidate() throws -> Values {
    let link = old.links()[0].link
    let result = try pair(blank.addingLinks([link]))
    let next = try validated(result)
    try require(
      same(next, link) && same(next.merging(blank), link) && same(blank.merging(next), link),
      "Unstable layout")
    return result
  }
}

extension DisplayRecovery {
  // After unlock macOS can keep an unchanged device view and emit only
  // incremental acknowledgements. Require a full two-sided idle exchange
  // matching the removed link, then verify every subsequent message.
  func idleExchange(_ rows: [Row], _ agent: Int, _ receiver: Receiver, _ now: String) -> Bool {
    guard let end = receiver.ended, receiver.completedUnlock(rows, since: loss, agent: agent) else {
      return false
    }
    let since = rows.filter { $0.time >= end }
    let marker = Self.tag(blank)
    let link = old.links()[0].link
    let uuid1 = UUID(uuid: link.display1.displayUUID.rawValue).uuidString
    let uuid2 = UUID(uuid: link.display2.displayUUID.rawValue).uuidString
    let (peerID, localID) = code(link.display1.deviceID) == target ? (uuid1, uuid2) : (uuid2, uuid1)
    guard
      since.allSatisfy({ e in
        e.pid == agent && !inputActivity(e.msg)
          && ![
            "XPC: Disconnect", "Device Unavailable", "Device Lost SF", "Excluded the following",
            "update connections:", "Configuration Changed:",
          ].contains(where: e.msg.contains)
          && (!e.msg.hasPrefix("Display Layout Links:") || e.msg == "Display Layout Links: []")
          && (!e.msg.contains("New Config:")
            || e.msg == "IDS \(target): New Config: \(marker) (Not Merged)")
      })
    else { return false }
    let unlock = since.last(where: { $0.msg.hasPrefix("Login Status:") })?.time ?? end
    let msgs = since.filter {
      $0.cat == "SYNC"
        && ($0.msg.contains("Receive Message: clock:") || $0.msg.contains("Send Message: clock:"))
    }
    guard let first = msgs.first, first.msg.hasPrefix("IDS \(target): Send Message:"),
      first.msg.contains("config: [S: '\(marker)', R: '', V: '\(marker):[]']"),
      first.msg.contains("V: '[[\(home)]:"), first.msg.contains("V: '[\(home):\(localID): CGRect("),
      first.msg.contains("V: 'nil'"), !first.msg.contains("private"),
      let reply = msgs.first(where: { $0.msg.contains("Receive Message:") }),
      reply.time > first.time,
      reply.msg.hasPrefix("IDS \(target): Receive Message:"),
      reply.msg.contains("config: [S&R: '\(marker)', V: '\(marker):[]']"),
      reply.msg.contains("V: '[[\(target)]:"),
      reply.msg.contains("V: '[\(target):\(peerID): CGRect("),
      reply.msg.contains("V: 'nil'"), !reply.msg.contains("private"),
      msgs.prefix(while: { $0.time < reply.time }).allSatisfy({ $0.msg == first.msg }),
      let view = since.last(where: { $0.msg.hasPrefix("Device views:") }), near(view, reply),
      let state = PeerEvidence.read(
        since.filter { $0.time <= view.time }, pid: agent, pair: ends, now: now),
      state.peer == target, state.direction == .oneWay || state.direction == .mutual,
      (3...900).contains(PeerEvidence.elapsed(state.time, now) ?? -1),
      let remote = since.last(where: { $0.msg.contains("Remote Connected Devices:") }),
      near(remote, reply),
      remote.msg.hasPrefix("IDS \(target): Remote Connected Devices: [[[\(target)]:"),
      since.last(where: { $0.msg.hasPrefix("Selected circle:") })?.time == state.time,
      since.last(where: { $0.msg.contains("Remote Synced Devices:") }).map({ near($0, reply) })
        == true,
      since.contains(where: {
        $0.msg == "IDS \(target): New Config: \(marker) (Not Merged)" && near($0, reply)
      }),
      let last = msgs.last(where: { $0.msg.hasPrefix("IDS \(target): Receive Message:") }),
      last.time > unlock, (0...900).contains(PeerEvidence.elapsed(last.time, now) ?? -1),
      msgs.contains(where: { $0.time >= unlock && $0.msg.hasPrefix("IDS \(target): Send Message:") }
      )
    else { return false }
    return msgs.filter { $0.time >= reply.time && $0.msg != reply.msg }.allSatisfy { row in
      let v = row.msg
      return v.hasPrefix("IDS \(target): ") && v.contains("config: [S&R: '\(marker)', V: '']")
        && !v.contains("private")
        && ["connDevices", "displayLayout", "srcDevice", "syncDevices"].allSatisfy { part in
          let pieces = v.components(separatedBy: ", " + part + ": [")
          return pieces.count == 2
            && pieces[1].components(separatedBy: "], ").first?.hasSuffix("V: ''") == true
        }
    }
  }
}
