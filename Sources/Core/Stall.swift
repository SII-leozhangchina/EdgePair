import Foundation

enum Stall {
  // A zero-device timer alone is normal. Also require loss, local exclusion,
  // an idle peer, and no discovery or file-transfer signal after the timer.
  static func evidence(_ rows: [Row], uc: [Row], view: PeerEvidence, now: String) -> Bool {
    guard view.direction == .localLost,
      let timer = rows.last(where: { $0.msg.contains("[NearbyInfo] Rescan timer") }),
      timer.cat == "SFBLEScanner", timer.msg == "[NearbyInfo] Rescan timer stop: 0 device(s)",
      (120...1200).contains(PeerEvidence.elapsed(timer.time, now) ?? -1),
      (0...900).contains(PeerEvidence.elapsed(view.time, now) ?? -1),
      let lost = uc.last(where: { $0.msg.contains("Device Unavailable") }),
      ids(lost.msg) == [view.peer], lost.time <= view.time,
      let remote = uc.last(where: { $0.msg.contains("Remote Connected Devices:") }),
      closeTimes(remote.time, view.time),
      remote.msg.hasPrefix("IDS \(view.peer): Remote Connected Devices: [[[\(view.peer)]:"),
      !remote.msg.contains("private"),
      !rows.contains(where: { $0.time >= timer.time && $0.msg != timer.msg }),
      !uc.contains(where: { row in
        row.time >= lost.time
          && [
            "Device Available", "Device Found SF", "Source Ready:", "Target Ready:",
            "Source Begin:", "Target Begin:", "update connections:", "XPC: Disconnect",
            "Login Status:",
          ].contains(where: row.msg.contains)
      })
    else { return false }
    return true
  }

  static func oldEnough(_ text: String) -> Bool {
    let parts = text.split(separator: "-")
    guard !parts.isEmpty, parts.count <= 2 else { return false }
    let clock = parts.last!.split(separator: ":")
    let nums = clock.compactMap { Int($0) }
    guard (2...3).contains(clock.count), nums.count == clock.count,
      nums.allSatisfy({ $0 >= 0 })
    else { return false }
    if parts.count == 2 { return (Int(parts[0]) ?? 0) > 0 }
    return nums[nums.count - 2] >= 30 || (nums.count == 3 && nums[0] > 0)
  }
}
