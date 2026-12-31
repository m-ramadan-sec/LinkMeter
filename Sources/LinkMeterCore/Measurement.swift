import Foundation

public enum Mode: String, CaseIterable, Codable, Sendable {
  case quick, normal, accurate
  public var mb: Int {
    switch self {
    case .quick: return 4
    case .normal: return 15
    case .accurate: return 40
    }
  }
  public var seconds: Int {
    switch self {
    case .quick: return 5
    case .normal: return 15
    case .accurate: return 30
    }
  }
}

public struct Limit: Sendable {
  let bytes: Int64
  let seconds: Double
  public init(_ mode: Mode) {
    bytes = Int64(mode.mb) * 1_000_000
    seconds = Double(mode.seconds)
  }
  init(bytes: Int64, seconds: Double) {
    self.bytes = bytes
    self.seconds = seconds
  }
}

public enum Input {
  public static func parse(_ raw: String) -> URL? {
    guard raw.utf8.count <= 16 * 1024 else { return nil }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.contains("\\"),
      !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
      let url = URL(string: text), let scheme = url.scheme?.lowercased(),
      ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty,
      url.user == nil, url.password == nil, url.port.map({ (1...65535).contains($0) }) ?? true
    else { return nil }
    return url
  }
}

public enum Problem: String, Codable, Sendable {
  case expired, forbidden, auth, html, invalid, http, timeout, connection, tls, redirect, empty,
    cancelled, limited, incomplete
}
public enum RangeState: String, Codable, Sendable { case confirmed, ignored, unknown }
public struct Point: Codable, Sendable {
  public let time: Double
  public let mbps: Double
  public init(_ time: Double, _ mbps: Double) {
    self.time = time
    self.mbps = mbps
  }
}
public struct Timings: Codable, Sendable {
  public var dns, connect, tls, firstByte: Double?
}
public struct Reading: Sendable {
  public var host: String
  var declaredDigest, computedDigest: Data?
  public var filename: String?
  public var size: Int64?
  public var range: RangeState = .unknown
  public var bytes: Int64 = 0
  public var elapsed: Double = 0
  public var timings = Timings()
  public var points: [Point] = []
  public var problem: Problem?
  public var status: Int?
  public var average: Double {
    elapsed > 0 ? Double(bytes) * 8 / elapsed / 1_000_000 : 0
  }
  public var peak: Double { max(average, points.map(\.mbps).max() ?? 0) }
  public var stability: Double? {
    let values = points.map(\.mbps)
    guard values.count >= 4 else { return nil }
    let n = Double(values.count)
    let mean = values.reduce(0, +) / n
    guard mean > 0 else { return nil }
    let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n
    return max(0, 1 - sqrt(variance) / mean) * 100
  }
  public init(host: String) { self.host = host }
}

public enum Grade: String, Codable, Sendable {
  case excellent, good, average, slow, verySlow
  public init(percent: Double) {
    switch percent {
    case 90...: self = .excellent
    case 70...: self = .good
    case 40...: self = .average
    case 15...: self = .slow
    default: self = .verySlow
    }
  }
}

