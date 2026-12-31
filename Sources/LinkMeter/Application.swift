import Combine
import Network
import SwiftUI

#if !MENU_CHECKS
  @main struct LinkMeterApp: App {
    @NSApplicationDelegateAdaptor(StatusController.self) private var status

    var body: some Scene {
      Settings { EmptyView() }
        .commands { LinkCommands(status: status, model: status.model) }
    }
  }

#endif

private struct LinkCommands: Commands {
  let status: StatusController
  @ObservedObject var model: Model
  var body: some Commands {
    CommandGroup(replacing: .appInfo) {
      Button(model.t("About LinkMeter", "حول LinkMeter")) {
        status.show(.about)
      }
    }
    CommandGroup(replacing: .appSettings) {
      Button(model.pageName(.settings)) { status.show(.settings) }.keyboardShortcut(",")
    }
    CommandMenu("LinkMeter") {
      Button(model.t("Close window or panel", "إغلاق النافذة أو اللوحة")) {
        status.closeDashboard()
      }.keyboardShortcut("w")

      Button(model.t("Quick test", "قياس سريع")) { status.toggle() }
        .keyboardShortcut("m", modifiers: [.command, .shift]).disabled(model.launch == .window)
      ForEach(Array(Page.allCases.enumerated()), id: \.offset) { i, p in
        Button(model.pageName(p)) { status.show(p) }.keyboardShortcut(
          KeyEquivalent(Character(String(i + 1))))
      }
      Button(model.t("Stop", "إيقاف")) { model.stop() }.keyboardShortcut(".").disabled(
        !model.busy)
      Button(model.t("Clear current test", "مسح القياس الحالي")) { model.clearSession() }
        .keyboardShortcut("k").disabled(model.busy)
    }
  }
}

