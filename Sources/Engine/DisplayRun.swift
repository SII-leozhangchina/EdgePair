import Foundation

extension Engine {
  // Explicit opt-in only. Wait for a real receiver end and an enabled, idle UC.
  // No switch or service operations. One layout repair, then only observe.
  func afterDisplay(_ users: Users, _ agent: Int, _ original: [Row], _ values: Values) throws {
    let started = stamp()
    let limit = ProcessInfo.processInfo.systemUptime + 1800
    let first = try Receiver.read()
    try require(report.canRepairDisplay && !first.ambiguous, "Display recovery unavailable")
    let basis = try DisplayRecovery(values, original, agent, first)
    var from = Date().addingTimeInterval(-15)
    let threshold = first.started
    var previous: [Row] = original.filter { $0.pid == agent }
    var repaired: String?
    var nextReceiverCheck = Date.distantPast
    var receiver = first
    while ProcessInfo.processInfo.systemUptime < limit {
      let window = String(stamp(from).prefix(19))
      from = Date().addingTimeInterval(-3)
      let more = try ucRows(agent, ["--start", window])
      let known = Set(previous.suffix(1500).map { $0.time + "|" + $0.msg })
      previous += more.filter { !known.contains($0.time + "|" + $0.msg) }
      previous.sort { $0.time < $1.time }
      try check(users, agent, inspection: true)
      try require(
        !cancelledByUser(previous, pid: agent, since: started), "Stopped by switch or user")
      if LocalSwitch.read() == .normal {
        report.localSwitch = .normal
        if connectedSince(repaired ?? started, previous, basis.target, agent) { return }
      }
      if Date() >= nextReceiverCheck && repaired == nil {
        receiver = try Receiver.read()
        try require(receiver.started == threshold && !receiver.ambiguous, "Receiver changed")
        nextReceiverCheck = Date().addingTimeInterval(4)
      }
      if repaired != nil {
        try check(users, agent)
        if report.phase != .displaySaved { send(.displaySaved) }
      } else if receiver.busy {
        if report.phase != .waitingDisplay { send(.waitingDisplay) }
      } else {
        report.receiverBusy = false
        try require(try readPair() == values, "Layout changed")
        if report.phase != .checkingDisplay { send(.checkingDisplay) }
        if basis.ready(previous, agent, receiver, stamp()) {
          let candidate = try basis.candidate()
          let snapshot = try save(values, candidate)
          let current = try ucRows(agent, ["--last", "6h"]).sorted { $0.time < $1.time }
          let verified = try Receiver.read()
          try check(users, agent)
          if connectedSince(started, current, basis.target, agent) { return }
          let proof = try DisplayRecovery(values, current, agent, verified)
          try require(
            proof.target == basis.target && proof.loss == basis.loss
              && verified.started == threshold && proof.ready(current, agent, verified, stamp())
              && !cancelledByUser(current, pid: agent, since: started) && !LocalSwitch.managed
              && ProcessInfo.processInfo.systemUptime < limit, "New state")
          try begin()
          let issued = stamp()
          try checkedSet(snapshot.original, snapshot.addition, read: latest, write: publish)
          report.links = 1
          report.attempted = true
          repaired = issued
          wake = NativeWake(agent)
          beganWrite = false
          send(.displaySaved)
        }
      }
      try wake?.wait(3)
    }
    send(.expired)
  }
}
