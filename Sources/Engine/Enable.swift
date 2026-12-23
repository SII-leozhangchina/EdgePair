import Foundation

extension Engine {
  // Only the separately labelled button can reach this path. Never repeat it in
  // response to a later switch change, timeout, or an uncooperative peer.
  func enableLocal(_ users: Users, _ agent: Int, _ values: Values) throws -> String {
    let checks = try ucRows(agent, ["--last", "24h"])
    try check(users, agent, inspection: true)
    try require(
      report.canEnable
        && LocalSwitch.canEnable(
          checks, agent, setting: LocalSwitch.read(),
          forced: LocalSwitch.managed),
      "Local preference changed")
    try require(try latest() == values, "Layout changed")
    try require(
      Users() == users && pid("UniversalControl") == agent && LocalSwitch.read() == .off
        && !LocalSwitch.managed, "Cannot enable here")
    try require(try !Receiver.read().busy, "AirPlay receiver running")
    let start = stamp()
    send(.enabling)
    CFPreferencesSetValue(
      LocalSwitch.key, nil, LocalSwitch.domain, kCFPreferencesCurrentUser,
      kCFPreferencesCurrentHost)
    try require(
      CFPreferencesSynchronize(
        LocalSwitch.domain, kCFPreferencesCurrentUser,
        kCFPreferencesCurrentHost), "Preference save failed")
    report.localSwitch = LocalSwitch.read()
    report.canEnable = false
    for i in 0..<16 {
      usleep(350000)
      let recent = try ucRows(
        agent, i >= 10 ? ["--last", "2m"] : ["--start", String(start.prefix(19))]
      ).sorted { $0.time < $1.time }
      try check(users, agent)
      try require(!cancelledByUser(recent, pid: agent, since: start), "Changed during activation")
      if LocalSwitch.confirmed(recent, agent, since: start) { return start }
    }
    throw Failure("Activation not confirmed")
  }
}
