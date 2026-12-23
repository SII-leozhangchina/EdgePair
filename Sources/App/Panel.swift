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
  var connected: Bool {
    r.localSwitch == .normal && r.status == .connected
      && (r.phase == .inspected || r.phase == .recovered)
  }
  func t(_ en: String, _ zh: String) -> String { chinese ? zh : en }
  func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .standard) }
  var title: String {
    if store.cancelling { return t("Stopping…", "正在停止…") }
    if preparing || (store.scanning && store.checked == nil) {
      return t("Checking this Mac…", "正在检查这台 Mac…")
    }
    if r.phase == .inspected && r.receiverBusy && !connected {
      return t("AirPlay session detected", "检测到隔空播放会话")
    }
    if r.phase == .inspected && r.canRepairDisplay {
      return t("Restore the display link", "扩展后布局已清空")
    }
    if r.phase == .expired && r.attempted { return t("Layout restored", "布局已恢复") }
    if r.localSwitch == .off && (r.phase == .inspected || r.phase == .stopped) {
      return t("Universal Control is off", "本机通用控制已关闭")
    }
    if r.localSwitch == .unknown && r.phase == .inspected { return t("Check Displays", "请核对显示器设置") }
    switch r.phase {
    case .waitingDisplay: return t("Waiting for AirPlay to end", "等待扩展屏断开")
    case .checkingDisplay: return t("Checking both Macs", "正在核对恢复条件")
    case .displaySaved: return t("Layout restored", "布局已恢复")
    case .enabling: return t("Turning on Universal Control", "正在开启通用控制")
    case .enableUnconfirmed: return t("Check Displays", "未确认开启")
    case .scannerRestart: return t("Restarting discovery", "正在重载附近发现")
    case .checkingPeer: return t("Checking both Macs", "正在核对两端状态")
    case .checkingGroup: return t("Both Macs visible", "两台 Mac 已互认")
    case .waitingForList:
      return r.lastReceipt == nil
        ? t("Waiting for the other Mac", "等待双方互认") : t("Peer replied", "已收到对端应答")
    case .waitingPeer: return t("Waiting for a reply", "等待新的同步记录")
    case .activeLink: return t("Checking native input", "正在核对原生连接")
    case .noGroup: return t("Still one-way", "仍为单向可见")
    case .waiting: return t("Waiting for the other Mac", "正在等待另一台 Mac")
    case .writing: return t("Updating layout…", "正在更新布局…")
    case .observing: return t("Checking the connection", "正在核对连接")
    case .recovered: return t("Reconnected", "已重新连接")
    case .expired: return t("No connection confirmed", "未确认新连接")
    case .rolledBack: return t("Previous layout restored", "已回退本机布局")
    case .restored: return t("Backup restored", "已恢复备份")
    case .uncertain: return t("Check both Macs", "请核对两台 Mac")
    case .stopped: return t("Check stopped", "检查已停止")
    case .inspected:
      if connected { return t("Connected", "已连接") }
      if r.accounts == 2 && !r.front { return t("Check the active desktop", "请解锁前台账户") }
      if r.canRecover { return t("Layout missing", "缺少屏幕布局") }
      if r.canStart {
        if r.stall { return t("Nearby scan stalled", "附近扫描已停滞") }
        switch r.direction {
        case .localLost: return t("Other Mac unavailable", "本机暂时找不到对端")
        case .oneWay: return t("One-way discovery", "单向可见")
        case .mutual: return t("Both Macs visible", "两台 Mac 已互认")
        default: return t("Check discovery", "需要重新发现设备")
        }
      }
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
    if r.phase == .inspected && r.canRepairDisplay {
      return r.receiverBusy
        ? t(
          "Stop AirPlay on the other Mac. After it ends, restore the saved link and wait for input.",
          "请在 MacBook 停止扩展。\n结束后将补回原布局，再等待键鼠连接。")
        : t(
          "Restore the last working link before both Macs reconnect. It can sync to the other Mac.",
          "将先补回上一次连接的屏幕布局，再等双方互认。\n改动可能同步到 MacBook。")
    }
    if r.phase == .inspected && r.receiverBusy && !connected {
      return t("Stop AirPlay on the sending Mac, then refresh.", "请先在发送端停止隔空播放，再刷新检查。")
    }
    if r.attempted && (r.phase == .expired || r.phase == .stopped) {
      return t("Link saved. Keyboard connection unconfirmed.", "已保存屏幕布局，尚未确认键鼠连接。")
    }
    if r.localSwitch == .off && (r.phase == .inspected || r.phase == .stopped) {
      if r.canEnable && r.phase == .inspected {
        return t(
          "Turn on sharing for this account and try to reconnect. Sharing stays on afterward.",
          "将开启当前账户的键鼠共享，再尝试重连。\n停止等待后开关仍会保持开启。")
      }
      return t("Check Displays → Advanced. No automatic retry.", "请核对「显示器 → 高级」里的键鼠共享。\n不会自动重新开启。")
    }
    if r.localSwitch == .unknown && r.phase == .inspected {
      return t("Check keyboard sharing in Displays → Advanced.", "暂时无法确认通用控制开关，请检查「显示器 → 高级」。")
    }
    switch r.phase {
    case .waitingDisplay:
      return t(
        "Stop extending the display on the sending Mac. No changes yet.",
        "请在 MacBook 停止扩展。\n会话结束前不会修改设置。")
    case .checkingDisplay:
      return t("Waiting for macOS and a fresh idle view.", "等待系统开启通用控制，并确认两端空闲。")
    case .displaySaved:
      return t("Waiting for native input. Stopping keeps the layout.", "等待系统接通键鼠。停止等待会保留布局。")
    case .enabling: return t("Waiting for confirmation from macOS.", "等待 macOS 确认键鼠共享已开启。")
    case .enableUnconfirmed:
      return t(
        "The switch may be on. Check Displays → Advanced.", "设置可能已经改变，请核对「显示器 → 高级」。\n未更改屏幕布局。")
    case .checkingPeer: return t("Checking the current user, link and peer.", "核对前台账户、原有布局与对端记录。")
    case .scannerRestart: return t("No layout changes. Waiting for macOS.", "等待系统拉起本账户的共享服务，未更改布局。")
    case .checkingGroup:
      return t("Checking for an idle layout before making any changes.", "正在复核连接和屏幕布局，优先让系统自行接通。")
    case .waitingForList:
      if let time = r.lastReceipt {
        let local = String(time.dropFirst(11).prefix(8))
        return t(
          "Reply at " + local + ". The other Mac hasn’t listed this one yet.",
          local + " 对端已通信。\n通用控制名单仍未包含本机。")
      }
      return t(
        "The last list from the other Mac did not include this Mac.",
        "对端最近的通用控制名单中只有它自己。\n双方互认前不会修改布局。")
    case .waitingPeer:
      return t("Waiting for fresh evidence before making changes.", "等候对端新消息，证据不足时不会写入。")
    case .activeLink:
      return t("A connection may be starting. Layout protected.", "系统可能正在建立连接，已暂停布局写入。")
    case .noGroup:
      return r.peerReplied
        ? t("Peer replied without linking. Local layout restored.", "对端已应答，未建立键鼠连接。已恢复本机布局。")
        : t("No new link confirmed. Local layout restored.", "未确认新连接，已恢复本机布局。")
    case .waiting: return t("Keep both Macs awake and unlocked.", "请让两台 Mac 保持唤醒并解锁。")
    case .observing where r.peerReplied:
      return t("Peer replied. Checking for a keyboard and pointer link.", "对端已应答，正在核对键鼠连接。")
    case .writing, .observing:
      return t("Allow about 25 seconds. Keep both Macs awake.", "请保持两台 Mac 唤醒，核对约需 25 秒。")
    case .recovered:
      return r.attempted
        ? t("Try moving across, typing, and returning.", "请试着跨屏、键入文字，再移回指针。")
        : t(
          "macOS reconnected before any layout write. Try the trackpad and keyboard.",
          "系统已自行接通，应用未写入布局。\n请试用触控板和键盘。")
    case .expired:
      if r.direction == .oneWay {
        return t(
          "The other Mac never listed this Mac during the run. No layout change.",
          "本轮未等到对端将本机加入名单。\n没有改动屏幕布局。")
      }
      return t("Timed out after 30 minutes. Layout unchanged.", "已等候 30 分钟。未更改布局。")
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
        return t(
          "Wait for both Macs to sync. Restoring the link may change both layouts.",
          "将等待两台 Mac 互相识别。\n互认后补回链接，可能改变两端排列。")
      }
      if r.canStart {
        if r.stall {
          return t(
            "Restart sharing once. AirDrop, Handoff and Universal Clipboard may pause.",
            "将重载一次本账户的共享服务。\n隔空投送、接力和通用剪贴板会短暂中断。")
        }
        switch r.direction {
        case .oneWay:
          return t(
            "The other Mac has not listed this Mac. Wait for both before syncing the layout.",
            "另一台 Mac 尚未把本机列入名单。\n双方互认后才会尝试同步布局。")
        case .localLost:
          return t(
            "Wait for macOS to rediscover the other Mac before syncing the layout.",
            "等待系统重新发现另一台 Mac。\n双方互认后才会尝试同步布局。")
        case .mutual:
          return t(
            "Try syncing the saved layout once to request a native link.", "将重新同步一次现有布局，尝试建立原生键鼠连接。"
          )
        default:
          return t(
            "Wait for a new list from the other Mac. No change until both are visible.",
            "将等待通用控制更新设备名单。\n确认双方互认前不会更改布局。")
        }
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
        Text("1.4.1").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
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
    }.frame(height: home ? 35 : 31).font(.system(size: 13)).accessibilityElement(children: .combine)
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
        row("person.2", t("User sessions", "登录账户"), sessions)
        Divider().padding(.leading, 27)
        row("rectangle.on.rectangle", t("Display layout", "屏幕布局"), layout)
      }
      Spacer(minLength: 12)
      if store.running {
        Button(t("Stop waiting", "停止等待")) { store.stop() }.buttonStyle(Press()).disabled(
          store.cancelling || !r.phase.cancellable)
      } else if (r.canStart || r.canRecover || r.canEnable || r.canRepairDisplay)
        && r.phase == .inspected
      {
        Button(
          r.canRepairDisplay
            ? (r.receiverBusy
              ? t("Restore when AirPlay ends", "扩展结束后恢复") : t("Restore and wait", "恢复布局并等待"))
            : r.canEnable ? t("Turn on and start", "开启并运行") : t("Start", "开始运行")
        ) { store.start() }
        .buttonStyle(Press(primary: true)).disabled(
          busy
        )
        .help(
          t(
            "Only if disconnected. Changes may sync to the other Mac.", "仅在已断开时使用，改动可能同步到另一台 Mac。"
          ))
      } else if r.phase != .inspected {
        Button(t("Check again", "重新检查")) { store.inspect() }.buttonStyle(Press(primary: true))
          .disabled(busy)
      } else {
        Button(t("Connection details", "连接详情")) { store.page = .details }.buttonStyle(Press())
          .disabled(busy)
      }
      Group {
        if store.running && r.phase.cancellable, let date = store.began {
          HStack(spacing: 3) {
            Text(t("Time left", "剩余时间"))
            Text(timerInterval: date...date.addingTimeInterval(1800), countsDown: true)
              .monospacedDigit().fixedSize()
          }
        } else if store.running || store.scanning {
          Text(t("Working locally…", "正在本机处理…"))
        } else if r.phase == .inspected && r.canRepairDisplay {
          Text(t("Backup first · Layout may sync", "先备份 · 布局可能同步到另一台 Mac"))
        } else if r.phase == .inspected
          && (r.canStart || r.canRecover || r.canEnable)
        {
          Text(
            r.canEnable
              ? t("This account only · Back up before layout changes", "仅当前账户 · 修改布局前自动备份")
              : r.stall
                ? t("Only when idle · No AirDrop transfers", "仅限跨屏已断开且没有传输任务时使用")
                : t("Disconnected only · Backs up before syncing", "仅在已断开时使用 · 同步前自动备份"))
        } else if let date = store.checked {
          Text(t("Checked ", "检查于 ") + time(date))
        } else {
          Text(t("Local checks only", "仅在本机检查"))
        }
      }.font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 16).padding(.top, 9)
    }
  }
  func sample(_ value: Int?, _ stamp: String?) -> String {
    guard let value, let stamp else { return "—" }
    return "\(value)  ·  " + String(stamp.dropFirst(11).prefix(8))
  }
  var activityNote: String {
    if !r.supported {
      return t(
        "Read-only here. Active mode requires Mac18,5 and build 26B131.",
        "当前仅支持只读检查。主动模式限 Mac18,5 和构建 26B131。")
    }
    if r.activity?.coincidentLogin == true {
      return t(
        "Level 1 coincided with a second login. These are local records only.",
        "本机降至 1 时也记录了多用户登录。无法确认对端实际收到的值。")
    }
    return t(
      "Local records from the past 3 hours. A 1 alone cannot explain the cause or confirm what the other Mac received.",
      "近 3 小时的本机记录。单凭等级 1 无法推断原因，也无法确认对端收到的值。")
  }
  var details: some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(t("Connection details", "连接详情")).font(.title2.weight(.semibold))
      group {
        row("macwindow", t("System build", "系统构建"), r.build)
        Divider()
        row(
          "person.crop.circle", t("Active desktop", "当前桌面"),
          r.front ? t("Unlocked", "已解锁") : t("Unverified", "未核实"))
        Divider()
        row(
          "cpu", t("Last calculation", "最近计算等级"),
          sample(r.activity?.computed, r.activity?.computedAt))
        Divider()
        row(
          "dot.radiowaves.left.and.right", t("Before broadcast", "发送前等级"),
          sample(r.activity?.prepared, r.activity?.preparedAt))
        Divider()
        row("wave.3.right", t("Activity notice", "活动通知值"), r.level.map(String.init) ?? "—")
        Divider()
        row(
          "clock", r.lastView == nil ? t("Last event", "连接记录") : t("Last sync view", "最近设备视图"),
          (r.lastView ?? r.lastChange).map { String($0.dropFirst(5).prefix(14)) } ?? "—")
      }
      Text(activityNote).font(.system(size: 12)).foregroundStyle(.secondary).lineSpacing(1)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      if r.canUndo {
        Button(t("Review restore…", "查看回退选项…")) { store.page = .undo }.buttonStyle(Press())
      } else {
        Text(
          t("Restore requires a matching backup and a confirmed disconnect.", "仅在确认断开且找到匹配备份时可回退。")
        ).font(.caption).foregroundStyle(.secondary)
      }
      Button(t("Done", "完成")) { store.page = .home }.buttonStyle(Press())
    }.padding(.top, 8)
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
