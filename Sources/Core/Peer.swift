import Foundation

// A saved screen relationship says nothing about current membership.
// Tie the last view, selection, and remote report to one process and both endpoints.
enum Direction: String, Codable { case localLost, oneWay, mutual, inUse }

struct PeerEvidence {
  let peer: String
  let home: String
  let time: String
  let direction: Direction
  var endpoints: Set<String> { [peer, home] }

  static func elapsed(_ time: String, _ now: String) -> Double? {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    guard let a = f.date(from: time), let b = f.date(from: now) else { return nil }
    return b.timeIntervalSince(a)
  }

  static func read(_ rows: [Row], pid: Int, pair: Set<String>, now: String) -> PeerEvidence? {
    let events = rows.filter { $0.pid == pid }
    guard pair.count == 2,
      let view = events.last(where: { $0.msg.hasPrefix("Device views:") }),
      let c = events.last(where: { $0.msg.hasPrefix("Selected circle:") }),
      let r = events.last(where: { $0.msg.contains("Remote Synced Devices:") }),
      view.time <= c.time, near(view, c),
      [view, c, r].allSatisfy({ row in
        !row.msg.contains("private") && (0...7200).contains(elapsed(row.time, now) ?? -1)
      }),
      let peer = ids(r.msg).first, pair.contains(peer),
      let home = pair.first(where: { $0 != peer })
    else { return nil }
    if let boundary = events.last(where: {
      $0.msg.hasPrefix("Login Status:") || $0.msg == "=== Universal Control Disabled ==="
        || $0.msg == "=== Universal Control Enabled ==="
    }) {
      guard !boundary.msg.hasSuffix("Disabled ==="), view.time >= boundary.time,
        r.time >= boundary.time
      else { return nil }
    }
    let single = "[\(peer)]"
    let doubles = ["[\(peer),\(home)]", "[\(home),\(peer)]"]
    let remoteLists = [single] + doubles
    guard
      let sent = remoteLists.first(where: { r.msg == "IDS \(peer): Remote Synced Devices: [\($0)]" }
      )
    else { return nil }
    let local = "[\(home)]"
    func result(_ d: Direction) -> PeerEvidence {
      PeerEvidence(peer: peer, home: home, time: c.time, direction: d)
    }
    let newer = events.filter { $0.time >= view.time }
    let invalid = [
      "Device Unavailable", "Device Lost SF", "XPC: Disconnect", "Excluded the following",
    ]
    guard
      !newer.contains(where: { e in
        (e.time > view.time && invalid.contains(where: e.msg.contains))
          || (e.msg.hasPrefix("Login Status:") && !e.msg.hasSuffix("-> 'unlocked'"))
      })
    else { return nil }
    if newer.contains(where: { row in
      [
        "Target Ready:", "Source Ready:", "Target Begin:", "Source Begin:", "update connections:",
        "XPC: Disconnect",
      ].contains(where: row.msg.contains)
        || (row.msg.hasPrefix("Display Layout Links:") && !row.msg.hasSuffix("[]"))
    }) {
      return result(.inUse)
    }
    if let current = latestConnection(events), classify(current.msg) != .empty {
      return result(.inUse)
    }
    if let remote = events.last(where: { $0.msg.contains("Remote Connected Devices:") }),
      !remote.msg.hasPrefix("IDS \(peer): Remote Connected Devices: [[[\(peer)]:")
        || remote.msg.contains("private")
    {
      return nil
    }
    if c.msg == "Selected circle: " + local
      && view.msg == "Device views: [\(home): <SYNC:\(local),CONN:\(local),SRC:''>]"
      && events.contains(where: {
        near($0, view) && $0.msg == "Excluded the following unavailable devices: [\(peer)]"
      })
    {
      return result(.localLost)
    }
    let peerView = "\(peer): <SYNC:\(sent),CONN:\(single),SRC:''>"
    guard
      doubles.contains(where: { both in
        let homeView = "\(home): <SYNC:\(both),CONN:\(local),SRC:''>"
        return view.msg == "Device views: [\(peerView), \(homeView)]"
          || view.msg == "Device views: [\(homeView), \(peerView)]"
      })
    else { return nil }
    if sent == single && c.msg == "Selected circle: " + local { return result(.oneWay) }
    if sent != single && doubles.contains(where: { c.msg == "Selected circle: " + $0 }) {
      return result(.mutual)
    }
    return nil
  }

