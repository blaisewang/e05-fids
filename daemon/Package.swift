// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "e05-fids",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "FIDSCore"),
        .executableTarget(name: "e05-fids", dependencies: ["FIDSCore"]),
        // The badge's own C sources from firmware/src, linked into the checks as the receiving end.
        .target(name: "CBadge"),
        .executableTarget(name: "fids-check", dependencies: ["FIDSCore", "CBadge"]),
    ]
)
