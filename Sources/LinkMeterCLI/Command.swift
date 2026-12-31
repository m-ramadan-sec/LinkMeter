import Foundation

#if SWIFT_PACKAGE
  import LinkMeterCore
#endif
@main struct Command {
  static func main() async {
    let args = Array(CommandLine.arguments.dropFirst())
    if args.contains("--help") {
      print(
        "linkmeter [quick|normal|accurate] [reference-Mbps] [1|3|5] < urls.txt\nOne HTTP(S) URL per line on stdin. JSON on stdout. No URL arguments."
      )
      return
    }
    guard args.count <= 3, let trials = Int(args.count == 3 ? args[2] : "1"),
      [1, 3, 5].contains(trials), let mode = Mode(rawValue: args.first ?? "normal"),
      let reference = Double(args.count >= 2 ? args[1] : "30"),
      (0.01...1_000_000).contains(reference)
    else { exit(2) }
    var urls = [URL]()
    while let line = readLine() {
      if line.isEmpty { continue }
      guard let url = Input.parse(line) else {
        FileHandle.standardError.write(Data("Invalid input URL\n".utf8))
        exit(2)
      }
      urls.append(url)
    }
    guard !urls.isEmpty else { exit(2) }
    var results = [ResultRow]()
    var files = MirrorCheck()
    for (i, url) in urls.enumerated() {
      var samples = [Reading]()
      for _ in 0..<trials {
        let sample = await Probe.run(url, limit: Limit(mode))
        samples.append(sample)
        if sample.problem != nil { break }
      }
      files.include(samples)
      results.append(ResultRow(samples: samples, ordinal: i + 1, reference: reference))
    }
    for i in results.indices { results[i].fileMatch = files.verdict }
    guard let data = try? Export.json(ResultRow.ranked(results)) else { exit(2) }
    FileHandle.standardOutput.write(data)
    if files.verdict == "mismatch" || results.contains(where: { $0.problem != nil }) { exit(1) }
  }
}
