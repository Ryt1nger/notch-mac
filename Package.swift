// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "NotchMac", platforms: [.macOS(.v13)],
    products: [.executable(name: "NotchMac", targets: ["NotchMac"])],
    targets: [.executableTarget(name: "NotchMac"), .testTarget(name: "NotchMacTests", dependencies: ["NotchMac"])])
