import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  let model = Store()
  private var item: NSStatusItem!
  private let popover = NSPopover()
  func applicationDidFinishLaunching(_ note: Notification) {
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let button = item.button
    button?.image = NSImage(
      systemSymbolName: "rectangle.on.rectangle", accessibilityDescription: "EdgePair")
    button?.toolTip = "EdgePair 1.4.1"
    button?.target = self
    button?.action = #selector(toggle)
    popover.contentViewController = NSHostingController(rootView: Panel(model))
    popover.behavior = .transient
    popover.contentSize = NSSize(width: 366, height: 443)
    show()
  }
  @objc func toggle() {
    if popover.isShown { popover.performClose(nil) } else { show() }
  }
  func show() {
    guard let button = item.button else { return }
    if !model.running {
      model.page = .home
      if model.checked == nil || model.report.phase == .inspected { model.inspect() }
    }
    popover.animates =
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      && NSApp.currentEvent?.type != .keyDown
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeKey()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !popover.isShown { show() }
    return true
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard model.running else { return .terminateNow }
    show()
    model.stop()
    return .terminateCancel
  }
}

@main
struct EdgePair {
  @MainActor static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
}
