import Foundation

enum LinkState: String, Codable {
  case connected, empty, changing, unknown
}

enum Phase: String, Codable {
  case inspected, waiting, writing, observing, recovered, expired, rolledBack, restored, stopped,
    uncertain, checkingPeer, checkingGroup, waitingPeer, waitingForList, activeLink, noGroup,
    scannerRestart, enabling, enableUnconfirmed

  case waitingDisplay, checkingDisplay, displaySaved

  var cancellable: Bool {
    self == .displaySaved || self == .waitingDisplay || self == .checkingDisplay || self == .waiting
      || self == .checkingPeer || self == .checkingGroup || self == .waitingPeer
      || self == .waitingForList || self == .activeLink
  }
}

/// Only this small summary leaves the helper. User names, identifiers,
/// preference bytes and original log messages never go to the interface.
struct Report: Codable {
  var phase: Phase = .inspected
  var accounts = 0
  var front = false
  var eligible = false
  var supported = false
  var build = ""
  var status: LinkState = .unknown
  var lastChange: String?
  var level: Int?
  var links: Int?
  var ready = false
  var canRecover = false
  var canUndo = false
  var direction: Direction?
  var lastView: String?
  var lastReceipt: String?
  var localSwitch: LocalSwitch = .normal
  var canEnable = false
  var canRepairDisplay = false
  var receiverBusy = false
  var canStart = false
  var stall = false
  var scanReset = false
  var attempted = false
  var peerReplied = false
  var refreshedBack = false
  var activity: Activity?

  static func inspect(_ users: Users, rows: [Row], host: Host) -> Report {
    var r = Report()
    r.accounts = users.gui.count
    r.front = users.front && users.currentSession && !users.locked
    r.eligible = users.baseline
    r.supported = host.supported
    r.build = host.build
    r.localSwitch = LocalSwitch.read()
    r.level = notice()
    r.activity = Activity.recent()
    if let last = latestConnection(rows) {
      r.lastChange = last.time
      if let process = pid("UniversalControl"), process == last.pid {
        r.status = classify(last.msg)
        if r.status == .connected
          && rows.contains(where: { e in
            e.pid == process && e.time > last.time
              && (e.msg.hasPrefix("Login Status:") || e.msg.contains("XPC: Disconnect")
                || e.msg == "=== Universal Control Disabled ===")
          })
        {
          r.status = .unknown
        }
      }
    }
    return r
  }
}

func classify(_ message: String) -> LinkState {
  guard !message.contains("private"), message.contains("update connections:"),
    let end = message.components(separatedBy: " -> ").last
  else { return .unknown }
  if end == "[]" { return .empty }
  if end.contains("(connected)") { return .connected }
  if ["(pending)", "(connecting)", "(disconnecting)"].contains(where: { end.contains($0) }) {
    return .changing
  }
  return .unknown
}

struct Host {
  let build: String
  let model: String
  init(build: String? = nil, model: String? = nil) {
    self.build = build ?? cmd("/usr/bin/sw_vers", "-buildVersion") ?? "?"
    self.model = model ?? cmd("/usr/sbin/sysctl", "-n", "hw.model") ?? "?"
  }
  var supported: Bool {
    #if arch(arm64)
      return build == "26B131" && model == "Mac18,5"
    #else
      return false
    #endif
  }
}

let archiveRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[
  0
]
.appendingPathComponent("EdgePair", isDirectory: true).appendingPathComponent(
  "Backups", isDirectory: true)
