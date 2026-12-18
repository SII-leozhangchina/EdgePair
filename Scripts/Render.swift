import AppKit
import SwiftUI

/// Offline artwork and UI previews. Uses only constructed sample data.
@main struct Render {
  @MainActor static func png<V: View>(_ view: V, scale: CGFloat = 2, to path: String) throws {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    guard let cg = renderer.cgImage,
      let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    else { throw Failure("Render failed") }
    try data.write(to: URL(fileURLWithPath: path))
  }
  @MainActor static func main() throws {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    let folder = CommandLine.arguments[1]
    if CommandLine.arguments.contains("--icon") {
      for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
          let name =
            "icon_" + String(size) + "x" + String(size) + (scale == 2 ? "@2x" : "") + ".png"
          let m = Mark().frame(width: 824, height: 824).shadow(
            color: .black.opacity(0.24), radius: 24, y: 15
          ).frame(width: 1024, height: 1024)
          try png(m, scale: CGFloat(size * scale) / 1024, to: folder + "/" + name)
        }
      }
      return
    }
    for (name, zh, dark, page, state) in [
      ("light", false, false, Store.Page.home, Phase.inspected),
      ("dark", true, true, .home, .inspected),
      ("details", false, true, .details, .inspected),
      ("confirm", false, false, .confirm, .inspected),
      ("undo", true, false, .undo, .inspected),
      ("ready", true, false, .home, .inspected),
      ("waiting", false, false, .home, .waiting),
      ("unknown", false, true, .home, .inspected),
    ] {
      let store = Store()
      store.page = page
      let offline = ["ready", "confirm", "waiting"].contains(name)
      store.report = Report(
        phase: state, accounts: 2, front: true, eligible: true, supported: true, build: "26B131",
        status: offline ? .empty : .connected, lastChange: "2026-01-01 09:41:00.000", level: 1,
        links: offline ? 0 : 1, canRecover: offline)
      if name == "unknown" { store.report = Report(supported: false) }
      store.checked = Calendar.current.date(bySettingHour: 9, minute: 41, second: 0, of: Date())
      if state == .waiting {
        store.running = true
        store.began = Date()
      }
      let scheme: ColorScheme = dark ? .dark : .light
      let bg = Color(rgb: dark ? 0x23252B : 0xFCFCFE)
      let surface = Panel(store, chinese: zh).background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(
            Color.primary.opacity(0.12), lineWidth: 0.7)
        )
        .shadow(color: .black.opacity(0.13), radius: 14, y: 7)
        .padding(26).background(Color(rgb: dark ? 0x15161C : 0xE8EFF8))
        .environment(\.colorScheme, scheme)
      let view = NSHostingView(rootView: surface)
      view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      let size = NSSize(width: 418, height: 495)
      let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
        backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.contentView = view
      view.frame = NSRect(origin: .zero, size: size)
      view.layoutSubtreeIfNeeded()
      view.displayIfNeeded()
      guard
        let bitmap = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: 836, pixelsHigh: 990, bitsPerSample: 8,
          samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
          bytesPerRow: 0, bitsPerPixel: 0)
      else { throw Failure("No bitmap") }
      bitmap.size = size
      view.cacheDisplay(in: view.bounds, to: bitmap)
      let data = bitmap.representation(using: .png, properties: [:])!
      try data.write(to: URL(fileURLWithPath: folder + "/" + name + ".png"))
      window.close()
    }
  }
}