@MainActor
final class StatusController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
  private(set) var item: NSStatusItem?
  private(set) var popover: NSPopover?
  private var releasePanel: Task<Void, Never>?
  private var dismissalTime: TimeInterval?
  let model = Model()
  private var dashboard: NSWindow?
  private var preference: AnyCancellable?
  private let monitor = NWPathMonitor()
  private var initialPathSeen = false

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    monitor.pathUpdateHandler = { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        if self.initialPathSeen { self.model.invalidateNetwork() }
        self.initialPathSeen = true
      }
    }
    monitor.start(queue: .main)
    preference = model.$launch.sink { [weak self] mode in
      self?.setIcon(visible: mode != .window)
    }
    let defaults = UserDefaults.standard
    if !defaults.bool(forKey: "introducedMenu") || model.launch != .menu {
      show(.meter)
      defaults.set(true, forKey: "introducedMenu")
    }
  }

  // A monochrome, optically simplified version for the 18-point menu bar.
  private func menuIcon() -> NSImage {
    let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      context.saveGState()
      defer { context.restoreGState() }
      context.translateBy(x: 9, y: 9)
      context.rotate(by: .pi / 4)
      context.setStrokeColor(NSColor.black.cgColor)
      context.setLineWidth(2)
      context.setLineCap(.round)
      for _ in 0..<2 {
        context.move(to: CGPoint(x: -1.6, y: 3.6))
        context.addArc(
          center: CGPoint(x: -3.9, y: 0), radius: 3.6, startAngle: .pi / 2,
          endAngle: .pi * 1.5, clockwise: false)
        context.addLine(to: CGPoint(x: -1.6, y: -3.6))
        context.strokePath()
        context.rotate(by: .pi)
      }
      context.setFillColor(NSColor.black.cgColor)
      context.move(to: CGPoint(x: 5, y: 0))
      context.addLine(to: CGPoint(x: -2.4, y: 1.5))
      context.addArc(
        center: CGPoint(x: -2.4, y: 0), radius: 1.5, startAngle: .pi / 2,
        endAngle: .pi * 1.5, clockwise: false)
      context.fillPath()
      return true
    }
    icon.isTemplate = true
    icon.accessibilityDescription = "LinkMeter"
    return icon
  }

  private func setIcon(visible: Bool) {
    if !visible {
      popover?.close()
      releasePanel?.cancel()
      releasePanel = nil
      if let item { NSStatusBar.system.removeStatusItem(item) }
      item = nil
      popover = nil
      return
    }
    guard item == nil else { return }
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item = status
    status.button?.image = menuIcon()
    status.button?.toolTip = "LinkMeter"
    status.button?.target = self
    // A transient popover may dismiss on mouse-down, before a normal mouse-up action.
    status.button?.sendAction(on: .leftMouseDown)
    status.button?.action = #selector(menuPressed)
  }

  // Menu-only launch needs the status item, not a hidden SwiftUI hierarchy.
  private func makePanel() -> NSPopover {
    let popover = NSPopover()
    popover.delegate = self
    popover.behavior = .transient
    popover.animates = false
    popover.appearance = NSAppearance(named: .darkAqua)
    let controller = NSHostingController(
      rootView: QuickMenu(m: model) { [weak self] in
        self?.show(.meter)
      })
    controller.sizingOptions = [.preferredContentSize]
    popover.contentViewController = controller
    return popover
  }

  func popoverDidClose(_ notification: Notification) {
    guard let closed = notification.object as? NSPopover, closed === popover else { return }
    if let event = NSApp.currentEvent, event.type == .leftMouseDown {
      dismissalTime = event.timestamp
    }
    // Keep short reopen cycles cheap, then drop the editor and its observers.
    releasePanel?.cancel()
    releasePanel = Task { @MainActor [weak self, weak closed] in
      do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
      guard let self, let closed, self.popover === closed, !closed.isShown else { return }
      self.popover = nil
      self.releasePanel = nil
    }
  }

  @objc private func menuPressed() {
    // Consume only the click that already closed the panel. Never debounce a second click.
    defer { dismissalTime = nil }
    if let event = NSApp.currentEvent, event.type == .leftMouseDown,
      event.timestamp == dismissalTime
    {
      return
    }
    toggle()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if dashboard == nil && model.launch == .menu {
      if popover?.isShown != true { toggle() }
    } else {
      show(model.page)
    }
    return false
  }

  func windowWillClose(_ notification: Notification) {
    guard let closing = notification.object as? NSWindow, closing === dashboard else { return }
    dashboard = nil
    if model.launch == .menu { NSApp.setActivationPolicy(.accessory) }
  }

  func closeDashboard() {
    if let popover, popover.isShown { popover.close() } else { dashboard?.close() }
  }

  @objc func toggle() {
    guard let button = item?.button else { return }
    if let popover, popover.isShown {
      popover.close()
      return
    }
    releasePanel?.cancel()
    releasePanel = nil
    let panel = popover ?? makePanel()
    popover = panel
    panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
    panel.contentViewController?.view.window?.makeKey()
  }
  func show(_ page: Page) {
    popover?.close()
    model.page = page
    NSApp.setActivationPolicy(.regular)
    if dashboard == nil {
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 900, height: 660),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered, defer: false)
      window.backgroundColor = .black
      window.title = "LinkMeter"
      window.titlebarAppearsTransparent = true
      window.titleVisibility = .hidden
      window.isReleasedWhenClosed = false
      window.isRestorable = false
      window.contentView = NSHostingView(rootView: DashboardRoot(m: model))
      window.contentMinSize = NSSize(width: 800, height: 520)
      window.center()
      window.setFrameAutosaveName("LinkMeterCompactDashboard")
      window.delegate = self
      dashboard = window
    }
    dashboard?.deminiaturize(nil)
    dashboard?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
}

