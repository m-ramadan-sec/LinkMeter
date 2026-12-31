import Foundation

/// Compiled as a standalone macOS test so the app's preferences are never touched.
@main struct CalibrationChecks {
  @MainActor static func main() async throws {
    let name = ProcessInfo.processInfo.processName
    precondition(name == "LinkMeterCalibrationChecks")
    let prefs = UserDefaults.standard
    prefs.removePersistentDomain(forName: name)
    defer { prefs.removePersistentDomain(forName: name) }

    let fixture = Process()
    fixture.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    fixture.arguments = ["python3", "Scripts/fixture.py"]
    let pipe = Pipe()
    fixture.standardOutput = pipe
    try fixture.run()
    defer { fixture.terminate() }
    let port = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let base = "http://127.0.0.1:\(port)"
    let model = Model(autoSource: URL(string: base + "/line")!)
    @MainActor func waitForEnd(_ m: Model) async throws {
      for _ in 0..<500 {
        if !m.busy { return }
        try await Task.sleep(nanoseconds: 50_000_000)
      }
      fatalError("Calibration timed out")
    }
    precondition(model.automatic == nil && !model.needsSample)
    model.ingest(String(repeating: "a", count: 131073))
    precondition(model.lines.isEmpty && !model.notice.isEmpty)
    model.text = Array(repeating: base + "/small", count: 33).joined(separator: "\n")
    model.run()
    precondition(!model.busy && !model.notice.isEmpty && model.consumed == 0)
    model.text = base + "/small?marker=fixture_only"
    model.mode = .quick
    model.repeats = 1
    model.setAutomatic(true)
    precondition(model.estimate == 14 && model.consumed == 0)
    model.run()
    try await waitForEnd(model)
    precondition(model.winner?.measuredReference == true && model.history.count == 1)
    precondition(model.measured?.bytes == 10_000_000 && model.estimate == 4)
    let before = model.consumed
    model.run()
    try await waitForEnd(model)
    precondition(model.consumed == before + 10000)
    model.invalidateNetwork()
    precondition(model.needsSample && model.measured == nil)
    model.run()
    precondition(model.calibrating)
    model.stop()
    try await waitForEnd(model)
    precondition(model.results.isEmpty && model.needsSample)
    model.run()
    try await Task.sleep(nanoseconds: 200_000_000)
    model.invalidateNetwork()
    try await waitForEnd(model)
    precondition(model.results.isEmpty && model.measured == nil)
    let short = Model(autoSource: URL(string: base + "/small")!)
    precondition(short.needsSample)
    short.text = model.text
    short.run()
    try await waitForEnd(short)
    precondition(short.results.isEmpty && short.consumed == 10000 && !short.notice.isEmpty)
    let moved = Model(autoSource: URL(string: base + "/redirect")!)
    moved.text = model.text
    moved.run()
    try await waitForEnd(moved)
    precondition(moved.referenceResult?.problem == .redirect && moved.consumed == 0)
    short.setAutomatic(false)
    short.run()
    try await waitForEnd(short)
    precondition(short.winner?.measuredReference == false && short.consumed == 20000)
    print(
      "Calibration OK. Consent, budget, reuse, network changes, cancellation, short sample and manual override."
    )
  }
}
