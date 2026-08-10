import Foundation

extension Foundation.Bundle {
    static nonisolated let module: Bundle = {
        let mainPath = Bundle.main.bundleURL.appendingPathComponent("JustCuisineKit_JustCuisineKit.bundle").path
        let buildPath = "/Volumes/CREATIVE 1/Programes lourds/JustCuisine/JustCuisine-app/JustCuisineKit/.build/arm64-apple-macosx/debug/JustCuisineKit_JustCuisineKit.bundle"

        let preferredBundle = Bundle(path: mainPath)

        guard let bundle = preferredBundle ?? Bundle(path: buildPath) else {
            // Users can write a function called fatalError themselves, we should be resilient against that.
            Swift.fatalError("could not load resource bundle: from \(mainPath) or \(buildPath)")
        }

        return bundle
    }()
}