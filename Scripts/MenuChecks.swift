import AppKit

/// Run in a logged-in Mac session as a separate executable, with its own defaults.
@main struct MenuChecks {
  @MainActor static func main() async throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    let name = ProcessInfo.processInfo.processName
    precondition(name == "LinkMeterPanelChecks")
    let prefs = UserDefaults.standard
    prefs.removePersistentDomain(forName: name)
    defer { prefs.removePersistentDomain(forName: name) }
    prefs.set(true, forKey: "introducedMenu")
    precondition(Model().accent == .amber)
    prefs.set("unknown", forKey: "accent")
    let status = StatusController()
    precondition(status.model.accent == .amber)
    status.applicationDidFinishLaunching(
      Notification(name: NSApplication.didFinishLaunchingNotification))
    try await Task.sleep(nanoseconds: 180_000_000)
    guard let button = status.item?.button else { fatalError("Missing status button") }
    @MainActor func click() {
      precondition(button.sendAction(button.action, to: button.target))
    }
    let input = "https://example.test/fixture"
    status.model.text = input
    var times: [Double] = []
    weak var first: NSPopover?
    for i in 0..<12 {
      let start = ProcessInfo.processInfo.systemUptime
      click()
      times.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
      try await Task.sleep(nanoseconds: 40_000_000)
      precondition(status.popover?.isShown == true)
      if i == 0 { first = status.popover }
      let option = Accent.allCases[i % Accent.allCases.count]
      status.model.accent = option
      precondition(Model().accent == option && status.model.text == input)
      precondition(first === status.popover)
      switch i % 3 {
      case 0: click()
      case 1: status.closeDashboard()
      default: status.popover?.performClose(nil)
      }
      try await Task.sleep(nanoseconds: 20_000_000)
      precondition(status.popover?.isShown != true)
    }
    print("First open (ms)", times[0], "median reopen (ms)", times.dropFirst().sorted()[5])
    click()
    try await Task.sleep(nanoseconds: 3_300_000_000)
    precondition(status.popover === first && first?.isShown == true)
    click()
    try await Task.sleep(nanoseconds: 3_300_000_000)
    precondition(status.popover == nil && first == nil)
    click()
    precondition(status.popover?.isShown == true && status.model.text == input)
    status.show(.settings)
    precondition(status.model.page == .settings && status.popover?.isShown != true)
    status.closeDashboard()
    status.model.launch = .window
    precondition(status.item == nil && status.popover == nil)
    status.model.launch = .menu
    precondition(status.item != nil)
    status.model.launch = .window
    print("Menu checks passed. No link was requested.")
  }
}