  // Used only to request a fresh version of the SAME link. Never establishes
  // that an intentional disconnection can be undone or that any other layout is safe.
  func safeForRefresh(_ rows: [Row], pid: Int, now: String) -> Bool {
    // A new view must not borrow proof of an idle layout from a previous login.
    let boundary = rows.last {
      $0.pid == pid
        && ($0.msg.hasPrefix("Login Status:") || $0.msg == "=== Universal Control Disabled ==="
          || $0.msg == "=== Universal Control Enabled ===")
    }
    let current = rows.filter { $0.pid == pid && $0.time >= (boundary?.time ?? "") }
    guard direction == .mutual, quiet(rows, pid: pid, now: now),
      current.contains(where: { $0.msg == "Display Layout Links: []" }),
      current.contains(where: { $0.msg.hasPrefix("IDS \(peer): Receive Message: clock:") }),
      let sync = rows.last(where: { $0.pid == pid && $0.msg.contains("Remote Synced Devices:") }),
      (0...900).contains(Self.elapsed(sync.time, now) ?? -1),
      (3...900).contains(Self.elapsed(time, now) ?? -1)
    else { return false }
    return true
  }

  func quiet(_ rows: [Row], pid: Int, now: String) -> Bool {
    guard direction == .oneWay || direction == .mutual,
      (2...7200).contains(Self.elapsed(time, now) ?? -1),
      Self.read(rows, pid: pid, pair: endpoints, now: now).map({
        $0.direction == direction && $0.time == time && $0.peer == peer
      }) == true
    else { return false }
    let own = rows.filter { $0.pid == pid }
    guard let remote = own.last(where: { $0.msg.contains("Remote Connected Devices:") }),
      remote.msg.hasPrefix("IDS \(peer): Remote Connected Devices: [[[\(peer)]:"),
      (0...7200).contains(Self.elapsed(remote.time, now) ?? -1),
      let fresh = own.last(where: { $0.msg.hasPrefix("IDS \(peer): Receive Message: clock:") }),
      (0...900).contains(Self.elapsed(fresh.time, now) ?? -1),
      let lastLayout = own.last(where: { $0.msg.hasPrefix("Display Layout Links:") }),
      lastLayout.msg == "Display Layout Links: []",
      !own.contains(where: {
        $0.time >= time
          && ($0.msg.contains("XPC: Disconnect")
            || ($0.msg.hasPrefix("Login Status:") && !$0.msg.hasSuffix("-> 'unlocked'")))
      })
    else { return false }
    if let last = latestConnection(rows) {
      guard last.pid == pid, last.time < time && classify(last.msg) == .empty else { return false }
    }
    return true
  }
}

extension PeerEvidence {
  // A fresh reply confirms transport only. It is never input to a write gate.
  func lastReceipt(_ rows: [Row], pid: Int, since: String) -> String? {
    guard direction == .oneWay else { return nil }
    return rows.last {
      $0.pid == pid && $0.time >= since && $0.msg.hasPrefix("IDS \(peer): Receive Message: clock:")
    }?.time
  }

  func nextCheck(empty: Bool, now: String) -> TimeInterval {
    let delay: TimeInterval = empty ? 2 : 3
    guard direction == .mutual, let age = Self.elapsed(time, now), age >= 0, age < delay
    else { return 4 }
    return max(0.15, delay - age + 0.05)
  }
}
