import SwiftUI

/// The popover is disposable. The operation and its cancellation belong to the app.
@MainActor final class Store: ObservableObject {
  @Published var report = Report()
  @Published var scanning = false
  @Published var running = false
  @Published var cancelling = false
  @Published var checked: Date?
  @Published var began: Date?
  @Published var page: Page = .home
  enum Page { case home, details, confirm, undo }
  private var process: Process?

  func inspect() {
    guard !scanning && !running else { return }
    scanning = true
    let engine = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/EdgePairEngine")
    DispatchQueue.global(qos: .userInitiated).async {
      let host = Host()
      if host.supported && FileManager.default.isExecutableFile(atPath: engine.path) {
        DispatchQueue.main.async { self.launch("inspect") }
      } else {
        var summary = Report.inspect(Users(), rows: (try? accountRows()) ?? [], host: host)
        summary.supported = false
        let value = summary
        DispatchQueue.main.async { self.finish(value) }
      }
    }
  }
  func start() {
    guard
      !scanning && !running && report.phase == .inspected
        && (report.canStart || report.canRecover || report.canEnable || report.canRepairDisplay)
    else { return }
    running = true
    began = Date()
    page = .home
    if report.canRepairDisplay {
      launch("after-display")
      return
    }
    launch(report.canStart || report.canEnable ? "start" : "recover")
  }
  func submit(undo: Bool) {
    guard !running && !scanning && (undo ? report.canUndo : report.canRecover) else { return }
    running = true
    began = Date()
    page = .home
    launch(undo ? "undo" : "recover")
  }
  func stop() {
    guard running && report.phase.cancellable && !cancelling else { return }
    cancelling = true
    if let p = process, p.isRunning { p.terminate() }
  }
  private func finish(_ result: Report?) {
    if let value = result {
      report = value
    } else if scanning {
      report = Report(phase: .stopped)
    } else {
      report.phase = cancelling && report.phase.cancellable ? .stopped : .uncertain
    }
    if !scanning {
      report.canRepairDisplay = false
      report.canEnable = false
      report.canStart = false
      report.canRecover = false
      report.canUndo = false
    }
    process = nil
    checked = Date()
    scanning = false
    running = false
    cancelling = false
  }
  private func launch(_ mode: String) {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = Bundle.main.bundleURL.appendingPathComponent(
      "Contents/Helpers/EdgePairEngine")
    p.arguments =
      mode == "inspect"
      ? [mode] : [mode, mode == "start" ? "--confirm-native-recovery" : "--confirm-layout-change"]
    if mode == "after-display" {
      p.arguments = ["after-display", "--confirm-restore-link"]
    } else if mode == "start" && report.canEnable {
      p.arguments?.append("--enable-local-uc")
    } else if mode == "start" && report.stall {
      p.arguments?.append("--allow-idle-scanner-restart")
    }
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    process = p
    do { try p.run() } catch {
      finish(nil)
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      var data = Data()
      var last: Report?
      while true {
        let bytes = pipe.fileHandleForReading.availableData
        if bytes.isEmpty { break }
        data.append(bytes)
        while let i = data.firstIndex(of: 10) {
          if let next = try? JSONDecoder().decode(Report.self, from: data[..<i]) {
            last = next
            DispatchQueue.main.async { self.report = next }
          }
          data.removeSubrange(...i)
        }
      }
      p.waitUntilExit()
      let final = p.terminationStatus == 0 ? last : nil
      DispatchQueue.main.async { self.finish(final) }
    }
  }
}
