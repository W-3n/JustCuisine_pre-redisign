// swift-tools-version: 5.9
import PackageDescription

// JustCuisineKit — moteur métier PUR.
// Ne dépend QUE de Foundation : aucun import SwiftUI / SwiftData possible ici,
// ce qui garantit par le compilateur l'indépendance du cœur vis-à-vis de l'UI.
let package = Package(
    name: "JustCuisineKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "JustCuisineKit", targets: ["JustCuisineKit"])
    ],
    targets: [
        .target(name: "JustCuisineKit", resources: [.process("Resources")]),
        .testTarget(
            name: "JustCuisineKitTests",
            dependencies: ["JustCuisineKit"]
        )
    ]
)
