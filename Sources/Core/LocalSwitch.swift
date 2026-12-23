import Foundation

enum LocalSwitch: String, Codable {
  case normal, off, unknown

  static func decode(_ value: CFPropertyList?) -> Self {
    guard let value else { return .normal }
    guard CFGetTypeID(value) == CFBooleanGetTypeID(), let flag = value as? Bool else {
      return .unknown
    }
    return flag ? .off : .normal
  }

  static let domain = "com.apple.universalcontrol" as CFString
  static let key = "Disable" as CFString
  static func read() -> Self {
    decode(
      CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost))
  }
  static var managed: Bool { CFPreferencesAppValueIsForced(key, domain) }
  static func daemon(_ rows: [Row], _ agent: Int) -> Row? {
    rows.last {
      $0.pid == agent && $0.cat == "ENBL"
        && ($0.msg == "=== Universal Control Disabled ==="
          || $0.msg == "=== Universal Control Enabled ===")
    }
  }
  static func canEnable(_ rows: [Row], _ agent: Int, setting: Self, forced: Bool) -> Bool {
    guard setting == .off, !forced, let stop = daemon(rows, agent),
      stop.msg == "=== Universal Control Disabled ===",
      rows.contains(where: {
        $0.cat == "ENBL" && $0.time <= stop.time && near($0, stop)
          && $0.msg == "User preference disabled, Universal Control is not allowed"
      })
    else { return false }
    if let state = latestConnection(rows), state.pid == agent, classify(state.msg) != .empty {
      return false
    }
    return !rows.contains {
      $0.pid == agent && $0.time >= stop.time
        && (inputActivity($0.msg) || $0.msg.contains("XPC: Disconnect")
          || $0.msg.hasPrefix("Login Status:"))
    }
  }
  static func confirmed(_ rows: [Row], _ agent: Int, since: String) -> Bool {
    guard let event = daemon(rows, agent), event.time >= since,
      event.msg == "=== Universal Control Enabled ==="
    else { return false }
    return !cancelledByUser(rows, pid: agent, since: since)
  }
}
