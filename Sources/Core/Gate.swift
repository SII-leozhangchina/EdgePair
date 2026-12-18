import Foundation

struct Gate {
  let remote: String
  let home: String
  let loss: String
  var endpoints: Set<String> { [remote, home] }
  // Require both speaking identities, reciprocal SYNC membership, a
  // two-member selected circle, no connected peer, and a BRIEF stable period.
  func ready(_ rows: [Row], _ process: Int, asOf: String) -> Bool {
    guard let last = try? emptySince(rows), last.time == loss, peerID(last.msg) == remote,
      last.pid == process
    else { return false }
    guard remote != home else { return false }
    let events = rows.filter { $0.time >= loss && $0.pid == process }
    guard let c = events.last(where: { $0.msg.hasPrefix("Selected circle:") }),
      countCircle(c.msg) == 2, Set(ids(c.msg)) == endpoints,
      let v = events.last(where: { $0.msg.hasPrefix("Device views:") }), near(c, v),
      !v.msg.contains("private"), v.time <= c.time
    else { return false }
    let list = views(v.msg)
    guard list.count == 2, list.allSatisfy({ $0.1 == endpoints }),
      list.allSatisfy({ item in
        guard let entry = v.msg.components(separatedBy: item.0 + ": <SYNC:").dropFirst().first
        else { return false }
        let part = entry.prefix(while: { $0 != ">" })
        return part.contains("CONN:[" + item.0 + "]")
      })
    else { return false }
    guard let r = events.last(where: { $0.msg.contains("Remote Synced Devices:") }),
      ids(r.msg).first == remote, !r.msg.contains("private"), ids(r.msg).count == 3,
      Set(ids(r.msg).dropFirst()) == endpoints
    else { return false }
    if events.contains(where: {
      $0.time > c.time
        && ($0.msg.contains("XPC: Disconnect") || $0.msg.hasPrefix("Login Status:")
          || $0.msg.contains("Device Unavailable") || $0.msg.contains("Device Lost SF")
          || $0.msg.contains("Excluded the following") || $0.msg.contains("update connections:")
          || $0.msg.contains("Target Ready: edge="))
    }) {
      return false
    }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    guard let a = f.date(from: c.time), let b = f.date(from: asOf),
      let sync = f.date(from: r.time), (0...1800).contains(b.timeIntervalSince(sync))
    else { return false }
    return (2...1800).contains(b.timeIntervalSince(a))
  }
}
