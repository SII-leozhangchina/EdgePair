import SwiftUI

extension Color {
  init(rgb: Int) {
    self.init(
      .sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }
}

struct Arrowhead: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    for (idx, pt) in [(0.04, 0.02), (0.94, 0.52), (0.54, 0.61), (0.36, 0.98)].enumerated() {
      let v = CGPoint(x: r.width * pt.0, y: r.height * pt.1)
      if idx == 0 { p.move(to: v) } else { p.addLine(to: v) }
    }
    p.closeSubpath()
    return p
  }
}

struct Mark: View {
  var body: some View {
    GeometryReader { g in
      let s = g.size.width / 100
      let shell = RoundedRectangle(cornerRadius: s * 23, style: .continuous)
      ZStack {
        shell.fill(
          LinearGradient(
            colors: [Color(rgb: 0x58CDFA), Color(rgb: 0x2565EF), Color(rgb: 0x153196)],
            startPoint: .topLeading, endPoint: .bottomTrailing))
        shell.strokeBorder(.white.opacity(0.34), lineWidth: 1.2 * s)
        ForEach(0..<2) { i in
          let shape = RoundedRectangle(cornerRadius: s * 8, style: .continuous)
          shape.fill(
            LinearGradient(
              colors: [Color.white.opacity(0.93), Color.white.opacity(0.33)],
              startPoint: .topLeading, endPoint: .bottomTrailing)
          )
          .overlay(shape.strokeBorder(.white.opacity(0.75), lineWidth: s * 1.4))
          .frame(width: s * 45, height: s * 36)
          .shadow(color: Color(rgb: 0x042476).opacity(0.2), radius: 4 * s, y: 3 * s)
          .offset(x: s * (i == 0 ? -13 : 13), y: s * (i == 0 ? -10 : 10))
        }
        Arrowhead().fill(Color(rgb: 0x163681))
          .overlay(
            Arrowhead().stroke(.white, style: StrokeStyle(lineWidth: 3 * s, lineJoin: .round))
          )
          .frame(width: s * 32, height: s * 36)
          .shadow(color: .black.opacity(0.24), radius: s * 2, y: 2 * s)
          .offset(x: 5 * s, y: 8 * s)
      }.frame(width: g.size.width, height: g.size.height)
    }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
  }
}

private struct Wallpaper: View {
  let mirror: Bool
  var body: some View {
    Canvas { ctx, size in
      let w = size.width
      let h = size.height
      let colors =
        mirror
        ? [0x183470, 0x356CCF, 0x8EEAE6, 0x42BECE, 0x1E7BAC, 0x11407C]
        : [0x232983, 0x4764E7, 0xC2C4FF, 0x8B8FF3, 0x5760D4, 0x30359B]
      ctx.fill(
        Path(CGRect(origin: .zero, size: size)),
        with: .linearGradient(
          Gradient(colors: colors[0...2].map { Color(rgb: $0) }), startPoint: .zero,
          endPoint: CGPoint(x: w * 0.82, y: h * 0.68)))
      for i in 0...2 {
        let d = Double(i) * 0.19
        var p = Path()
        p.move(to: CGPoint(x: 0, y: h * (0.63 + d)))
        p.addCurve(
          to: CGPoint(x: w, y: h * (d * 1.55 - 0.17)),
          control1: CGPoint(x: 0.46 * w, y: h * (0.77 + d)),
          control2: CGPoint(x: 0.56 * w, y: h * (0.07 + d * 1.5)))
        p.addLine(to: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: 0, y: h))
        p.closeSubpath()
        let tint = Color(rgb: colors[i + 3])
        ctx.fill(
          p,
          with: .linearGradient(
            Gradient(colors: [Color(rgb: colors[i + 2]), tint, Color(rgb: colors[0])]),
            startPoint: CGPoint(x: w * 0.92, y: h * d), endPoint: CGPoint(x: w * 0.24, y: h * 1.14))
        )
        ctx.stroke(p, with: .color(.white.opacity(0.26)), lineWidth: 0.5)
      }
    }.scaleEffect(x: mirror ? -1 : 1)
  }
}

