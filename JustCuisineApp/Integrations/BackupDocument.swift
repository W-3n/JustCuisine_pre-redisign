import SwiftUI
import UniformTypeIdentifiers
import JustCuisineKit

/// Document JSON pour l'import/export via l'app Fichiers (CdC §F, migration
/// d'appareil). Encapsule un `ExportBundle` sérialisé.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    var bundle: ExportBundle? { AppJSON.decode(ExportBundle.self, from: data) }

    static func from(_ bundle: ExportBundle) -> BackupDocument {
        let data = (try? AppJSON.prettyEncoder.encode(bundle)) ?? Data()
        return BackupDocument(data: data)
    }
}
