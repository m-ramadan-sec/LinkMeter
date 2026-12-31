import CryptoKit
import Foundation

/// One short-lived session per trial. All mutable state lives on serial,
/// including the delegate callbacks, deadline and task cancellation.
public final class Probe: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  public typealias Progress = @Sendable (Reading) -> Void
  private let serial = DispatchQueue(label: "io.linkmeter.sample")
  private var state: Reading
  private let limit: Limit
  private let progress: Progress
  private var task: URLSessionDataTask?
  private var waiter: CheckedContinuation<Reading, Never>?
  private var timer: DispatchSourceTimer?
  private var ticker: DispatchSourceTimer?
  private var start = 0.0, last = 0.0
  private var lastBytes: Int64 = 0
  private var lastChunk = 0.0
  private var stopTime: Double?
  private var cancelled = false
  private var redirects = 0
  private let allowRedirects: Bool
  private var prefix = Data()
  private var hasher: SHA256?
  // Only the representation digest covers the full file on a 206 response.
  static func representationDigest(_ value: String?) -> Data? {
    guard let value else { return nil }
    let fields = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { $0.hasPrefix("sha-256=") }
    guard fields.count == 1, let item = fields.first, item.hasPrefix("sha-256=:"),
      item.hasSuffix(":"), item.count == 54,
      let data = Data(base64Encoded: String(item.dropFirst(9).dropLast())), data.count == 32
    else { return nil }
    return data
  }
  private var expected: Int64?
  private var now: Double { ProcessInfo.processInfo.systemUptime }
  private var rangeHeader: String { "bytes=0-\(limit.bytes-1)" }

  private init(_ url: URL, _ limit: Limit, _ allowRedirects: Bool, _ progress: @escaping Progress) {
    self.allowRedirects = allowRedirects
    self.limit = limit
    self.progress = progress
    self.state = Reading(host: url.host ?? "")
  }

  public static func run(
    _ url: URL, limit: Limit = Limit(.normal), allowRedirects: Bool = true,
    progress: @escaping Progress = { _ in }
  ) async -> Reading {
    let probe = Probe(url, limit, allowRedirects, progress)
    return await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        probe.serial.async { probe.begin(url, continuation) }
      }
    } onCancel: {
      probe.serial.async {
        probe.cancelled = true
        probe.stop(.cancelled)
      }
    }
  }

  private func begin(_ url: URL, _ continuation: CheckedContinuation<Reading, Never>) {
    guard !cancelled, Input.parse(url.absoluteString) != nil else {
      state.problem = cancelled ? .cancelled : .invalid
      continuation.resume(returning: state)
      return
    }
    waiter = continuation
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.httpShouldSetCookies = false
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.timeoutIntervalForRequest = limit.seconds + 1
    config.timeoutIntervalForResource = limit.seconds + 1
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = 1
    queue.underlyingQueue = serial
    let session = URLSession(configuration: config, delegate: self, delegateQueue: queue)
    var request = URLRequest(url: url)
    request.setValue(rangeHeader, forHTTPHeaderField: "Range")
    request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
    task = session.dataTask(with: request)
    start = now
    last = start
    let timer = DispatchSource.makeTimerSource(queue: serial)
    self.timer = timer
    timer.schedule(deadline: .now() + limit.seconds)
    timer.setEventHandler { [weak self] in self?.deadline() }
    timer.resume()
    let ticker = DispatchSource.makeTimerSource(queue: serial)
    self.ticker = ticker
    ticker.schedule(deadline: .now() + 0.2, repeating: .milliseconds(200))
    ticker.setEventHandler { [weak self] in self?.tick() }
    ticker.resume()
    task?.resume()
    session.finishTasksAndInvalidate()
  }

  // Sampling on a clock also represents intervals when no packets arrive.
  private func tick() {
    guard stopTime == nil, task != nil else { return }
    let clock = now
    guard clock - last > 0.05 else { return }
    state.elapsed = clock - start
    state.points.append(
      Point(state.elapsed, Double(state.bytes - lastBytes) * 8 / (clock - last) / 1e6))
    last = clock
    lastBytes = state.bytes
    progress(state)
  }

  private func deadline() {
    let stalled = now - lastChunk > 2
    stop(state.bytes == 0 || stalled ? .timeout : nil)
  }

  private func stop(_ problem: Problem?) {
    guard stopTime == nil, task != nil else { return }
    state.problem = problem
    stopTime = now
    timer?.cancel()
    task?.cancel()
  }

  public func urlSession(
    _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
      completionHandler(.performDefaultHandling, nil)
    } else {
      state.status = (challenge.failureResponse as? HTTPURLResponse)?.statusCode
      stop(.auth)
      completionHandler(.cancelAuthenticationChallenge, nil)
    }
  }

  public func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    redirects += 1
    guard allowRedirects, stopTime == nil, redirects <= 8, let url = request.url,
      Input.parse(url.absoluteString) != nil,
      !(response.url?.scheme?.lowercased() == "https" && url.scheme?.lowercased() == "http")
    else {
      stop(.redirect)
      completionHandler(nil)
      return
    }
    var next = URLRequest(url: url)
    next.setValue(rangeHeader, forHTTPHeaderField: "Range")
    next.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    next.setValue("no-store", forHTTPHeaderField: "Cache-Control")
    completionHandler(next)
  }

  static func contentRange(_ header: String) -> (length: Int64, total: Int64?)? {
    let parts = header.lowercased().split(separator: " ")
    guard parts.count == 2, parts[0] == "bytes" else { return nil }
    let sizes = parts[1].split(separator: "/", omittingEmptySubsequences: false)
    guard sizes.count == 2 else { return nil }
    let segment = sizes[0].split(separator: "-", omittingEmptySubsequences: false)
    guard segment.count == 2, segment[0] == "0", let end = Int64(segment[1]), end >= 0,
      end < Int64.max
    else { return nil }
    if sizes[1] == "*" { return (end + 1, nil) }
    guard let total = Int64(sizes[1]), total > end else { return nil }
    return (end + 1, total)
  }

  private func validate(_ response: HTTPURLResponse) -> Problem? {
    guard !response.allHeaderFields.isEmpty else { return .invalid }
    state.status = response.statusCode
    switch response.statusCode {
    case 401, 407: return .auth
    case 403: return .forbidden
    case 410: return .expired
    case 429: return .limited
    case 200: state.range = .ignored
    case 206: state.range = .confirmed
    case 300..<400: return .redirect
    default: return .http
    }
    if ["text/html", "application/xhtml+xml"].contains(response.mimeType ?? "") { return .html }
    if let encoding = response.value(forHTTPHeaderField: "Content-Encoding"),
      encoding.lowercased() != "identity"
    {
      return .invalid
    }
    let length = response.expectedContentLength
    if response.statusCode == 200 && length < 0
      && response.value(forHTTPHeaderField: "Content-Type") == nil
      && response.value(forHTTPHeaderField: "Transfer-Encoding") == nil
      && response.value(forHTTPHeaderField: "Content-Disposition") == nil
    {
      return .invalid
    }
    if length == 0 { return .empty }
    if response.statusCode == 206 {
      guard let span = Self.contentRange(response.value(forHTTPHeaderField: "Content-Range") ?? ""),
        length < 0 || length == span.length, span.length <= limit.bytes
      else {
        state.range = .unknown
        return .invalid
      }
      state.size = span.total
      expected = span.length
    } else if length > 0 {
      state.size = length
      expected = length
    }
    state.declaredDigest = Self.representationDigest(
      response.value(forHTTPHeaderField: "Repr-Digest"))
    if let size = state.size, size == expected && size <= limit.bytes { hasher = SHA256() }
    if let name = response.suggestedFilename, !name.contains("?"), !name.contains("#") {
      state.filename = String(name.prefix(180))
    }
    return nil
  }

  public func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    guard stopTime == nil, let http = response as? HTTPURLResponse else {
      stop(.invalid)
      completionHandler(.cancel)
      return
    }
    if let failure = validate(http) {
      stop(failure)
      completionHandler(.cancel)
      return
    }
    completionHandler(.allow)
  }

  public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data)
  {
    guard stopTime == nil else { return }
    hasher?.update(data: data)
    state.bytes += Int64(data.count)
    if prefix.count < 512 {
      prefix.append(data.prefix(512 - prefix.count))
      let sniff = String(decoding: prefix, as: UTF8.self).trimmingCharacters(
        in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{feff}"))
      ).lowercased()
      if sniff.hasPrefix("<html") || sniff.hasPrefix("<!doctype html") || sniff.hasPrefix("<head>")
      {
        stop(.html)
        return
      }
    }
    let clock = now
    lastChunk = clock
    state.elapsed = clock - start
    if state.bytes >= limit.bytes || state.elapsed >= limit.seconds { stop(nil) }
  }

  public func urlSession(
    _ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics
  ) {
    guard let m = metrics.transactionMetrics.last else { return }
    func ms(_ a: Date?, _ b: Date?) -> Double? {
      guard let a, let b else { return nil }
      return max(0, b.timeIntervalSince(a) * 1000)
    }
    state.timings.dns = ms(m.domainLookupStartDate, m.domainLookupEndDate)
    state.timings.connect = ms(m.connectStartDate, m.secureConnectionStartDate ?? m.connectEndDate)
    state.timings.tls = ms(m.secureConnectionStartDate, m.secureConnectionEndDate)
    state.timings.firstByte = ms(m.requestStartDate, m.responseStartDate)
  }

  public func urlSession(
    _ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?
  ) {
    timer?.cancel()
    timer = nil
    ticker?.cancel()
    ticker = nil
    state.elapsed = max(0.000001, (stopTime ?? now) - start)
    if cancelled {
      state.problem = .cancelled
    } else if stopTime == nil, let error {
      switch (error as? URLError)?.code {
      case .timedOut: state.problem = .timeout
      case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
        .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
        state.problem = .tls
      default: state.problem = .connection
      }
    } else if state.problem == nil {
      if state.bytes == 0 {
        state.problem = .empty
      } else if stopTime == nil, let expected, state.bytes != expected {
        state.problem = .incomplete
      }
    }
    if state.problem == nil, state.bytes == state.size, let hasher {
      state.computedDigest = Data(hasher.finalize())
    }
    if state.points.isEmpty && state.bytes > 0 {
      state.points = [Point(state.elapsed, state.average)]
    }
    self.task = nil
    let continuation = waiter
    waiter = nil
    continuation?.resume(returning: state)
  }
}
