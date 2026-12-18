import Foundation

struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ text: String) { description = text }
}

func require(_ ok: Bool, _ text: String) throws { if !ok { throw Failure(text) } }

/// Fail closed if another writer moved the preference head.
/// The system preferences service offers no atomic compare-and-swap here.
func compareAndWrite<T: Equatable>(
  _ expected: T, _ next: T, read: () throws -> T, write: (T) throws -> Void
) throws {
  try require(try read() == expected, "Conflicting preferences")
  try write(next)
  try require(try read() == next, "Read-back mismatch")
}
