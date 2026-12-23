import Foundation

@main struct SwitchTests {
  static func main() throws {
    func event(_ n: Int, _ m: String, _ pid: Int = 9, _ cat: String = "ENBL") -> Row {
      Row(time: String(format: "2026-12-01 10:00:%02d.000", n), pid: pid, msg: m, cat: cat)
    }
    precondition(LocalSwitch.decode(kCFBooleanTrue) == .off)
    precondition(LocalSwitch.decode(kCFBooleanFalse) == .normal)
    precondition(LocalSwitch.decode(nil) == .normal)
    precondition(LocalSwitch.decode(1 as NSNumber) == .unknown)
    precondition(LocalSwitch.decode("0" as CFString) == .unknown)
    let cause = event(0, "User preference disabled, Universal Control is not allowed")
    let disabled = event(0, "=== Universal Control Disabled ===")
    let enabled = event(2, "=== Universal Control Enabled ===")
    let stop = [cause, disabled]
    func offer(_ r: [Row], _ s: LocalSwitch = .off, _ forced: Bool = false) -> Bool {
      LocalSwitch.canEnable(r, 9, setting: s, forced: forced)
    }
    precondition(offer(stop))
    precondition(!offer([]) && !offer([disabled]) && !offer([cause]))
    precondition(!offer(stop, .normal) && !offer(stop, .unknown) && !offer(stop, .off, true))
    precondition(!offer([event(0, cause.msg, 11), disabled]))
    precondition(!offer([event(0, cause.msg, 9, "OTHER"), disabled]))
    precondition(!offer([cause, event(1, disabled.msg)]))
    for message in [
      enabled.msg, "XPC: Disconnect", "Source Ready:", "Target Begin:",
      "Login Status: 'locked' -> 'unlocked'",
      "Connected, update connections: [] -> [1234ABCD (connected)]",
    ] {
      precondition(!offer(stop + [event(1, message)]))
    }
    let since = event(1, "").time
    precondition(LocalSwitch.confirmed(stop + [enabled], 9, since: since))
    precondition(!LocalSwitch.confirmed(stop + [enabled], 8, since: since))
    precondition(!LocalSwitch.confirmed(stop + [enabled], 9, since: event(3, "").time))
    precondition(!LocalSwitch.confirmed(stop + [enabled, event(3, disabled.msg)], 9, since: since))
    precondition(
      !LocalSwitch.confirmed(stop + [enabled, event(3, "XPC: Disconnect")], 9, since: since))
    let b = "AAAABBBB"
    let m = "11112222"
    let view = [
      event(4, "IDS \(b): Remote Synced Devices: [[\(b),\(m)]]"),
      event(4, "IDS \(b): Remote Connected Devices: [[[\(b)]: [\(b): 1]]]"),
      event(
        4,
        "Device views: [\(b): <SYNC:[\(b),\(m)],CONN:[\(b)],SRC:''>, \(m): <SYNC:[\(b),\(m)],CONN:[\(m)],SRC:''>]"
      ),
      event(4, "Selected circle: [\(b),\(m)]"),
    ]
    let receipt = "IDS \(b): Receive Message: clock: []"
    let empty = "Display Layout Links: []"
    func ready(_ r: [Row]) -> Bool {
      let now = event(10, "").time
      return PeerEvidence.read(r, pid: 9, pair: [b, m], now: now)?.safeForRefresh(
        r, pid: 9, now: now) == true
    }
    let real = view + [event(5, receipt), event(5, empty)]
    precondition(ready(stop + [enabled] + real))
    precondition(!ready(stop + real))
    precondition(!ready(real + [event(6, disabled.msg)]))
    precondition(!ready(real + [event(6, enabled.msg)]))
    for boundary in [enabled, event(2, "Login Status: 'locked' -> 'unlocked'")] {
      precondition(!ready([event(1, empty), boundary] + view + [event(5, receipt)]))
      precondition(!ready([event(1, receipt), boundary] + view + [event(5, empty)]))
      precondition(ready([boundary] + real))
    }
    print(
      "PASS · explicit local preference, managed settings, daemon confirmation, session boundaries")
  }
}
