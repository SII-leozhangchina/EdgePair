import Foundation

@main struct Tests {
  static func main() throws {
    let a = "A0000000"
    let b = "B0000000"
    let pair: Set<String> = [a, b]
    func e(_ s: String, _ sec: Int = 0, _ p: Int = 37) -> Row {
      Row(time: String(format: "2026-01-01 08:00:%02d.010", sec), pid: p, msg: s, cat: "TEST")
    }
    let ack = e("IDS \(b): Remote Connected Devices: [[[\(b)]: [\(b): 5]]]")
    let recv = e("IDS \(b): Receive Message: clock: []", 1)
    let layout = e("Display Layout Links: []", 1)
    func events(_ both: Bool) -> [Row] {
      let list = both ? "[\(b),\(a)]" : "[\(b)]"
      let circle = both ? "[\(b),\(a)]" : "[\(a)]"
      return [
        e("IDS \(b): Remote Synced Devices: [\(list)]"), ack,
        e(
          "Device views: [\(b): <SYNC:\(list),CONN:[\(b)],SRC:''>, \(a): <SYNC:[\(b),\(a)],CONN:[\(a)],SRC:''>]"
        ),
        e("Selected circle: \(circle)"), recv, layout,
      ]
    }
    let at = e("", 5).time
    func state(_ rows: [Row]) -> PeerEvidence? {
      PeerEvidence.read(rows, pid: 37, pair: pair, now: at)
    }
    let first = events(false)
    let mutual = events(true)
    func safe(_ rows: [Row]) -> Bool { state(rows)?.safeForRefresh(rows, pid: 37, now: at) == true }
    precondition(state(first)?.direction == .oneWay && !safe(first))
    precondition(state(mutual)?.direction == .mutual && safe(mutual))
    precondition(safe(mutual + [e("Magic Edge: right", 1)]))
    precondition(!safe(mutual + [e("Magic Edge: right", 1), e("Source Begin:", 2)]))
    precondition(state(mutual)?.safeForRefresh(mutual, pid: 37, now: e("", 1).time) == false)
    precondition(!safe(mutual + [e("Selected circle: [<private>]", 2)]))
    precondition(!safe(mutual.filter { $0.msg != ack.msg }))
    precondition(!safe(mutual.filter { $0.msg != recv.msg }))
    precondition(!safe(mutual.filter { $0.msg != layout.msg }))
    let gone = [
      first[0], ack, e("Excluded the following unavailable devices: [\(b)]"),
      e("Device views: [\(a): <SYNC:[\(a)],CONN:[\(a)],SRC:''>]"), first[3],
    ]
    precondition(state(gone)?.direction == .localLost && !safe(gone))
    precondition(PeerEvidence.read(first, pid: 22, pair: pair, now: at) == nil)
    precondition(
      PeerEvidence.read(first, pid: 37, pair: pair, now: "2026-01-01 11:00:00.000") == nil)
    precondition(PeerEvidence.read(first, pid: 37, pair: [a, "C0000000"], now: at) == nil)
    precondition(state(first)?.safeForRefresh(first, pid: 37, now: e("", 1).time) == false)
    precondition(
      state(first)?.safeForRefresh(first, pid: 37, now: "2026-01-01 08:18:00.000") == false)
    for message in [
      "Target Ready: edge=left", "Device Lost SF", "XPC: Disconnect", "Device Unavailable",
      "Login Status: 'unlocked' -> 'locked'", "Display Layout Links: [x]", "Source Begin:",
      "Selected circle: []", "Device views: <private>", "IDS \(b): Remote Synced Devices: [[\(b)]]",
      "IDS \(b): Remote Connected Devices: [[[\(b),\(a)]: []]]",
      "Connected, update connections: [] -> [\(b) (connected)]",
      "Connecting, update connections: [] -> [\(b) (connecting)]", "Target Begin:",
    ] {
      precondition(!safe(first + [e(message, 3)]), message)
      precondition(!safe(mutual + [e(message, 3)]), message)
    }
    let timer = Row(
      time: "2026-01-01 07:57:00.000", pid: 19, msg: "[NearbyInfo] Rescan timer stop: 0 device(s)",
      cat: "SFBLEScanner")
    let idle = [e("IDS \(b): Device Unavailable")] + gone
    let local = state(gone)!
    precondition(Stall.evidence([timer], uc: idle, view: local, now: at))
    precondition(!Stall.evidence([timer], uc: idle, view: state(first)!, now: at))
    precondition(
      !Stall.evidence([timer], uc: idle + [e("Device Available", 3)], view: local, now: at))
    precondition(
      !Stall.evidence([timer], uc: idle + [e("Target Ready: edge=left", 3)], view: local, now: at))
    precondition(!Stall.evidence([timer], uc: idle, view: local, now: "2026-01-01 08:24:00.000"))
    precondition(!Stall.evidence([], uc: idle, view: local, now: at))
    for change in [
      "BLE NearbyInfo found", "Transfer started", "BLE NearbyInfo changed",
      "[NearbyInfo] Bluetooth scanning started",
    ] {
      precondition(!Stall.evidence([timer, e(change, 1)], uc: idle, view: local, now: at))
    }
    precondition(!Stall.oldEnough("28:50") && Stall.oldEnough("30:00"))
    precondition(!Stall.oldEnough("bad") && Stall.oldEnough("01:00:00"))
    print("PASS · stale scanner, service age, discovery resumption, transfer and live input guards")
    print(
      "PASS · local loss, one-way, mutual, stale evidence, PID, active input, malformed data and conflicting state"
    )
  }
}
