import Darwin
import Foundation
import UniversalControl

typealias Values = [String: Data]
let domain = "com.apple.universalcontrol" as CFString
let keys2 = Set(["Configuration", "ConfigurationID"])
func disk(_ url: URL) throws -> Values {
  let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
  try require(
    isPrivate(attrs, .typeRegular)
      && ((attrs[.size] as? NSNumber)?.intValue ?? Int.max) < 4_500_000, "Invalid backup")
  let data = try Data(contentsOf: url)
  guard let v = try decode(data) as? Values, Set(v.keys) == keys2 else {
    throw Failure("Unexpected keys")
  }
  _ = try validated(v)
  return v
}
func checkedSet(
  _ expected: Values, _ next: Values, read: () throws -> Values, write: (Values) throws -> Void
) throws {
  try require(Set(expected.keys) == keys2 && Set(next.keys) == keys2, "Unexpected keys")
  _ = try validated(next)
  try compareAndWrite(expected, next, read: read, write: write)
}
func publish(_ values: Values) throws {
  CFPreferencesSetMultiple(
    values as CFDictionary, nil, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
  try require(
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost),
    "Cannot save")
}
func latest() throws -> Values {
  try require(
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost),
    "Cannot refresh")
  return try readPair()
}
struct Snapshot {
  let original: Values, addition: Values
  let endpoints: Set<String>
  init(_ path: String) throws {
    let root = URL(fileURLWithPath: path, isDirectory: true)
    try checkFolder(root)
    let orig = try disk(root.appendingPathComponent("original.plist"))
    let added = try disk(root.appendingPathComponent("candidate-offline.plist"))
    let a = try validated(orig)
    let b = try validated(added)
    guard let data = orig["Configuration"], a.links().count <= 1, b.links().count == 1 else {
      throw Failure("Unexpected layout")
    }
    let history = try History(data)
    let old: Config
    if a.links().isEmpty {
      try require(history.path.count > 1, "Insufficient history")
      old = try history.at(history.path[1])
    } else {
      // An already linked configuration can be its own reference. A merged
      // head can lack a unique previous step. Never infer one on this path.
      old = a
      guard let newData = added["Configuration"], a.digest != b.digest,
        try History(newData).index[a.digest] != nil,
        a.merging(b).digest == b.digest && b.merging(a).digest == b.digest
      else { throw Failure("Mismatched revision") }
    }
    let link = b.links()[0].link
    try require(
      same(old, link) && same(b.merging(a), link) && same(a.merging(b), link), "Inconsistent backup"
    )
    let set = Set(
      [link.display1.deviceID, link.display2.deviceID].map {
        String($0.uuidValue.uuidString.prefix(8))
      })
    try require(set.count == 2, "Ambiguous endpoints")
    original = orig
    addition = added
    endpoints = set
  }
}

private let fm = FileManager.default
func isPrivate(_ attrs: [FileAttributeKey: Any], _ type: FileAttributeType) -> Bool {
  attrs[.type] as? FileAttributeType == type
    && (attrs[.ownerAccountID] as? NSNumber)?.uint32Value == getuid()
    && ((attrs[.posixPermissions] as? NSNumber)?.intValue ?? 511) & 0o077 == 0
}
func checkFolder(_ url: URL) throws {
  try require(isPrivate(try fm.attributesOfItem(atPath: url.path), .typeDirectory), "Unsafe folder")
}

func withLock(_ action: () throws -> Void) throws {
  for dir in [archiveRoot.deletingLastPathComponent(), archiveRoot] {
    if !fm.fileExists(atPath: dir.path) {
      try fm.createDirectory(
        at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    }
    try checkFolder(dir)
  }
  let fd = open(
    archiveRoot.appendingPathComponent(".lock").path, O_RDWR | O_CREAT | O_NOFOLLOW, 0o600)
  guard fd >= 0 else { throw Failure("No lock file") }
  defer { close(fd) }
  try require(flock(fd, LOCK_EX | LOCK_NB) == 0, "Busy")
  try action()
}

func save(_ before: Values, _ after: Values) throws -> Snapshot {
  let dir = archiveRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
  try fm.createDirectory(
    at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
  for (name, value) in [("original.plist", before), ("candidate-offline.plist", after)] {
    try encode(value).write(to: dir.appendingPathComponent(name), options: .withoutOverwriting)
  }
  let pair = try Snapshot(dir.path)
  try require(pair.original == before && pair.addition == after, "Backup mismatch")
  return pair
}

func uniqueBackup(_ current: Values) -> Snapshot? {
  do {
    try checkFolder(archiveRoot.deletingLastPathComponent())
    try checkFolder(archiveRoot)
    let dirs = try fm.contentsOfDirectory(
      at: archiveRoot, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
    var found: Snapshot?
    for dir in dirs where UUID(uuidString: dir.lastPathComponent) != nil {
      if let pair = try? Snapshot(dir.path), pair.addition == current {
        if found != nil { return nil }
        found = pair
      }
    }
    return found
  } catch { return nil }
}
