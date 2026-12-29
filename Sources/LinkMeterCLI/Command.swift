import Foundation

#if SWIFT_PACKAGE
  import LinkMeterCore
#endif
@main struct Command {
  static func main() async {
    let args = Array(CommandLine.arguments.dropFirst())
    if args.contains("--help") {
      print(
        "linkmeter [quick|normal|accurate] [reference-Mbps] < urls.txt\nOne HTTP(S) URL per line on stdin. JSON on stdout. No URL arguments."
      )
      return
    }
    guard args.count <= 2, let mode = Mode(rawValue: args.first ?? "normal"),
      let reference = Double(args.count == 2 ? args[1] : "30"),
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
    for (i, url) in urls.enumerated() {
      let sample = await Probe.run(url, limit: Limit(mode))
      results.append(ResultRow(samples: [sample], ordinal: i + 1, reference: reference))
    }
    guard let data = try? Export.json(ResultRow.ranked(results)) else { exit(2) }
    FileHandle.standardOutput.write(data)
    if results.contains(where: { $0.problem != nil }) { exit(1) }
  }
}
