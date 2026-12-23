import CoreGraphics
import Darwin
import Foundation
import SystemConfiguration

func shell(_ path: String, _ args: [String]) throws -> Data {
  let process = Process()
  let pipe = Pipe()
  process.executableURL = URL(fileURLWithPath: path)
  process.arguments = args
  process.standardOutput = pipe
  process.standardError = FileHandle.nullDevice
  try process.run()
  let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
  process.waitUntilExit()
  if process.terminationStatus != 0 { throw Failure("Command failed") }
  return bytes
}
func cmd(_ path: String, _ args: String...) -> String? {
  guard let b = try? shell(path, args) else { return nil }
  return String(decoding: b, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}
func pid(_ name: String) -> Int? {
  Int(cmd("/usr/bin/pgrep", "-u", String(getuid()), "-x", name) ?? "")
}
func notice() -> Int? {
  guard let r = cmd("/usr/bin/notifyutil", "-g", "com.apple.sharing.activity-level-changed"),
    let v = r.split(separator: " ").last
  else { return nil }
  return Int(v)
}
struct Users: Equatable {
  var names = Set<String>()
  var gui = Set<String>()
  var console = ""
  var front = false
  var locked = false
  var currentSession = false
  init() {
    setutxent()
    while let u = getutxent() {
      var entry = u.pointee
      if entry.ut_type != USER_PROCESS { continue }
      let s = withUnsafeBytes(of: &entry.ut_user) {
        String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
      }
      if !s.isEmpty && s != "_mbsetupuser" { names.insert(s) }
    }
    endutxent()
    console = SCDynamicStoreCopyConsoleUser(nil, nil, nil) as String? ?? ""
    if let d = SCDynamicStoreCreate(nil, "UCCheck" as CFString, nil, nil),
      let v = SCDynamicStoreCopyValue(d, "State:/Users/ConsoleUser" as CFString) as? [String: Any],
      let list = v["SessionInfo"] as? [[String: Any]]
    {
      for item in list {
        if let name = item["kCGSSessionUserNameKey"] as? String,
          item["kCGSessionLoginDoneKey"] as? Bool == true && !name.isEmpty
        {
          gui.insert(name)
          if name == console && item["kCGSSessionOnConsoleKey"] as? Bool == true {
            front = true
            locked = item["CGSSessionScreenIsLocked"] as? Bool == true
          }
        }
      }
    }
    if let session = CGSessionCopyCurrentDictionary() as? [String: Any] {
      currentSession =
        session["kCGSSessionOnConsoleKey"] as? Bool == true
        && session["kCGSessionLoginDoneKey"] as? Bool == true
        && session["kCGSSessionUserNameKey"] as? String == console
      if currentSession { locked = locked || session["CGSSessionScreenIsLocked"] as? Bool == true }
    }
  }

  var baseline: Bool {
    eligible(
      console: console, active: NSUserName(), gui: gui, logins: names,
      foreground: front && currentSession, locked: locked) && getuid() == geteuid() && getuid() != 0
  }
}
func eligible(
  console: String, active: String, gui: Set<String>, logins: Set<String>, foreground: Bool,
  locked: Bool
) -> Bool {
  !locked && foreground && gui.count == 2 && gui == logins && gui.contains(active)
    && active == console
}
struct Row {
  let time: String
  let pid: Int
  let msg: String
  let cat: String
}
let ucImage = "/System/Library/CoreServices/UniversalControl.app/Contents/MacOS/UniversalControl"
func belongsToAccount(_ fields: [String: Any]) -> Bool {
  fields["userID"] as? Int == Int(getuid()) && fields["processImagePath"] as? String == ucImage
    && fields["subsystem"] as? String == "com.apple.universalcontrol"
}
func query(_ window: [String], _ pred: String, checkUC: Bool = false) throws -> [Row] {
  let b = try shell(
    "/usr/bin/log", ["show", "--style", "ndjson", "--info"] + window + ["--predicate", pred])
  return b.split(separator: 10).compactMap { line in
    guard let d = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
      let t = d["timestamp"] as? String, let pid = d["processID"] as? Int,
      let msg = d["eventMessage"] as? String, let cat = d["category"] as? String
    else { return nil }
    if checkUC && !belongsToAccount(d) { return nil }
    return Row(time: String(t.prefix(23)), pid: pid, msg: msg, cat: cat)
  }
}
func matches(_ pattern: String, _ s: String) -> [String] {
  guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
  return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap {
    Range($0.range, in: s).map { String(s[$0]) }
  }
}
func near(_ a: Row, _ b: Row) -> Bool {
  if a.pid != b.pid { return false }
  return closeTimes(a.time, b.time)
}
func closeTimes(_ a: String, _ b: String) -> Bool {
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
  guard let x = f.date(from: a), let y = f.date(from: b) else { return false }
  return abs(x.timeIntervalSince(y)) <= 0.0501
}

let keys = [
  "Configuration Changed:", "New Config:", "User preference disabled",
  "Universal Control Disabled ===", "Universal Control Enabled ===",
  "Device views:", "Remote Connected Devices:", "Display Layout Links:", "Source Ready:",
  "Target Begin:", "Source Begin:", "Magic Edge:", "Device Available", "Device Found SF",
  "Send Message: clock:", "Receive Message: clock:", "Device Unavailable", "Device Lost SF",
  "Remote Synced Devices:",
  "Selected circle:", "update connections:", "Target Ready:", "Login Status:",
  "Excluded the following unavailable devices", "XPC: Disconnect",
]
func ucRows(_ p: Int?, _ window: [String]) throws -> [Row] {
  let clause = keys.map { "eventMessage CONTAINS \"\($0)\"" }.joined(separator: " OR ")
  let proc = p.map { " AND processIdentifier == \($0)" } ?? ""
  let pred =
    "process == \"UniversalControl\" AND userID == \(getuid()) AND subsystem == \"com.apple.universalcontrol\""
    + proc + " AND (" + clause + ")"
  return try query(window, pred, checkUC: true)
}
func accountRows() throws -> [Row] {
  try ucRows(nil, ["--last", "24h"]).sorted { $0.time < $1.time }
}
func ids(_ s: String) -> [String] { matches(#"\b[A-F0-9]{8}\b"#, s) }
func countCircle(_ s: String) -> Int? {
  guard s.hasPrefix("Selected circle: ["), !s.contains("private") else { return nil }
  let v = ids(s)
  return v.isEmpty && !s.hasSuffix("[]") ? nil : v.count
}
// Input is an Apple "Device views" event, not a transport discovery record.
// A one-way view requires exactly two unredacted rows, each containing itself.
func views(_ text: String) -> [(String, Set<String>)] {
  guard text.hasPrefix("Device views: ["), !text.contains("private") else { return [] }
  let parts = matches(#"[A-F0-9]{8}: <SYNC:\[[A-F0-9, ]*\]"#, text)
  guard parts.count == 2, text.components(separatedBy: "<SYNC:").count == 3 else { return [] }
  let result = parts.compactMap { part -> (String, Set<String>)? in
    let all = ids(part)
    guard let first = all.first, all.dropFirst().contains(first) else { return nil }
    return (first, Set(all.dropFirst()))
  }
  guard result.count == 2, result[0].0 != result[1].0 else { return [] }
  return result
}
func peerID(_ event: String) -> String? {
  guard event.contains("update connections:"), !event.contains("private"),
    let state = event.components(separatedBy: "update connections: ").last
  else { return nil }
  let sides = state.components(separatedBy: " -> ")
  guard sides.count == 2 else { return nil }
  let list = sides[1] == "[]" ? sides[0] : sides[1]
  guard matches(#"^\[[A-F0-9]{8} \(connected\)\]$"#, list).count == 1 else { return nil }
  return ids(list).first
}
func stamp(_ d: Date = Date()) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
  return f.string(from: d)
}
func latestConnection(_ rows: [Row]) -> Row? {
  rows.last { $0.msg.contains("update connections:") }
}
func inputActivity(_ msg: String) -> Bool {
  ["Target Ready:", "Source Ready:", "Target Begin:", "Source Begin:"].contains(where: msg.contains)
}
func cancelledByUser(_ rows: [Row], pid: Int, since: String) -> Bool {
  rows.contains {
    $0.pid == pid && $0.time >= since
      && ($0.msg.hasPrefix("Login Status:") || $0.msg.contains("XPC: Disconnect")
        || $0.msg == "=== Universal Control Disabled ===")
  }
}
func newLink(_ rows: [Row], pid: Int, since: String, peer: String) -> Row? {
  guard let e = latestConnection(rows), e.pid == pid, e.time >= since,
    classify(e.msg) == .connected, peerID(e.msg) == peer,
    !cancelledByUser(rows, pid: pid, since: since)
  else { return nil }
  return e
}
func emptySince(_ rows: [Row]) throws -> Row {
  guard let e = latestConnection(rows), !e.msg.contains("private"), e.msg.hasSuffix(" -> []") else {
    if latestConnection(rows)?.msg.components(separatedBy: " -> ").last?.contains("(connected)")
      == true
    {
      throw Failure("Recent connection")
    }
    throw Failure("Unknown connection state")
  }
  try require(
    !rows.contains { $0.time >= e.time && inputActivity($0.msg) },
    "Subsequent input activity")
  return e
}

// In the disconnecting -> empty event the service repeats the peer twice.
// Accept that exact single-peer form, never two different endpoints.
func undoPeer(_ event: Row) -> String? {
  guard event.cat == "CONN", !event.msg.contains("private"), event.msg.hasSuffix(" -> []") else {
    return nil
  }
  let a = ids(event.msg)
  guard let id = a.first else { return nil }
  if a.count == 1 { return id }
  if event.msg == "Disconnected \(id), update connections: [\(id) (disconnecting)] -> []" {
    return id
  }
  return nil
}
