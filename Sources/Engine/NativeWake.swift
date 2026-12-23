import Darwin
import Foundation

/// Wake a waiting run on a relevant native event. The bytes are discarded.
/// Only the normal, validated history query may determine a state transition.
final class NativeWake {
  private let child = Process()
  private let output = Pipe()
  private let trigger = DispatchSemaphore(value: 0)
  private let mutex = NSLock()
  private var pending = false
  private var cancelled = false
  private var closed = false
  private var stop: DispatchSourceSignal?

  init(_ agent: Int) {
    let terms = [
      "Display Layout Links:", "Remote Connected Devices:", "Universal Control Disabled ===",
      "Device views:", "Device Unavailable", "Selected circle:", "update connections:",
      "Login Status:",
      "Remote Synced Devices:", "XPC: Disconnect", "Receive Message: clock:",
    ]
    let condition = terms.map { "eventMessage CONTAINS \"\($0)\"" }.joined(separator: " OR ")
    let predicate =
      "userID == \(getuid()) AND subsystem == \"com.apple.universalcontrol\" AND (" + condition
      + ")"
    child.executableURL = URL(fileURLWithPath: "/usr/bin/log")
    child.arguments = [
      "stream", "--level", "info", "--style", "ndjson", "--process", String(agent),
      "--predicate", predicate, "--timeout", "30m",
    ]
    child.standardOutput = output
    child.standardError = FileHandle.nullDevice
    do { try child.run() } catch { return }
    output.fileHandleForReading.readabilityHandler = { [weak self] handle in
      if handle.availableData.isEmpty {
        handle.readabilityHandler = nil
        return
      }
      self?.notify()
    }
    // The app's Stop button sends SIGTERM. End the scoped stream too.
    signal(SIGTERM, SIG_IGN)
    let source = DispatchSource.makeSignalSource(
      signal: SIGTERM, queue: .global(qos: .userInitiated))
    source.setEventHandler { [weak self] in self?.notify(stop: true) }
    stop = source
    source.resume()
  }

  private func notify(stop: Bool = false) {
    mutex.lock()
    defer { mutex.unlock() }
    if closed { return }
    if stop { cancelled = true }
    if !pending {
      pending = true
      trigger.signal()
    }
  }
  func check() throws {
    mutex.lock()
    defer { mutex.unlock() }
    if cancelled { throw Failure("Stopped by user") }
  }
  func wait(_ seconds: TimeInterval) throws {
    try check()
    if trigger.wait(timeout: .now() + seconds) == .success {
      mutex.lock()
      pending = false
      mutex.unlock()
      // Allow records emitted as a group to reach the history query.
      usleep(180_000)
    }
    try check()
  }
  func close() {
    mutex.lock()
    if closed {
      mutex.unlock()
      return
    }
    closed = true
    mutex.unlock()
    stop?.cancel()
    output.fileHandleForReading.readabilityHandler = nil
    if child.isRunning {
      child.terminate()
      child.waitUntilExit()
    }
  }
  deinit { close() }
}
