import SwiftUI

@main struct LinkMeterApp: App {
  @StateObject private var model = Model()
  var body: some Scene {
    Window("LinkMeter", id: "main") {
      MainWindow(m: model)
        .environment(\.layoutDirection, model.arabic ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: model.arabic ? "ar" : "en"))
    }
    .defaultSize(width: 1130, height: 850)
    .windowStyle(.hiddenTitleBar)
    .commands {
      CommandGroup(replacing: .appInfo) {
        Button(model.t("About LinkMeter", "حول LinkMeter")) {
          model.page = .about
          NSApp.activate(ignoringOtherApps: true)
        }
      }
      CommandGroup(replacing: .appSettings) {
        Button(model.pageName(.settings)) { model.page = .settings }.keyboardShortcut(",")
      }
      CommandMenu("LinkMeter") {
        ForEach(Array(Page.allCases.enumerated()), id: \.offset) { i, p in
          Button(model.pageName(p)) { model.page = p }.keyboardShortcut(
            KeyEquivalent(Character(String(i + 1))))
        }
        Button(model.t("Stop", "إيقاف")) { model.stop() }.keyboardShortcut(".").disabled(
          !model.busy)
        Button(model.t("Clear current test", "مسح القياس الحالي")) { model.clearSession() }
          .keyboardShortcut("k").disabled(model.busy)
      }
    }
    MenuBarExtra {
      QuickMenu(m: model).environment(\.layoutDirection, model.arabic ? .rightToLeft : .leftToRight)
    } label: {
      Label("LinkMeter", systemImage: "speedometer")
    }.menuBarExtraStyle(.window)
  }
}

struct QuickMenu: View {
  @ObservedObject var m: Model
  @Environment(\.openWindow) var openWindow
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Image(systemName: "speedometer").foregroundStyle(ocean)
        Text("LinkMeter").font(.headline)
        Spacer()
        if m.privacy { Image(systemName: "lock.fill") }
        Button(m.t("Open app", "فتح التطبيق")) {
          m.page = .meter
          openWindow(id: "main")
          NSApp.activate(ignoringOtherApps: true)
        }
      }
      InputBox(m: m, compact: true)
      Divider()
      let speed = m.busy ? m.live?.average : m.winner?.mbps
      HStack {
        Text(rate(speed ?? 0)).font(.system(size: 24, weight: .bold, design: .rounded))
        Spacer()
        Text(mb(m.busy ? m.live?.bytes ?? 0 : m.winner?.bytes ?? 0)).font(.callout)
      }
      if m.busy {
        Text(m.live?.host ?? "").lineLimit(1)
      } else {
        ForEach(m.ranked.prefix(4)) { row in
          HStack {
            Text("#\(row.ordinal) " + row.host).lineLimit(1)
            Spacer()
            Text(row.problem.map(m.problemLabel) ?? rate(row.mbps)).foregroundStyle(
              row.problem == nil ? ocean : .red)
          }
        }
      }
      HStack {
        Text(m.t("Session", "الجلسة") + " · " + mb(m.consumed)).foregroundStyle(.secondary)
        Spacer()
        Button(m.t("Quit", "إنهاء")) { NSApp.terminate(nil) }.buttonStyle(.plain)
      }
    }.frame(width: 340).padding(18)
  }
}

struct MainWindow: View {
  @ObservedObject var m: Model
  @Environment(\.accessibilityReduceMotion) var reduced
  @Environment(\.colorScheme) var scheme
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 7) {
          Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 37, height: 37)
          Text("LinkMeter").font(.system(size: 19, weight: .bold, design: .rounded))
        }.padding(.bottom, 26)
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
              Text(m.pageName(p)).fontWeight(m.page == p ? .semibold : .regular)
              Spacer()
            }.frame(height: 37).padding(.horizontal, 11).contentShape(Rectangle())
              .background(
                m.page == p ? ocean.opacity(0.17) : Color.clear,
                in: RoundedRectangle(cornerRadius: 9)
              )
              .foregroundStyle(m.page == p ? (scheme == .dark ? aqua : ocean) : Color.primary)
          }.buttonStyle(.plain)
        }
        Divider().padding(.vertical, 8)
        Label(m.t("Session data", "بيانات الجلسة"), systemImage: "arrow.down.circle").eyebrow()
        Text(mb(m.consumed)).font(.system(size: 18, weight: .semibold, design: .rounded))
          .monospacedDigit()
      }.padding(.horizontal, 15).padding(.top, 27).padding(.bottom, 22).frame(width: 190)
        .frame(maxHeight: .infinity).background(.ultraThinMaterial)
      Divider()
      VStack(spacing: 0) {
        HStack(spacing: 12) {
          Text(m.pageName(m.page)).font(.system(size: 25, weight: .bold, design: .rounded))
          Spacer()
          Button {
            m.page = .settings
          } label: {
            Label(
              (m.measured == nil ? m.t("Manual", "يدوي") : m.t("Measured", "مقاس")) + " · "
                + (m.reference.map(rate) ?? "—"), systemImage: "speedometer")
          }.buttonStyle(.plain).font(.callout).foregroundStyle(.secondary)
          Divider().frame(height: 18)
          Toggle(isOn: $m.privacy) {
            Label(m.t("Private", "خاص"), systemImage: m.privacy ? "lock.fill" : "lock.open")
          }.toggleStyle(.switch).controlSize(.small)
        }.padding(.horizontal, 26).padding(.vertical, 17)
        ScrollView {
          Group {
            switch m.page {
            case .meter: Dashboard(m: m)
            case .compare: HistoryView(m: m, compare: true)
            case .history: HistoryView(m: m, compare: false)
            case .settings: Preferences(m: m)
            case .about: About(m: m)
            }
          }.padding(.horizontal, 26).padding(.bottom, 24)
        }.id(m.page)
      }.background(
        scheme == .dark ? Color(white: 0.105) : Color(red: 0.954, green: 0.963, blue: 0.975))
    }.frame(minWidth: 1000, minHeight: 700)
  }
}
