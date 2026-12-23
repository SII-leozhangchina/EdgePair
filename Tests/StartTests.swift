import Foundation

@main struct StartTests {
  static func main() {
    let b = "AAAAAAAA"
    let m = "BBBBBBBB"
    func e(_ ms: Int, _ msg: String, _ pid: Int = 1) -> Row {
      Row(
        time: "2026-01-01 10:00:" + String(format: "%02d.%03d", ms / 1000, ms % 1000),
        pid: pid, msg: msg, cat: "SDNearbyAgentCore")
    }
    let change = e(121, "Activity level changed 11 (User) -> 1 (Disabled)")
    let login = e(100, "Multiple users logged in changed: yes")
    let broadcast = e(301, "NearbyInfo sending activity level original: 0x1")
    let other = e(302, "NearbyInfo sending activity level original: 0xb", 2)
    let a = Activity.read([login, change, broadcast, other], service: 1)
    precondition(a.computed == 1 && a.prepared == 1 && a.coincidentLogin)
    precondition(!Activity.read([change, broadcast], service: 1).coincidentLogin)
    precondition(!Activity.read([e(0, login.msg), change], service: 1).coincidentLogin)
    precondition(Activity.read([e(100, broadcast.msg + "f")], service: 1).prepared == nil)
    let loss = e(1, "Disconnected, update connections: [\(b) (connected)] -> []")
    let gate = Gate(remote: b, home: m, loss: loss.time)
    let lines = [
      loss, e(200, "IDS \(b): Remote Synced Devices: [[\(b),\(m)]]"),
      e(
        210,
        "Device views: [\(b): <SYNC:[\(b),\(m)],CONN:[\(b)],SRC:''>, \(m): <SYNC:[\(b),\(m)],CONN:[\(m)],SRC:''>]"
      ),
      e(211, "Selected circle: [\(b),\(m)]"), e(212, "Display Layout Links: []"),
    ]
    let now = e(5000, "").time
    let mutual = gate.current(lines, 1, asOf: now)!
    let single = PeerEvidence(peer: b, home: m, time: e(211, "").time, direction: .oneWay)
    let ack = e(450, "IDS \(b): Receive Message: clock: []")
    precondition(single.lastReceipt([ack], pid: 1, since: loss.time) == ack.time)
    precondition(single.lastReceipt([ack], pid: 2, since: loss.time) == nil)
    precondition(single.lastReceipt([ack], pid: 1, since: now) == nil)
    precondition(mutual.lastReceipt([ack], pid: 1, since: loss.time) == nil)
    precondition(!gate.ready(lines + [ack], 1, asOf: e(1000, "").time))
    precondition((1.2...1.3).contains(mutual.nextCheck(empty: true, now: e(1000, "").time)))
    precondition((2.2...2.3).contains(mutual.nextCheck(empty: false, now: e(1000, "").time)))
    precondition(single.nextCheck(empty: false, now: e(1000, "").time) == 4)
    precondition(gate.ready(lines, 1, asOf: now))
    for v in [
      "Source Ready:", "Source Begin:", "Target Begin:", "Display Layout Links: [x]",
      "XPC: Disconnect", "IDS \(b): Remote Connected Devices: [[[\(b),\(m)]: []]]",
    ] {
      precondition(!gate.ready(lines + [e(350, v)], 1, asOf: now))
    }
    let connected = e(
      3100, "Connected, update connections: [\(b) (connecting)] -> [\(b) (connected)]")
    for (p, target, expected) in [(1, b, true), (2, b, false), (1, m, false)] {
      precondition(
        (newLink([connected], pid: p, since: loss.time, peer: target) != nil) == expected)
    }
    precondition(newLink([connected], pid: 1, since: now, peer: b) == nil)
    precondition(
      newLink([connected, e(3200, "XPC: Disconnect")], pid: 1, since: loss.time, peer: b) == nil)
    print(
      "PASS · receipt isolation, stability timings, matching native connection, login correlation and level snapshots"
    )
  }
}
