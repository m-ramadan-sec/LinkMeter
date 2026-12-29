import XCTest

#if SWIFT_PACKAGE
  @testable import LinkMeterCore
#endif

final class MeasurementTests: XCTestCase {
  func testURLSafetyAndSignedPath() {
    for s in [
      "file:///a", "data:,x", "http://", "ftp://lab", "https://user:pass@localhost",
      "https://example.test\n/evil", "http://example.test:99999",
    ] {
      XCTAssertNil(Input.parse(s))
    }
    XCTAssertNil(Input.parse("https://example.test/" + String(repeating: "a", count: 16384)))
    let signed = "https://example.test/r%2Fx?a=%2B%2F&b=" + String(repeating: "a", count: 6000)
    XCTAssertEqual(Input.parse(signed)?.absoluteString, signed)
  }
  func testRatings() {
    XCTAssertEqual(
      [0, 15, 40, 70, 90, 140].map { Grade(percent: $0) },
      [.verySlow, .slow, .average, .good, .excellent, .excellent])
  }
  func testRanges() {
    for bad in ["items 0-1/2", "bytes 1-9/10", "bytes 0-9/9", "bytes 0-9223372036854775807/*"] {
      XCTAssertNil(Probe.contentRange(bad))
    }
    XCTAssertEqual(Probe.contentRange("bytes 0-999/*")?.length, 1000)
  }
  func testMedianPrivacyAndETA() throws {
    let samples = [1, 12, 3].map { count -> Reading in
      var s = Reading(host: "files.test")
      s.elapsed = 1
      s.bytes = Int64(count) * 1_000_000
      s.filename = "secret.bin"
      return s
    }
    let r = ResultRow(samples: samples, ordinal: 1, reference: 30, manualSize: 60_000_000)
    XCTAssertEqual(r.mbps, 24)
    XCTAssertEqual(r.percent, 80)
    XCTAssertEqual(r.eta, 20)
    XCTAssertEqual(r.bytes, 16_000_000)
    let pair = ResultRow(samples: Array(samples.prefix(2)), ordinal: 2, reference: 30)
    XCTAssertEqual(pair.mbps, 52)
    XCTAssertEqual(ResultRow.ranked([r, pair]).first?.ordinal, 2)
    XCTAssertFalse(Export.csv([r]).contains("secret"))
    XCTAssertFalse(String(decoding: try Export.json([r]), as: UTF8.self).contains("secret"))
  }
  func testPartialFailuresAndExports() throws {
    var ok = Reading(host: "site.test")
    ok.bytes = 1_000_000
    ok.elapsed = 1
    var failed = Reading(host: "site.test")
    failed.problem = .limited
    failed.bytes = 32
    let row = ResultRow(samples: [ok, failed], ordinal: 1, reference: 4)
    XCTAssertEqual(row.successes, 1)
    XCTAssertEqual(row.bytes, 1_000_032)
    XCTAssertEqual(row.percent, 200)
    let records = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Export.json([row])) as? [[String: Any]])
    XCTAssertEqual(records.first?["utilizationPercent"] as? Double, 200)
    XCTAssertEqual(records.first?["grade"] as? String, "excellent")
  }
  func testCapRequiresMeasuredReference() {
    var r = Reading(host: "x.test")
    r.elapsed = 6
    r.bytes = 6_000_000
    r.points = (1...6).map { Point(Double($0), 8) }
    XCTAssertEqual(r.stability, 100)
    XCTAssertFalse(ResultRow(samples: [r], ordinal: 1, reference: 30).possibleCap)
    XCTAssertTrue(ResultRow(samples: [r], ordinal: 1, reference: 30, measured: true).possibleCap)
    r.problem = .timeout
    XCTAssertNil(ResultRow(samples: [r], ordinal: 1, reference: 30).grade)
  }
}