struct QuickMenu: View {
  @ObservedObject var m: Model
  let openMain: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 23, height: 23)
        Text("LinkMeter").font(.headline)
        Spacer()
        if m.privacy { Image(systemName: "lock.fill") }
        Button(m.t("Open app", "فتح التطبيق")) {
          openMain()
        }
      }
      HStack {
        Text(
          m.referenceLabel)
        Spacer()
        Text(m.t("Trials", "المحاولات") + " · \(m.repeats)×")
      }.font(.caption).foregroundStyle(.secondary)
      InputBox(m: m, compact: true)
      Divider()
      let speed = m.busy ? m.live?.average : m.winner?.mbps
      HStack {
        Text(rate(speed ?? 0)).font(.system(size: 24, weight: .bold, design: .rounded))
        Spacer()
        Text(mb(m.busy ? m.live?.bytes ?? 0 : m.winner?.bytes ?? 0)).font(.callout)
      }
      if !m.busy, let row = m.winner {
        if let label = m.matchLabel { Text(label).font(.caption) }
        if !m.fileConflict { Button(m.t("Copy link", "نسخ الرابط")) { m.copyWinner() } }
        if let value = row.trialStability {
          Text(m.t("Across trials", "بين المحاولات") + " · " + decimal(value, 0) + "%").font(
            .caption)
        }
        Text(decimal(row.percent) + "% · " + m.gradeName(row.grade ?? .verySlow)).foregroundStyle(
          m.accent.color)
      }
      if m.busy {
        Text(m.live?.host ?? "").lineLimit(1)
      } else {
        ForEach(m.ranked.prefix(4)) { row in
          HStack {
            Text("#\(row.ordinal) " + row.host).lineLimit(1)
            Spacer()
            Text(row.problem.map(m.problemLabel) ?? rate(row.mbps)).foregroundStyle(
              row.problem == nil ? m.accent.color : .red)
          }
        }
      }
      HStack {
        Text(m.t("Session", "الجلسة") + " · " + mb(m.consumed)).foregroundStyle(.secondary)
        Spacer()
        Button(m.t("Quit", "إنهاء")) { NSApp.terminate(nil) }.buttonStyle(.plain)
      }
    }.frame(width: 338).padding(14).background(Color.black).tint(m.accent.color)
      .environment(\.layoutDirection, m.arabic ? .rightToLeft : .leftToRight)
      .fixedSize()
  }
}

private struct DashboardRoot: View {
  @ObservedObject var m: Model
  var body: some View {
    MainWindow(m: m)
      .environment(\.layoutDirection, m.arabic ? .rightToLeft : .leftToRight)
      .environment(\.locale, Locale(identifier: m.arabic ? "ar" : "en"))
  }
}

struct MainWindow: View {
  @ObservedObject var m: Model
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 7) {
          Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 29, height: 29)
          Text("LinkMeter").font(.system(size: 17, weight: .bold, design: .rounded))
        }.padding(.bottom, 15)
        ForEach(Page.allCases, id: \.self) { p in
          if p == .settings {
            Spacer()
            Divider().padding(.vertical, 6)
          }
          Button {
            withAnimation(reduced ? nil : .easeInOut(duration: 0.15)) { m.page = p }
          } label: {
            HStack(spacing: 10) {
              Image(systemName: p.symbol).frame(width: 19)
              Text(m.pageName(p)).lineLimit(1).minimumScaleFactor(0.85).fontWeight(
                m.page == p ? .semibold : .regular)
              Spacer()
            }.frame(height: 33).padding(.horizontal, 11).contentShape(Rectangle())
              .background(
                m.page == p ? m.accent.color.opacity(0.12) : Color.clear,
                in: RoundedRectangle(cornerRadius: 9)
              )
              .foregroundStyle(m.page == p ? m.accent.color : Color.primary)
          }.buttonStyle(.plain)
        }
        Divider().padding(.vertical, 8)
        Label(m.t("Session data", "بيانات الجلسة"), systemImage: "arrow.down.circle").eyebrow()
        Text(mb(m.consumed)).font(.system(size: 18, weight: .semibold, design: .rounded))
          .monospacedDigit()
      }.padding(.horizontal, 11).padding(.top, 27).padding(.bottom, 22).frame(width: 158)
        .frame(maxHeight: .infinity).background(Color.black)
      Divider()
      VStack(spacing: 0) {
        HStack(spacing: 12) {
          Text(m.pageName(m.page)).font(.system(size: 22, weight: .bold, design: .rounded))
          Spacer()
          Button {
            m.page = .settings
          } label: {
            Label(
              m.referenceLabel, systemImage: "speedometer")
          }.buttonStyle(.plain).font(.callout).foregroundStyle(.secondary)
          Divider().frame(height: 18)
          Toggle(isOn: $m.privacy) {
            Label(m.t("Private", "خاص"), systemImage: m.privacy ? "lock.fill" : "lock.open")
          }.toggleStyle(.switch).controlSize(.small)
        }.padding(.horizontal, 17).padding(.vertical, 12)
        ScrollView {
          Group {
            switch m.page {
            case .meter: Dashboard(m: m)
            case .compare: HistoryView(m: m, compare: true)
            case .history: HistoryView(m: m, compare: false)
            case .settings: Preferences(m: m)
            case .about: About(m: m)
            }
          }.padding(.horizontal, 17).padding(.bottom, 24)
        }.id(m.page)
      }.background(Color.black)
    }.frame(minWidth: 800, minHeight: 520).tint(m.accent.color)
  }
}
