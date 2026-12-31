import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable {
  case meter, compare, history, settings, about
  var symbol: String {
    switch self {
    case .meter: return "gauge.with.dots.needle.50percent"
    case .compare: return "chart.bar.xaxis"
    case .history: return "clock.arrow.circlepath"
    case .settings: return "gearshape"
    case .about: return "info.circle"
    }
  }
}

@MainActor final class Model: ObservableObject {
  private let defaults = UserDefaults.standard
  enum Launch: String { case menu, both, window }
  @Published var launch =
    Launch(rawValue: UserDefaults.standard.string(forKey: "launchStyle") ?? "") ?? .menu
  {
    didSet { defaults.set(launch.rawValue, forKey: "launchStyle") }
  }
  @Published var accent =
    Accent(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .amber
  {
    didSet { defaults.set(accent.rawValue, forKey: "accent") }
  }
  @Published var page = Page.meter
  @Published var arabic = false { didSet { defaults.set(arabic, forKey: "arabic") } }
  @Published var privacy = false { didSet { defaults.set(privacy, forKey: "private") } }
  @Published var mode = Mode.normal { didSet { defaults.set(mode.rawValue, forKey: "mode") } }
  @Published var repeats = 1 { didSet { defaults.set(repeats, forKey: "repeats") } }
  @Published var manual = "30" { didSet { defaults.set(manual, forKey: "manual") } }
  @Published var measured: Reading?
  @Published var referenceInput = ""
  @Published var referenceResult: Reading?
  private let maxInputBytes = 128 * 1024
  private let maxLinks = 32
  private(set) var lines = [String]()
  private var limitMessage: String {
    t(
      "Use up to 32 links and 128 KiB of text per test.",
      "الحد الأقصى 32 رابطًا و128 كيلوبايت لكل اختبار.")
  }
  @Published var text = "" {
    didSet {
      guard oldValue != text, !busy else { return }
      results = []
      readings = [:]
      selected = nil
      notice = ""
      guard text.utf8.count <= maxInputBytes else {
        text = oldValue
        notice = limitMessage
        return
      }
      lines = text.split(whereSeparator: \.isNewline).lazy
        .map { String($0).trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }.prefix(maxLinks + 1).map { $0 }
      if lines.count > maxLinks { notice = limitMessage }
    }
  }
  @Published var useGB = true
  var winningLink: String? {
    guard !busy, !fileConflict, let best = winner, lines.indices.contains(best.ordinal - 1) else {
      return nil
    }
    return lines[best.ordinal - 1]
  }

  func copyWinner() {
    guard let link = winningLink else { return }
    let board = NSPasteboard.general
    board.clearContents()
    notice =
      board.setString(link, forType: .string)
      ? t("Full link copied.", "تم نسخ الرابط الكامل.")
      : t("Clipboard unavailable.", "الحافظة غير متاحة.")
  }
  @Published var fileMB = ""
  @Published var results = [ResultRow]()
  @Published var readings = [UUID: Reading]()
  @Published var history = [ResultRow]()
  @Published var favorites = Set<String>()
  @Published var selected: UUID?
  @Published var live: Reading?
  @Published var busy = false
  @Published var calibrating = false
  @Published var consumed: Int64 = 0
  @Published var step = 0
  @Published var total = 0
  @Published var notice = ""
  @Published var referenceNotice = ""
  @Published var favoriteFilter = false
  private var worker: Task<Void, Never>?
  private var trial = UUID()
  private var sessionBefore: Int64 = 0

  @Published private(set) var automatic: Bool?
  private let autoSource: URL
  private var sampledAt: Date?
  private var networkChanged = false
  var needsSample: Bool {
    guard automatic == true else { return false }
    guard measured != nil, let sampledAt else { return true }
    return !(0..<900).contains(Date().timeIntervalSince(sampledAt))
  }
  var sourceLabel: String {
    automatic == true
      ? t("Auto", "تلقائي") : measured == nil ? t("Manual", "يدوي") : t("Measured", "مقاس")
  }
  var referenceLabel: String {
    if automatic == nil && measured == nil { return t("Connection speed…", "سرعة الاتصال…") }
    return sourceLabel + " · "
      + (needsSample ? t("Next test", "الاختبار التالي") : reference.map(rate) ?? "—")
  }
  var autoMessage: String {
    t(
      "Before your first test, after a network change or after 15 minutes, LinkMeter samples OVHcloud (Roubaix, France) for about 10 MB or 15 seconds. Extra traffic may apply. OVHcloud sees your IP, never your links. This estimates throughput to that host. Your choice is saved.",
      "قبل أول اختبار وبعد تغيّر الشبكة أو مرور 15 دقيقة، ينزّل التطبيق عينة من OVHcloud (Roubaix, France) بنحو 10 ميجابايت أو 15 ثانية وقد يزيد الاستهلاك. يرى المصدر عنوان IP ولا تصله روابطك. التقدير يخص هذا المصدر. يُحفظ اختيارك."
    )
  }
  func setAutomatic(_ enabled: Bool) {
    guard !busy else { return }
    automatic = enabled
    defaults.set(enabled, forKey: "automaticOVH1")
    measured = nil
    referenceNotice = ""
    notice = ""
  }
  func invalidateNetwork() {
    guard measured != nil || calibrating else { return }
    networkChanged = true
    stop()
    measured = nil
    notice = t(
      "Network changed. Previous reference cleared.", "تغيرت الشبكة. تم مسح المرجع السابق.")
    referenceNotice = notice
  }

  init(autoSource: URL = URL(string: "https://lil1-rbx.speedtest.network.ovh.net/files/10Mb.dat")!)
  {
    self.autoSource = autoSource
    automatic = defaults.object(forKey: "automaticOVH1") as? Bool
    arabic =
      defaults.object(forKey: "arabic") as? Bool
      ?? (Locale.preferredLanguages.first?.hasPrefix("ar") == true)
    privacy = defaults.bool(forKey: "private")
    mode = Mode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .quick
    repeats =
      [1, 3, 5].contains(defaults.integer(forKey: "repeats"))
      ? defaults.integer(forKey: "repeats") : 3
    manual = defaults.string(forKey: "manual") ?? "30"
    if let data = defaults.data(forKey: "history"),
      let previous = try? JSONDecoder().decode([ResultRow].self, from: data)
    {
      history = previous
    }
    favorites = Set(defaults.stringArray(forKey: "favorites") ?? [])
  }
  func t(_ en: String, _ ar: String) -> String { arabic ? ar : en }
  var estimate: Int { lines.count * mode.mb * repeats + (needsSample && !lines.isEmpty ? 10 : 0) }
  var fileConflict: Bool { results.first?.fileMatch == "mismatch" }
  var matchLabel: String? {
    switch results.first?.fileMatch {
    case "verified": return t("Full SHA-256 match", "تطابق بصمات الملفات الكاملة")
    case "reported": return t("SHA-256 agrees · server metadata", "تطابق البصمات المعلنة من الخادم")
    case "sizeOnly": return t("Same size · content unverified", "نفس الحجم · المحتوى غير مؤكّد")
    case "unknown": return t("File match unknown", "تعذّر التأكد من تطابق الملفات")
    case "mismatch": return t("Size or SHA-256 mismatch", "اختلاف في الحجم أو البصمة")
    default: return nil
    }
  }
  var ranked: [ResultRow] { ResultRow.ranked(results) }
  var winner: ResultRow? { ranked.first(where: { $0.problem == nil }) }
  var active: ResultRow? { results.first(where: { $0.id == selected }) ?? winner ?? results.first }
  var reference: Double? {
    if let measured { return measured.average }
    guard let n = number(manual), n >= 0.01, n <= 1_000_000 else { return nil }
    return n
  }
  func number(_ input: String) -> Double? {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "٫", with: ".")
    let ascii = value.map { $0.wholeNumberValue.map(String.init) ?? String($0) }.joined()
    return Double(ascii)
  }
  func ingest(_ raw: String) {
    guard !busy else { return }
    guard raw.utf8.count <= maxInputBytes else {
      notice = limitMessage
      return
    }
    let items = raw.split(whereSeparator: \.isWhitespace).compactMap { part -> String? in
      let field = String(part).trimmingCharacters(in: CharacterSet(charactersIn: "<>\""))
      return Input.parse(field) == nil ? nil : field
    }
    guard !items.isEmpty else {
      notice = t(
        "No direct HTTP or HTTPS links found.", "لم يتم العثور على رابط HTTP أو HTTPS صالح.")
      return
    }
    guard lines.count + items.count <= maxLinks else {
      notice = limitMessage
      return
    }
    text = (lines + items).joined(separator: "\n")
  }
  func paste() {
    ingest(
      NSPasteboard.general.string(forType: .string) ?? NSPasteboard.general.string(forType: .URL)
        ?? "")
  }
  func toggleStar(_ host: String) {
    if favorites.contains(host) { favorites.remove(host) } else { favorites.insert(host) }
    defaults.set(Array(favorites), forKey: "favorites")
  }
  func clearHistory() {
    history = []
    defaults.removeObject(forKey: "history")
  }
  func clearSession() {
    guard !busy else { return }
    results = []
    readings = [:]
    live = nil
    text = ""
    selected = nil
    notice = ""
    fileMB = ""
  }
  private func progress(for current: UUID) -> Probe.Progress {
    { [weak self] sample in
      Task { @MainActor in
        guard let self, self.trial == current else { return }
        self.live = sample
        self.consumed = self.sessionBefore + sample.bytes
      }
    }
  }
  func stop() { worker?.cancel() }
  private func transfer(_ url: URL, limit: Limit, allowRedirects: Bool = true) async -> Reading {
    let current = UUID()
    trial = current
    sessionBefore = consumed
    live = Reading(host: url.host ?? "")
    let r = await Probe.run(
      url, limit: limit, allowRedirects: allowRedirects, progress: progress(for: current))
    trial = UUID()
    consumed = sessionBefore + r.bytes
    return r
  }

