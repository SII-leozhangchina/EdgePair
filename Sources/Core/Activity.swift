import Foundation

// Report the last *local* sample. These values never authorize a write,
// a service restart or a success indication.
struct Activity: Codable {
  var computed: Int?
  var computedAt: String?
  var prepared: Int?
  var preparedAt: String?
  var coincidentLogin = false

  static func read(_ rows: [Row], service: Int) -> Activity {
    let own = rows.filter { $0.pid == service && $0.cat == "SDNearbyAgentCore" }
    var sample = Activity()
    if let change = own.last(where: { $0.msg.hasPrefix("Activity level changed") }),
      let suffix = change.msg.components(separatedBy: " -> ").dropFirst().only,
      let value = suffix.split(separator: " ").first, let n = Int(value), (0...15).contains(n)
    {
      sample.computed = n
      sample.computedAt = change.time
      if let multi = own.last(where: { $0.msg.hasPrefix("Multiple users logged in changed") }) {
        sample.coincidentLogin = n == 1 && multi.msg.hasSuffix(": yes") && near(change, multi)
      }
    }
    if let line = own.last(where: { $0.msg.contains("NearbyInfo sending activity level") }),
      let part = line.msg.components(separatedBy: "original: 0x").dropFirst().only,
      let token = part.split(separator: " ").first, let n = Int(token, radix: 16),
      (0...15).contains(n)
    {
      sample.prepared = n
      sample.preparedAt = line.time
    }
    return sample
  }
  static func recent() -> Activity? {
    guard let service = pid("sharingd") else { return nil }
    let source =
      "process == \"sharingd\" AND userID == \(getuid()) AND processIdentifier == \(service) AND category == \"SDNearbyAgentCore\""
    let mask =
      #" AND (eventMessage BEGINSWITH "Activity level changed" OR eventMessage BEGINSWITH "Multiple users logged in changed" OR eventMessage CONTAINS "NearbyInfo sending activity level")"#
    guard let events = try? query(["--last", "3h"], source + mask), pid("sharingd") == service
    else { return nil }
    return read(events, service: service)
  }
}
extension ArraySlice where Element == String {
  fileprivate var only: String? { count == 1 ? first : nil }
}