/// An illustration of the connection, independent of the user's actual layout.
struct PairArt: View {
  let connected: Bool
  let busy: Bool
  @Environment(\.colorScheme) var scheme
  @Environment(\.accessibilityReduceMotion) var reduced
  @Environment(\.accessibilityReduceTransparency) var solid
  var dark: Bool { scheme == .dark }
  let steel = LinearGradient(
    colors: [Color(rgb: 0x939AA3), Color(rgb: 0xDEE1E4), Color(rgb: 0xA6ABB5)], startPoint: .top,
    endPoint: .bottom)
  func panel(_ monitor: Bool) -> some View {
    let mask = RoundedRectangle(cornerRadius: monitor ? 5 : 6, style: .continuous)
    return ZStack(alignment: .top) {
      mask.fill(Color(rgb: 0x191A21))
      Wallpaper(mirror: monitor)
        .saturation(connected || busy ? 1 : 0.42)
        .clipShape(RoundedRectangle(cornerRadius: monitor ? 1.4 : 3, style: .continuous))
        .padding(monitor ? 4 : 3)
      if !monitor {
        UnevenRoundedRectangle(bottomLeadingRadius: 1.5, bottomTrailingRadius: 1.5)
          .fill(Color(rgb: 0x191A21)).frame(width: 15, height: 5)
      }
      mask.strokeBorder(.white.opacity(dark ? 0.6 : 0.24), lineWidth: 0.65)
    }
    .shadow(color: .black.opacity(0.17), radius: 5, y: 3)
  }
  var body: some View {
    ZStack {
      if !solid {
        Ellipse().fill(
          RadialGradient(
            colors: [Color(rgb: 0x448AEE).opacity(dark ? 0.27 : 0.15), .clear], center: .center,
            startRadius: 1, endRadius: 104)
        )
        .frame(width: 310, height: 120).blur(radius: 13)
      }
      Path { p in
        p.move(to: CGPoint(x: 111, y: 53))
        p.addLine(to: CGPoint(x: 177, y: 53))
      }
      .stroke(
        connected ? Color.teal : Color.secondary.opacity(0.7),
        style: StrokeStyle(lineWidth: 1.5, dash: connected ? [] : [3, 4]))
      Group {
        Ellipse().fill(.black.opacity(0.18)).frame(width: 124, height: 4).blur(radius: 3).position(
          x: 67, y: 102)
        panel(false).frame(width: 107, height: 70).position(x: 66, y: 62)
        UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5).fill(steel).frame(
          width: 126, height: 5
        ).position(x: 66, y: 99.5)
        Capsule().fill(Color(rgb: 0x81888F)).frame(width: 19, height: 1.8).position(x: 66, y: 98)
      }
      Group {
        Ellipse().fill(.black.opacity(0.18)).frame(width: 60, height: 4).blur(radius: 3).position(
          x: 224, y: 102)
        RoundedRectangle(cornerRadius: 1).fill(steel).frame(width: 20, height: 21).position(
          x: 224, y: 90)
        Capsule().fill(steel).frame(width: 37, height: 3).position(x: 224, y: 100)
        panel(true).frame(width: 122, height: 78).position(x: 224, y: 47)
        if connected {
          Image(systemName: "cursorarrow").font(.system(size: 16, weight: .medium)).foregroundStyle(
            .white
          )
          .shadow(color: .black.opacity(0.4), radius: 1, y: 1).position(x: 222, y: 49)
        }
      }
      ZStack {
        Circle().fill(Color(nsColor: .windowBackgroundColor))
        Circle().strokeBorder(.primary.opacity(0.08), lineWidth: 0.7)
        if busy {
          ProgressView().controlSize(.small)
        } else {
          Image(systemName: connected ? "link" : "ellipsis")
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(
              connected ? Color.accentColor : Color.secondary)
        }
      }.frame(width: 30, height: 30).shadow(color: .black.opacity(0.1), radius: 4, y: 2).position(
        x: 141, y: 53)
    }
    .frame(width: 288, height: 112)
    .animation(reduced ? nil : .spring(response: 0.28, dampingFraction: 1), value: connected)
    .accessibilityHidden(true)
  }
}