// No URL, path, query, filename, raw headers or server-provided error text.
public struct ResultRow: Identifiable, Codable, Sendable {
  public let id: UUID
  public let date: Date
  public let host: String
  public let ordinal: Int
  public let reference: Double
  public let measuredReference: Bool
  public let mbps: Double
  public let bytes: Int64
  public let size: Int64?
  public let peak: Double
  public let stability: Double?
  public let timings: Timings
  public let range: RangeState
  public let problem: Problem?
  public let status: Int?
  public var fileMatch: String?
  public let trialStability: Double?
  public let attempts: Int
  public let successes: Int
  public let elapsed: Double
  public var percent: Double { mbps / reference * 100 }
  public var grade: Grade? { problem == nil ? Grade(percent: percent) : nil }
  public var eta: Double? {
    guard let size, mbps > 0 else { return nil }
    return Double(size) * 8 / (mbps * 1_000_000)
  }
  public var possibleCap: Bool {
    problem == nil && measuredReference && elapsed >= 4 && percent < 55 && (stability ?? 0) >= 90
  }
  public init(
    samples: [Reading], ordinal: Int, reference: Double, measured: Bool = false,
    manualSize: Int64? = nil
  ) {
    precondition(!samples.isEmpty && reference > 0)
    let valid = samples.filter { $0.problem == nil && $0.average > 0 }.sorted {
      $0.average < $1.average
    }
    let middle = valid.count / 2
    let r = valid.isEmpty ? samples.last! : valid[middle]
    id = UUID()
    date = Date()
    host = r.host
    self.ordinal = ordinal
    self.reference = reference
    measuredReference = measured
    if valid.isEmpty {
      mbps = 0
    } else {
      mbps = (valid[middle].average + valid[(valid.count - 1) / 2].average) / 2
    }
    attempts = samples.count
    successes = valid.count
    bytes = samples.reduce(0) { $0 + $1.bytes }
    size = manualSize ?? r.size
    peak = valid.map(\.peak).max() ?? 0
    stability = r.stability
    if valid.count >= 2 {
      let n = Double(valid.count)
      let mean = valid.reduce(0.0) { $0 + $1.average } / n
      let variance = valid.reduce(0.0) { $0 + pow($1.average - mean, 2) } / n
      trialStability = max(0, 1 - sqrt(variance) / mean) * 100
    } else {
      trialStability = nil
    }
    timings = r.timings
    range = r.range
    problem = valid.isEmpty ? (r.problem ?? .empty) : nil
    status = r.status
    elapsed = r.elapsed
  }
  public static func ranked(_ rows: [ResultRow]) -> [ResultRow] {
    rows.sorted { a, b in a.mbps == b.mbps ? a.ordinal < b.ordinal : a.mbps > b.mbps }
  }
}
public enum Export {
  public static func json(_ rows: [ResultRow]) throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    // Enrich exports without duplicating derived values in saved history.
    var records =
      try JSONSerialization.jsonObject(with: encoder.encode(rows)) as? [[String: Any]] ?? []
    for (i, row) in rows.enumerated() where row.problem == nil {
      records[i]["utilizationPercent"] = row.percent
      records[i]["grade"] = row.grade?.rawValue
      records[i]["etaSeconds"] = row.eta
      records[i]["possibleCap"] = row.possibleCap
    }
    return try JSONSerialization.data(
      withJSONObject: records, options: [.prettyPrinted, .sortedKeys])
  }
  public static func csv(_ rows: [ResultRow]) -> String {
    let iso = ISO8601DateFormatter()
    var lines = [
      "date,server,position,mbps,reference_mbps,reference_source,utilization_pct,peak_mbps,stability_pct,body_bytes,file_bytes,eta_s,dns_ms,connect_ms,tls_ms,ttfb_ms,range,grade,error,http_status,successful,attempts,trial_stability_pct,file_match"
    ]
    for row in rows {
      let host =
        ("=+-@".contains(row.host.first ?? " ") ? "'" : "")
        + row.host.replacingOccurrences(of: "\"", with: "\"\"")
      func num<T>(_ n: T?) -> String { n.map { String(describing: $0) } ?? "" }
      let timing = row.timings
      let values = [
        iso.string(from: row.date), "\"\(host)\"", String(row.ordinal), num(row.mbps),
        num(row.reference),
        row.measuredReference ? "measured" : "manual", num(row.percent), num(row.peak),
        num(row.stability),
        num(row.bytes), num(row.size), num(row.eta), num(timing.dns), num(timing.connect),
        num(timing.tls),
        num(timing.firstByte), row.range.rawValue, row.grade?.rawValue ?? "",
        row.problem?.rawValue ?? "",
        num(row.status), num(row.successes), num(row.attempts), num(row.trialStability),
        row.fileMatch ?? "",
      ]
      lines.append(values.joined(separator: ","))
    }
    return lines.joined(separator: "\r\n") + "\r\n"
  }
}

// Compare observed representations, never a user-provided size or filename.
// The evidence stays in memory. Only the verdict crosses the export boundary.
public struct MirrorCheck {
  private var sizes = Set<Int64>()
  private var hashes = Set<Data>()
  private var missingSize = false, missingDigest = false, partial = false
  private var mirrors = 0
  public init() {}
  public mutating func include(_ samples: [Reading]) {
    let valid = samples.filter { $0.problem == nil && $0.bytes > 0 }
    guard !valid.isEmpty else { return }
    mirrors += 1
    for s in valid {
      if let size = s.size { sizes.insert(size) } else { missingSize = true }
      if let digest = s.declaredDigest { hashes.insert(digest) }
      if let digest = s.computedDigest { hashes.insert(digest) } else { partial = true }
      if s.declaredDigest == nil && s.computedDigest == nil { missingDigest = true }
    }
  }
  public var verdict: String? {
    if sizes.count > 1 || hashes.count > 1 { return "mismatch" }
    guard mirrors > 1 else { return nil }
    if !missingDigest { return partial ? "reported" : "verified" }
    return missingSize ? "unknown" : "sizeOnly"
  }
}
