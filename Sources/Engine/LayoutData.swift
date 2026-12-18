import Darwin
import Foundation
import UniversalControl

// Offline configuration and synthetic layout only. No manager, XPC or preference setters.
typealias Config = UniversalControlConfiguration
typealias Link = UniversalControlLink
typealias Dict = [String: Any]
func decode(_ d: Data) throws -> Dict {
  guard let p = try PropertyListSerialization.propertyList(from: d, format: nil) as? Dict else {
    throw Failure("Malformed layout")
  }
  return p
}
func encode(_ p: Dict) throws -> Data {
  try PropertyListSerialization.data(fromPropertyList: p, format: .binary, options: 0)
}
func readPair() throws -> [String: Data] {
  var pair = [String: Data]()
  for key in ["Configuration", "ConfigurationID"] {
    guard
      let d = CFPreferencesCopyValue(
        key as CFString, "com.apple.universalcontrol" as CFString, kCFPreferencesCurrentUser,
        kCFPreferencesCurrentHost) as? Data
    else {
      throw Failure("Missing preference")
    }
    pair[key] = d
  }
  return pair
}
func validated(_ p: [String: Data]) throws -> Config {
  guard let d = p["Configuration"], d.count < 4_000_000, let id = p["ConfigurationID"],
    id.count == 32
  else { throw Failure("Bad pair size") }
  let top = try decode(d)
  try require((top["vers"] as? Int) == 3 && (top["head"] as? Data) == id, "Invalid layout head")
  let c = try Config(data: d)
  try require(c.digest == id, "Digest mismatch")
  return c
}
func pair(_ c: Config) throws -> [String: Data] {
  let p = ["Configuration": try c.encoded(), "ConfigurationID": c.digest]
  let check = try validated(p)
  try require(check.links().count == c.links().count, "Layout round trip failed")
  return p
}
func same(_ c: Config, _ link: Link) -> Bool {
  let ls = c.links()
  return ls.count == 1 && ls[0].link == link
}
struct History {
  let base: Dict
  let rows: [[Any]]
  var index = [Data: Int]()
  var parents = [[Data]]()
  var ticks = [Int64]()
  var path = [Int]()
  init(_ d: Data) throws {
    base = try decode(d)
    guard let r = base["heap"] as? [[Any]], r.count <= 4096, let head = base["head"] as? Data,
      let refs = base["refs"] as? Dict, refs.isEmpty
    else { throw Failure("Unsupported history") }
    rows = r
    for (i, v) in r.enumerated() {
      guard v.count >= 4, let key = v[0] as? Data, key.count == 32, index[key] == nil,
        let t = v[1] as? Int64, let n = v[2] as? Int, (0...8).contains(n), v.count >= 4 + n,
        let par = Array(v[3..<(3 + n)]) as? [Data], let count = v[3 + n] as? Int,
        count == v.count - 4 - n
      else { throw Failure("Bad history node") }
      index[key] = i
      parents.append(par)
      ticks.append(t)
    }
    try require(index[head] != nil, "No current node")
    var here = index[head]
    var seen = Set<Int>()
    while let i = here {
      try require(seen.insert(i).inserted, "Cycle in history")
      if path.last.map({ ticks[$0] != ticks[i] }) ?? true { path.append(i) }
      if parents[i].count != 1 { break }
      here = index[parents[i][0]]
    }
  }
  // Only retain the chosen node and its reachable ancestors. Skip intermediate
  // same-millisecond records when choosing the history points to compare.
  func at(_ i: Int) throws -> Config {
    var seen = Set<Int>()
    var pending = [i]
    while let j = pending.popLast() {
      if !seen.insert(j).inserted { continue }
      pending += parents[j].compactMap { index[$0] }
    }
    var p = base
    p["heap"] = rows.indices.filter { seen.contains($0) }.map { rows[$0] }
    let head = rows[i][0] as! Data
    p["head"] = head
    return try validated(["Configuration": encode(p), "ConfigurationID": head])
  }
}