  private func calibrate(_ url: URL, automatic isAuto: Bool) async -> Bool {
    if isAuto { measured = nil }
    let sample = await transfer(
      url, limit: isAuto ? Limit(bytes: 10_000_000, seconds: 15) : Limit(.normal),
      allowRedirects: !isAuto)
    guard !Task.isCancelled else { return false }
    referenceResult = sample
    if let problem = sample.problem {
      referenceNotice = problemLabel(problem)
    } else if sample.bytes < 500_000
      || (sample.elapsed < 0.2 && !(isAuto && sample.bytes >= 10_000_000))
    {
      referenceNotice = t("Sample too short.", "العينة قصيرة جدًا.")
    } else {
      measured = sample
      sampledAt = Date()
      if !isAuto {
        automatic = false
        defaults.set(false, forKey: "automaticOVH1")
        referenceInput = ""
      }
      referenceNotice = t("Reference applied for this session.", "تم اعتماد القياس لهذه الجلسة.")
      return true
    }
    if isAuto {
      notice =
        t(
          "Reference unavailable. Retry or use Manual in Settings. ",
          "تعذر قياس الشبكة. أعد المحاولة أو اختر السرعة اليدوية في الإعدادات. ") + referenceNotice
    }
    return false
  }

  func run(referenceTest: Bool = false) {
    guard !busy else { return }
    let inputs = referenceTest ? [referenceInput] : lines
    guard inputs.count <= maxLinks else {
      notice = limitMessage
      return
    }
    let urls = inputs.compactMap(Input.parse)
    let invalid = t(
      "Enter one direct HTTP(S) URL per line, without login credentials.",
      "أدخل رابط HTTP أو HTTPS مباشرًا في كل سطر دون بيانات تسجيل دخول.")
    guard !urls.isEmpty, urls.count == inputs.count else {
      if referenceTest { referenceNotice = invalid } else { notice = invalid }
      return
    }
    guard referenceTest || needsSample || reference != nil else {
      notice = t("Set a valid connection speed in Settings.", "حدد سرعة اتصال صالحة في الإعدادات.")
      return
    }
    var manualSize: Int64?
    if !referenceTest && !fileMB.isEmpty {
      guard let n = number(fileMB), n >= 0.000001, n < 1e9 else {
        notice = t("Enter a positive file size.", "أدخل حجمًا موجبًا.")
        return
      }
      manualSize = Int64(n * (useGB ? 1e9 : 1e6))
    }
    let auto = !referenceTest && needsSample
    networkChanged = false
    let save = !privacy
    let count = referenceTest ? 1 : repeats
    let limit = Limit(referenceTest ? .normal : mode)
    busy = true
    calibrating = referenceTest || auto
    if referenceTest {
      referenceResult = nil
      referenceNotice = ""
    } else {
      results = []
      readings = [:]
      selected = nil
      notice = ""
    }
    step = 0
    total = urls.count * count
    worker = Task {
      var historyChanged = false
      defer {
        if historyChanged {
          defaults.set(try? JSONEncoder().encode(history), forKey: "history")
        }
        if Task.isCancelled && !networkChanged {
          if referenceTest {
            referenceNotice = t("Cancelled", "تم الإلغاء")
          } else {
            notice = t("Cancelled", "تم الإلغاء")
          }
        }
        busy = false
        calibrating = false
        worker = nil
        live = nil
        trial = UUID()
      }
      if calibrating {
        guard await calibrate(auto ? autoSource : urls[0], automatic: auto), !referenceTest else {
          return
        }
        calibrating = false
      }
      guard let baseline = reference else { return }
      let useMeasured = measured != nil
      var files = MirrorCheck()
      for (index, url) in urls.enumerated() {
        var samples = [Reading]()
        for _ in 0..<count {
          if Task.isCancelled { return }
          step += 1
          let r = await transfer(url, limit: limit)
          if Task.isCancelled || r.problem == .cancelled { return }
          samples.append(r)
          if r.problem != nil { break }
        }
        files.include(samples)
        let result = ResultRow(
          samples: samples, ordinal: index + 1, reference: baseline, measured: useMeasured,
          manualSize: manualSize)
        let valid = samples.filter { $0.problem == nil }.sorted { $0.average < $1.average }
        readings[result.id] = valid.isEmpty ? samples.last : valid[valid.count / 2]
        results.append(result)
        let verdict = files.verdict
        results = results.map { row in
          var updated = row
          updated.fileMatch = verdict
          return updated
        }
        if save && !privacy {
          history.insert(result, at: 0)
          if history.count > 300 { history.removeLast(history.count - 300) }
          historyChanged = true
        }
      }
    }
  }
  func copy(_ rows: [ResultRow]) {
    let board = NSPasteboard.general
    board.clearContents()
    board.setString(Export.csv(rows), forType: .string)
  }
  func export(_ rows: [ResultRow], json: Bool) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [json ? .json : .commaSeparatedText]
    panel.nameFieldStringValue = json ? "LinkMeter.json" : "LinkMeter.csv"
    if panel.runModal() == .OK, let url = panel.url {
      do {
        let data = json ? try Export.json(rows) : Data(Export.csv(rows).utf8)
        try data.write(to: url, options: .atomic)
      } catch {
        let alert = NSAlert()
        alert.messageText = t("Could not save results.", "تعذر حفظ النتائج.")
        alert.runModal()
      }
    }
  }
  func pageName(_ p: Page) -> String {
    switch p {
    case .meter: return t("Speed test", "قياس السرعة")
    case .compare: return t("Compare", "المقارنة")
    case .history: return t("History", "السجل")
    case .settings: return t("Settings", "الإعدادات")
    case .about: return t("About", "حول التطبيق")
    }
  }
  func modeName(_ m: Mode) -> String {
    switch m {
    case .quick: return t("Quick", "سريع")
    case .normal: return t("Normal", "عادي")
    case .accurate: return t("Accurate", "دقيق")
    }
  }
  func gradeName(_ g: Grade) -> String {
    switch g {
    case .excellent: return t("Excellent", "ممتاز")
    case .good: return t("Good", "جيد")
    case .average: return t("Average", "متوسط")
    case .slow: return t("Slow", "بطيء")
    case .verySlow: return t("Very slow", "بطيء جدًا")
    }
  }
  func problemLabel(_ problem: Problem) -> String {
    switch problem {
    case .auth: return t("Login required", "يتطلب تسجيل الدخول")
    case .forbidden: return t("Access denied or link expired", "الوصول مرفوض أو الرابط منتهي")
    case .expired: return t("File removed or link expired", "الملف محذوف أو الرابط منتهي")
    case .html: return t("HTML page, not a file", "صفحة ويب وليست ملفًا")
    case .invalid: return t("Invalid response", "استجابة غير صالحة")
    case .http: return t("HTTP error", "خطأ HTTP")
    case .timeout: return t("Timed out", "انتهت المهلة")
    case .connection: return t("Connection failed", "فشل الاتصال")
    case .tls: return t("TLS verification failed", "تعذر التحقق من أمان الاتصال")
    case .redirect: return t("Unsupported redirect", "تحويل غير مدعوم")
    case .empty: return t("Empty file", "ملف فارغ")
    case .cancelled: return t("Cancelled", "تم الإلغاء")
    case .limited: return t("Rate limited", "السيرفر يحد من الطلبات")
    case .incomplete: return t("Incomplete transfer", "تنزيل غير مكتمل")
    }
  }
}
