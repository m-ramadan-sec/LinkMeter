// swift-tools-version: 5.9
import PackageDescription

let package = Package(name: "LinkMeter", platforms: [.macOS(.v13)],
    products: [.executable(name: "linkmeter", targets: ["LinkMeterCLI"])],
    targets: [.target(name:"LinkMeterCore"),
              .executableTarget(name:"LinkMeterCLI",dependencies:["LinkMeterCore"]),
              .testTarget(name:"LinkMeterTests",dependencies:["LinkMeterCore"])])
