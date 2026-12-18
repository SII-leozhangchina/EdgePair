import SwiftUI

struct Press: ButtonStyle {
  var primary = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 13, weight: .semibold))
      .foregroundStyle(primary ? Color.white : .primary)
      .frame(maxWidth: .infinity, minHeight: 36)
      .background(
        primary ? Color(rgb: 0x1461D4) : Color.primary.opacity(0.08),
        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
      )
      .contentShape(Rectangle())
      .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.5)
      .scaleEffect(configuration.isPressed && !reduced ? 0.975 : 1)
      .animation(
        reduced || NSApp.currentEvent?.type == .keyDown ? nil : .easeOut(duration: 0.115),
        value: configuration.isPressed)
  }
}

struct Panel: View {
  @ObservedObject var store: Store
  @Environment(\.accessibilityReduceTransparency) var solid
  @Environment(\.colorSchemeContrast) var contrast
  let chinese: Bool
  init(_ model: Store, chinese: Bool = Locale.preferredLanguages.first?.hasPrefix("zh") == true) {
    store = model
    self.chinese = chinese
  }
  var r: Report { store.report }
  var home: Bool { store.page == .home }
  var preparing: Bool { store.running && r.phase == .inspected }
  var busy: Bool { store.scanning || store.running }
  var connected: Bool { r.status == .connected && (r.phase == .inspected || r.phase == .recovered) }
  func t(_ en: String, _ zh: String) -> String { chinese ? zh : en }
  func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .standard) }
  var title: String {
    if store.cancelling { return t("Stopping…", "正在停止…") }
    if preparing || (store.scanning && store.checked == nil) {
      return t("Checking this Mac…", "正在检查这台 Mac…")
    }
    switch r.phase {
    case .waiting: return t("Waiting for the other Mac", "正在等待另一台 Mac")
    case .writing: return t("Updating layout…", "正在更新布局…")
    case .observing: return t("Checking the connection", "正在核对连接")
    case .recovered: return t("Reconnected", "已重新连接")
    case .expired: return t("No shared group found", "未等到双方互认")
    case .rolledBack: return t("Previous layout restored", "已回退本机布局")
    case .restored: return t("Backup restored", "已恢复备份")
    case .uncertain: return t("Check both Macs", "请核对两台 Mac")
    case .stopped: return t("Check stopped", "检查已停止")
    case .inspected:
      if connected { return t("Connected", "已连接") }
      if r.canRecover { return t("Ready to try recovery", "可以尝试重连") }
      switch r.status {
      case .empty: return t("Disconnected", "已断开")
      case .changing: return t("Connection changing", "连接正在变化")
      default: return t("Status unknown", "状态未知")
      }
    }
  }
  var subtitle: String {
    if preparing || (store.scanning && store.checked == nil) {
      return t("Reading local Universal Control records.", "正在读取本机的通用控制记录。")
    }
    switch r.phase {
    case .waiting: return t("Keep both Macs awake and unlocked.", "请让两台 Mac 保持唤醒并解锁。")
    case .writing, .observing:
      return t("Allow about 25 seconds. Keep both Macs awake.", "请保持两台 Mac 唤醒，核对约需 25 秒。")
    case .recovered: return t("Try moving across, typing, and returning.", "请试着跨屏、键入文字，再移回指针。")
    case .expired: return t("Timed out after 30 minutes. No changes made.", "已等候 30 分钟。未更改布局。")
    case .rolledBack: return t("No new connection was confirmed.", "没有确认到新连接，请核对另一端的布局。")
    case .restored: return t("Check the layout on your other Mac too.", "请同时核对另一台 Mac 的屏幕排列。")
    case .uncertain:
      return t("The layout may have changed. Check before retrying.", "布局可能已变化，请先核对再操作。")
    case .stopped: return t("Check the session and try a fresh scan.", "请核对登录状态，再重新检查。")
    case .inspected:
      if connected { return t("Last reported by Universal Control.", "来自通用控制最近一次连接记录。") }
      if !r.supported { return t("Read-only on this Mac or macOS build.", "当前机型或系统构建仅支持只读检查。") }
      if !r.eligible {
        return t("Requires two logins and an unlocked desktop.", "需要两个账户同时登录并解锁当前桌面。")
      }
      if r.canRecover {
        return r.ready
          ? t("Both Macs are in the same sync group.", "两台 Mac 已经在同一同步组。")
          : t("Start a timed wait for both Macs to sync.", "可开始等待双方进入同一同步组。")
      }
      if r.status == .changing { return t("Let Universal Control finish first.", "请等待通用控制完成操作。") }
      if r.links ?? 0 > 0 { return t("A layout already exists. Leave it intact.", "已有屏幕布局，将保留原值。") }
      return t("No verified layout and disconnect pair.", "未找到可匹配的布局和断开记录。")
    }
  }
  var header: some View {
    HStack(spacing: 8) {
      if home {
        Mark().frame(width: 24, height: 24)
        Text("EdgePair").font(.system(size: 15, weight: .semibold, design: .rounded))
      } else {
        Button {
          store.page = .home
        } label: {
          Label(t("Back", "返回"), systemImage: "chevron.left").font(
            .system(size: 13, weight: .medium))
        }
        .buttonStyle(.plain).keyboardShortcut(.cancelAction)
      }
      Spacer()
      if home {
        Button {
          store.inspect()
        } label: {
          if store.scanning {
            ProgressView().controlSize(.small).frame(width: 26, height: 26)
          } else {
            Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .medium)).frame(
              width: 26, height: 26
            ).contentShape(Rectangle())
          }
        }.buttonStyle(.borderless).disabled(busy).help(t("Refresh", "重新检查")).accessibilityLabel(
          t("Refresh", "重新检查")
        ).keyboardShortcut("r")
      }
      Menu {
        Button(t("Connection details", "连接详情")) { store.page = .details }.disabled(busy)
        Button(t("Show backups in Finder", "在访达中显示备份")) { NSWorkspace.shared.open(archiveRoot) }
          .disabled(!FileManager.default.fileExists(atPath: archiveRoot.path))
        Divider()
        Button(t("Quit EdgePair", "退出 EdgePair")) { NSApp.terminate(nil) }.keyboardShortcut("q")
          .disabled(store.running)
      } label: {
        Image(systemName: "ellipsis.circle").font(.system(size: 16)).frame(width: 26, height: 26)
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(
        t("More options", "更多操作"))
    }.foregroundStyle(.primary).frame(height: 28)
  }

  func row(_ symbol: String, _ name: String, _ value: String) -> some View {
    HStack(spacing: 9) {
      Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
      Text(name)
      Spacer(minLength: 4)
      Text(value).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(
        0.85)
    }.frame(height: 35).font(.system(size: 13)).accessibilityElement(children: .combine)
  }
  func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0) { content() }.padding(.horizontal, 12).padding(.vertical, 3)
      .background(
        .primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(
          .primary.opacity(contrast == .increased ? 0.55 : 0.08), lineWidth: 1))
  }
  var sessions: String {
    r.accounts > 0 ? t(String(r.accounts) + " signed in", String(r.accounts) + " 个已登录") : "—"
  }
  var layout: String {
    guard let n = r.links else { return "—" }
    if n == 1 { return t("1 link", "1 条链接") }
    return t(String(n) + " links", String(n) + " 条链接")
  }
  var overview: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 3)
      PairArt(connected: connected, busy: busy)
      HStack(spacing: 7) {
        if connected {
          Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 18))
        }
        Text(title).font(.system(size: 22, weight: .semibold)).tracking(-0.4).lineLimit(1)
          .minimumScaleFactor(0.8)
      }.padding(.top, 5)
      Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary).lineSpacing(2)
        .multilineTextAlignment(.center).frame(minHeight: 34, alignment: .top).padding(.top, 5)
      Spacer(minLength: 4)
      group {
        row("person.2", t("User sessions", "图形会话"), sessions)
        Divider().padding(.leading, 27)
        row("rectangle.on.rectangle", t("Display layout", "屏幕布局"), layout)
      }
      Spacer(minLength: 12)
      if store.running {
        Button(t("Stop waiting", "停止等待")) { store.stop() }.buttonStyle(Press()).disabled(
          store.cancelling || r.phase != .waiting)
      } else if r.canRecover {
        Button(t("Review recovery…", "准备重连…")) { store.page = .confirm }.buttonStyle(
          Press(primary: true)
        ).disabled(busy)
      } else if r.phase != .inspected {
        Button(t("Check again", "重新检查")) { store.inspect() }.buttonStyle(Press(primary: true))
          .disabled(busy)
      } else {
        Button(t("Connection details", "连接详情")) { store.page = .details }.buttonStyle(Press())
          .disabled(busy)
      }
      Group {
        if store.running && r.phase == .waiting, let date = store.began {
          HStack(spacing: 3) {
            Text(t("Time left", "剩余时间"))
            Text(timerInterval: date...date.addingTimeInterval(1800), countsDown: true)
              .monospacedDigit().fixedSize()
          }
        } else if store.running || store.scanning {
          Text(t("Working locally…", "正在本机处理…"))
        } else if let date = store.checked {
          Text(t("Checked ", "检查于 ") + time(date))
        } else {
          Text(t("Local checks only", "仅在本机检查"))
        }
      }.font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 16).padding(.top, 9)
    }
  }
  var details: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(t("Connection details", "连接详情")).font(.title2.weight(.semibold))
      group {
        row("macwindow", t("System build", "系统构建"), r.build)
        Divider()
        row(
          "person.crop.circle", t("Active desktop", "当前桌面"),
          r.front ? t("Unlocked", "已解锁") : t("Unverified", "未核实"))
        Divider()
        row("wave.3.right", t("Activity notice", "活动通知值"), r.level.map(String.init) ?? "—")
        Divider()
        row(
          "clock", t("Last event", "连接记录"),
          r.lastChange.map { String($0.dropFirst(5).prefix(14)) } ?? "—")
      }
      Text(
        r.supported
          ? t(
            "The activity notice alone cannot tell you whether input works. Event history can lag behind the actual connection.",
            "活动通知值无法单独判定键鼠能否使用。系统事件可能滞后，请以实际输入为准。")
          : t(
            "Read-only here. Layout changes require Mac18,5 and build 26B131.",
            "当前仅支持只读检查。写入仅适用于 Mac18,5 和构建 26B131。")
      ).font(.callout).foregroundStyle(.secondary).lineSpacing(2)
      Spacer(minLength: 0)
      if r.canUndo {
        Button(t("Review restore…", "查看回退选项…")) { store.page = .undo }.buttonStyle(Press())
      } else {
        Text(
          t("Restore requires a matching backup and a confirmed disconnect.", "仅在确认断开且找到匹配备份时可回退。")
        ).font(.caption).foregroundStyle(.secondary)
      }
      Button(t("Done", "完成")) { store.page = .home }.buttonStyle(Press())
    }.padding(.top, 14)
  }
  func consent(_ undo: Bool) -> some View {
    VStack(alignment: .leading, spacing: 15) {
      Image(systemName: undo ? "clock.arrow.circlepath" : "rectangle.connected.to.line.below").font(
        .system(size: 31)
      ).foregroundStyle(.tint)
      Text(undo ? t("Restore the backup?", "恢复本机备份？") : t("Try to reconnect?", "尝试重新连接？")).font(
        .title2.weight(.semibold))
      Text(
        undo
          ? t(
            "Only continue if both Macs are disconnected. This restores the two saved layout values on this Mac. Changes already synced to another Mac may remain.",
            "请先确认两台 Mac 均已断开。这会将本机的两个布局值恢复到备份版本。已同步到另一台 Mac 的更改可能保留。")
          : t(
            "Keep both Macs awake and unlocked. EdgePair waits up to 30 minutes for both devices to list each other, then backs up and updates two layout values once.",
            "请让两台 Mac 保持唤醒并解锁。最多等待 30 分钟。双方互认后，应用会先备份，再更新一次本机的两个布局值。"))
      Text(
        undo
          ? t(
            "This can change the display arrangement or input focus on both Macs.",
            "回退可能改变两端的屏幕排列或输入焦点。")
          : t(
            "This may change the display arrangement or input focus on both Macs. If the new connection fails, automatic rollback requires an unchanged layout and a confirmed disconnect.",
            "两端的屏幕排列或输入焦点可能改变。若新连接失败，只有确认仍断开且布局未被改动时才能自动回退。")
      ).foregroundStyle(.secondary)
      Spacer(minLength: 0)
      HStack {
        Button(t("Cancel", "取消")) { store.page = .home }.buttonStyle(Press())
        Button(undo ? t("Restore", "恢复备份") : t("Start recovery", "开始重连")) {
          store.submit(undo: undo)
        }.buttonStyle(Press(primary: true))
      }
    }.font(.system(size: 13)).lineSpacing(3).padding(.top, 17)
  }
  var body: some View {
    VStack(spacing: 0) {
      header
      switch store.page {
      case .home: overview
      case .details: details
      case .confirm: consent(false)
      case .undo: consent(true)
      }
    }.padding(.horizontal, 20).padding(.top, 15).padding(.bottom, 14)
      .frame(width: 366, height: 443)
      .background(
        solid || contrast == .increased ? Color(nsColor: .windowBackgroundColor) : Color.clear)
  }
}
