import XCTest

#if SWIFT_PACKAGE
  @testable import LinkMeterCore
#endif

final class NetworkTests: XCTestCase {
  // Routes carry no shared state. Starting Python once also avoids repeated
  // toolchain startup delays on freshly provisioned macOS runners.
  private static let server = Process()
  private static var port = ""

  override class func setUp() {
    super.setUp()
    do {
      try startServer()
    } catch {
      XCTFail("Could not start the loopback fixture")
    }
  }

  private static func startServer() throws {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(
        "Scripts/fixture.py")
    server.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    server.arguments = ["python3", file.path]
    let pipe = Pipe()
    server.standardOutput = pipe
    try server.run()
    port = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    XCTAssertNotNil(Int(port))
  }
  override class func tearDown() {
    if server.isRunning {
      server.terminate()
      server.waitUntilExit()
    }
    super.tearDown()
  }
  private func run(_ route: String, seconds: Double = 2, bytes: Int64 = 300000) async -> Reading {
    await Probe.run(
      URL(string: "http://127.0.0.1:\(Self.port)/\(route)?signed=private")!,
      limit: Limit(bytes: bytes, seconds: seconds))
  }
  func testRedirectAndRange() async {
    let r = await run("redirect")
    XCTAssertNil(r.problem)
    XCTAssertEqual(r.range, .confirmed)
    XCTAssertEqual(r.bytes, 300000)
    XCTAssertEqual(r.size, 1_500_000_000)
    XCTAssertEqual(r.filename, "archive.bin")
    XCTAssertNotNil(r.timings.firstByte)
  }
  func testRedirectDoesNotCarryCookies() async {
    let r = await run("cookie")
    XCTAssertNil(r.problem)
    XCTAssertEqual(r.bytes, 300000)
  }
  func testMirrorEvidence() async {
    let small = await run("small")
    let other = await run("different")
    let advertised = await run("digest")
    let malformed = await run("malformed")
    let partial = await run("part-only")
    let changed = await run("other-digest")
    let wrong = await run("wrong")
    XCTAssertNotNil(small.computedDigest)
    XCTAssertNil(advertised.computedDigest)
    XCTAssertNil(malformed.declaredDigest)
    XCTAssertNil(partial.declaredDigest)
    func match(_ a: Reading, _ b: Reading) -> String? {
      var check = MirrorCheck()
      check.include([a])
      check.include([b])
      return check.verdict
    }
    XCTAssertEqual(match(small, small), "verified")
    XCTAssertEqual(match(small, other), "mismatch")
    XCTAssertEqual(match(small, advertised), "mismatch")
    XCTAssertEqual(match(advertised, advertised), "reported")
    XCTAssertEqual(match(advertised, changed), "mismatch")
    XCTAssertEqual(match(malformed, partial), "sizeOnly")
    XCTAssertEqual(match(small, wrong), "mismatch")
    var unknown = partial
    unknown.size = nil
    XCTAssertEqual(match(unknown, partial), "unknown")
    var check = MirrorCheck()
    check.include([small, other])
    XCTAssertEqual(check.verdict, "mismatch")
  }

  func testTrialStabilityAndHistory() {
    var a = Reading(host: "test")
    a.elapsed = 1
    a.bytes = 1_000_000
    var b = a
    b.bytes = 3_000_000
    let row = ResultRow(samples: [a, b], ordinal: 1, reference: 30)
    XCTAssertEqual(row.trialStability, 50)
    XCTAssertEqual(row.mbps, 16)
    b.problem = .timeout
    let single = ResultRow(samples: [a, b], ordinal: 1, reference: 30)
    XCTAssertNil(single.trialStability)
    XCTAssertEqual(single.successes, 1)
  }
  func testSmallFile() async {
    let r = await run("small")
    XCTAssertEqual(r.bytes, 10000)
    XCTAssertNil(r.problem)
  }
  func testIgnoredRangeStopsEarly() async {
    let r = await run("ignore")
    XCTAssertEqual(r.range, .ignored)
    XCTAssertGreaterThanOrEqual(r.bytes, 300000)
    XCTAssertLessThan(r.bytes, 1_000_000)
    XCTAssertNil(r.problem)
  }
  func testDeadlineAndRate() async {
    let r = await run("trickle", seconds: 1.1, bytes: 15_000_000)
    XCTAssertNil(r.problem)
    XCTAssertLessThan(r.elapsed, 2)
    XCTAssertGreaterThan(r.average, 0.4)
    XCTAssertLessThan(r.average, 1.8)
    XCTAssertGreaterThan(r.points.count, 1)
    let wait = await run("wait", seconds: 0.25)
    XCTAssertEqual(wait.problem, .timeout)
  }
  func testFailureClassification() async {
    let cases: [String: Problem] = [
      "401": .auth, "403": .forbidden, "410": .expired, "404": .http, "429": .limited,
      "html": .html, "sniff": .html, "bad-range": .invalid, "loop": .redirect,
    ]
    for (route, expected) in cases {
      let r = await run(route)
      XCTAssertEqual(r.problem, expected, route)
    }
    for route in ["unsafe", "broken", "truncate"] {
      let r = await run(route)
      XCTAssertNotNil(r.problem, route)
    }
  }
  func testStallShowsZeroAndTimesOut() async {
    let result = await run("stall", seconds: 2.6)
    XCTAssertGreaterThan(result.bytes, 0)
    XCTAssertEqual(result.points.last?.mbps, 0)
    XCTAssertEqual(result.problem, .timeout)
  }
  func testAuthChallengeIsNotRetried() async {
    let result = await run("challenge")
    XCTAssertEqual(result.problem, .auth)
  }
  func testCancellation() async throws {
    let job = Task { await self.run("wait", seconds: 15) }
    try await Task.sleep(nanoseconds: 120_000_000)
    job.cancel()
    let r = await job.value
    XCTAssertEqual(r.problem, .cancelled)
    XCTAssertLessThan(r.elapsed, 1)
  }
}
