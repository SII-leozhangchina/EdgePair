import Foundation

@main struct ReceiverTests {
  static func main() {
    let cc = 41
    let uc = 77
    let start = "AirPlay session started: test"
    let end = "AirPlay session ended: test"
    let enable = "=== Universal Control Enabled ==="
    func time(_ s: String) -> String { "2026-08-08 12:00:" + s }
    func row(
      _ secs: String, _ text: String, _ pid: Int = 41, _ category: String = "AirPlayReceiverCore"
    ) -> Row {
      Row(time: time(secs), pid: pid, msg: text, cat: category)
    }
    let a = row("02.000", start)
    let b = row("06.001", end)
    let normal = [row("06.000", enable, uc, "ENBL")]
    let later = time("09.200")
    let live = #"pid 41(ControlCenter): [test] PreventUserIdleDisplaySleep named: "AirPlay active""#
    precondition(Receiver.hasAssertion(live, cc) && !Receiver.hasAssertion(live, cc + 1))
    precondition(!Receiver.hasAssertion(#"pid 41(Other): named: "AirPlay active""#, cc))
    let closed = Receiver.decode([b, a], cc)
    var stillHeld = closed
    stillHeld.holdsDisplay = true
    precondition(stillHeld.busy && !stillHeld.permitsRepair(normal, uc, later))
    precondition(!closed.busy && closed.completed.count == 1)
    precondition(closed.endedWithUCOn(normal, uc, time("07.000")))
    precondition(!closed.permitsRepair(normal, uc, time("09.000")))
    precondition(closed.permitsRepair(normal, uc, later))
    precondition(!closed.permitsRepair(normal, uc, "2026-08-08 14:00:10.000"))
    precondition(!closed.permitsRepair(normal, uc + 1, later))
    precondition(!closed.permitsRepair([], uc, later))
    precondition(!closed.permitsRepair([row("06.600", enable, uc, "ENBL")], uc, later))
    precondition(
      !closed.permitsRepair(
        normal + [row("08.000", "=== Universal Control Disabled ===", uc, "ENBL")], uc, later))
    precondition(!Receiver.decode([b], cc).permitsRepair(normal, uc, later))
    precondition(Receiver.decode([a, row("06.001", end, cc + 1)], cc).busy)
    precondition(Receiver.decode([a, row("06.001", end, cc, "Other")], cc).busy)
    let active = Receiver.decode([a, b, row("08.000", start)], cc)
    precondition(active.busy && !active.permitsRepair(normal, uc, later))
    let overlap = Receiver.decode([a, row("03.000", start), b], cc)
    precondition(overlap.ambiguous && !overlap.permitsRepair(normal, uc, later))
    precondition(
      Phase.waitingDisplay.cancellable && Phase.displaySaved.cancellable
        && !Phase.writing.cancellable)
    let lock = row("08.000", "Login Status: 'unlocked' -> 'locked'", uc, "LOGN")
    let unlock = row("09.000", "Login Status: 'locked' -> 'unlocked'", uc, "LOGN")
    let switched = row("08.000", "Login Status: 'unlocked' -> 'offConsole'", uc, "LOGN")
    func valid(_ events: [Row]) -> Bool { closed.completedUnlock(events, since: a.time, agent: uc) }
    precondition(valid([]) && valid([lock, unlock]))
    precondition(!valid([lock]) && !valid([switched, unlock]) && !valid([unlock, lock]))
    precondition(!valid([lock, unlock, lock, unlock]))
    precondition(!valid([row("03.000", lock.msg, uc, "LOGN"), unlock]))
    precondition(!valid([lock, row("09.000", unlock.msg, uc + 1, "LOGN")]))
    precondition(!active.completedUnlock([lock, unlock], since: a.time, agent: uc))
    let loss = "Disconnected ABCD1234, update connections: [ABCD1234 (disconnecting)] -> []"
    precondition(undoPeer(row("02.000", loss, uc, "CONN")) == "ABCD1234")
    precondition(undoPeer(row("02.000", loss, uc, "OTHER")) == nil)
    precondition(
      undoPeer(
        row("02.000", loss.replacingOccurrences(of: "[ABCD1234", with: "[AA001122"), uc, "CONN"))
        == nil)
    precondition(
      undoPeer(
        row(
          "02.000", loss.replacingOccurrences(of: "-> []", with: "-> [ABCD1234 (connected)]"), uc,
          "CONN")) == nil)
    print("Completed unlock and single-peer disconnect checks passed.")
    print("AirPlay receiver, timing, switch, session overlap and cancellation checks passed.")
  }
}
