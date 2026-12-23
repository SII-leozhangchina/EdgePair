import Foundation

struct Gate {
  let remote: String
  let home: String
  let loss: String
  var endpoints: Set<String> { [remote, home] }
  // Both stages require the same explicit loss event. The receipt of a message
  // alone never authorizes a write.
  func disconnected(_ rows: [Row], _ process: Int) -> Bool {
    guard remote != home, let last = try? emptySince(rows), last.time == loss,
      peerID(last.msg) == remote, last.pid == process
    else { return false }
    if let layout = rows.last(where: {
      $0.pid == process && $0.time >= loss && $0.msg.hasPrefix("Display Layout Links:")
    }), layout.msg != "Display Layout Links: []" {
      return false
    }
    return true
  }
  func current(_ rows: [Row], _ process: Int, asOf: String) -> PeerEvidence? {
    PeerEvidence.read(rows.filter { $0.time >= loss }, pid: process, pair: endpoints, now: asOf)
  }
  func ready(_ rows: [Row], _ process: Int, asOf: String) -> Bool {
    guard disconnected(rows, process),
      let v = current(rows, process, asOf: asOf),
      v.peer == remote, v.home == home, v.direction == .mutual,
      let r = rows.last(where: { $0.pid == process && $0.msg.contains("Remote Synced Devices:") }),
      (0...1800).contains(PeerEvidence.elapsed(r.time, asOf) ?? -1),
      (2...1800).contains(PeerEvidence.elapsed(v.time, asOf) ?? -1),
      !rows.contains(where: {
        $0.pid == process && $0.time > v.time && $0.msg.hasPrefix("Login Status:")
      })
    else { return false }
    return true
  }
}
