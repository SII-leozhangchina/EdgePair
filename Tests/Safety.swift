import Foundation

@main struct Safety {
  static func main() throws {
    let alice = "sample-a"
    let bob = "sample-b"
    let both: Set<String> = [alice, bob]
    func session(
      _ active: String, _ names: Set<String>, locked: Bool = false, onScreen: Bool = true
    ) -> Bool {
      eligible(
        console: alice, active: active, gui: both, logins: names, foreground: onScreen,
        locked: locked)
    }
    precondition(session(alice, both))
    precondition(!session(bob, both))
    precondition(!session(alice, [alice]))
    precondition(!session(alice, both, locked: true))
    precondition(!session(alice, both, onScreen: false))
    precondition(!Host(build: "other", model: "Mac18,5").supported)
    precondition(!Host(build: "26B131", model: "unknown").supported)

    let b = "A0000000"
    let m = "B0000000"
    func event(_ t: Int, _ message: String, _ p: Int = 42) -> Row {
      Row(
        time: "2025-01-01 09:00:" + String(format: "%02d", t) + ".000", pid: p, msg: message,
        cat: "TEST")
    }
    let lost = event(0, "Disconnected, update connections: [\(b) (connected)] -> []")
    let remote = event(1, "IDS \(b): Remote Synced Devices: [[\(b),\(m)]]")
    let views = event(
      1,
      "Device views: [\(b): <SYNC:[\(b),\(m)],CONN:[\(b)],SRC:''>, \(m): <SYNC:[\(b),\(m)],CONN:[\(m)],SRC:''>]"
    )
    let selection = event(1, "Selected circle: [\(b),\(m)]")
    let evidence = [lost, remote, views, selection]
    let gate = Gate(remote: b, home: m, loss: lost.time)
    let date = event(5, "").time
    func allowed(_ rows: [Row]) -> Bool { gate.ready(rows, 42, asOf: date) }
    precondition(allowed(evidence))
    precondition(!gate.ready(evidence, 42, asOf: event(2, "").time))
    precondition(!gate.ready(evidence, 42, asOf: "2025-01-01 10:00:00.000"))
    precondition(!gate.ready(evidence, 7, asOf: date))
    precondition(!allowed([lost, views, selection]))
    precondition(!allowed([lost, remote, selection]))
    precondition(!allowed([lost, remote, views]))
    precondition(
      !allowed([lost, event(1, "IDS \(b): Remote Synced Devices: [[\(b)]]"), views, selection]))
    let connected = "Connected, update connections: [] -> [\(b) (connected)]"
    for message in [
      "Device views: <private>", "Selected circle: []", "Selected circle: [\(m)]",
      "Selected circle: [\(m),\(b),C0000000]", "Device Unavailable", "Device Lost SF",
      "Login Status: locked", "Target Ready: edge=right", "XPC: Disconnect",
      "IDS <private>: Remote Synced Devices: <private>", connected,
      "Connecting, update connections: [] -> [\(b) (connecting)]",
    ] {
      precondition(!allowed(evidence + [event(3, message)]), message)
    }
    precondition(classify(connected) == .connected)
    precondition(classify(lost.msg) == .empty)
    precondition(classify("update connections: <private> -> []") == .unknown)
    precondition(peerID("update connections: [\(b) (connected),\(m) (connected)] -> []") == nil)
    precondition(
      !belongsToAccount([
        "userID": Int(getuid()) + 1, "processImagePath": ucImage,
        "subsystem": "com.apple.universalcontrol",
      ]))
    precondition(
      !belongsToAccount([
        "userID": Int(getuid()), "processImagePath": "wrong",
        "subsystem": "com.apple.universalcontrol",
      ]))

    var memory = "old"
    var count = 0
    func swap(_ a: String, _ b: String) throws {
      try compareAndWrite(
        a, b, read: { memory },
        write: {
          memory = $0
          count += 1
        })
    }
    try swap("old", "new")
    precondition((try? swap("old", "another")) == nil)
    try swap("new", "old")
    precondition(count == 2 && memory == "old")
    let bad: Void? = try? compareAndWrite("old", "new", read: { memory }, write: { _ in })
    precondition(bad == nil)
    print("PASS · session, build, evidence, identity, timing, conflicts, rollback and read-back")
  }
}
