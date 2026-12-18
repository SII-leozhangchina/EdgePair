import Foundation
import UniversalControl

func code(_ id: UniversalControlDeviceID) -> String { String(id.uuidValue.uuidString.prefix(8)) }
struct Plan {
  let prior: Values, old: Config, blank: Config
  let remote: String, home: String, loss: String
  var gate: Gate { Gate(remote: remote, home: home, loss: loss) }
  init(_ prior: Values, _ rows: [Row]) throws {
    let e = try emptySince(rows)
    guard let peer = peerID(e.msg), let data = prior["Configuration"] else {
      throw Failure("No single disconnect")
    }
    let current = try validated(prior)
    try require(current.links().isEmpty, "Existing layout")
    let history = try History(data)
    try require(history.path.count > 1, "Missing history")
    let old = try history.at(history.path[1])
    let links = old.links()
    try require(links.count == 1, "Multiple links")
    let link = links[0].link
    let x = code(link.display1.deviceID)
    let y = code(link.display2.deviceID)
    try require(x != y && (x == peer || y == peer), "Different peer")
    self.prior = prior
    self.old = old
    blank = current
    remote = peer
    home = x == peer ? y : x
    loss = e.time
  }
  func candidate() throws -> Values {
    let l = old.links()[0].link
    let result = try pair(blank.addingLinks([l]))
    let c = try validated(result)
    try require(
      same(c, l) && same(c.merging(blank), l) && same(blank.merging(c), l), "Merge failed")
    return result
  }
}
