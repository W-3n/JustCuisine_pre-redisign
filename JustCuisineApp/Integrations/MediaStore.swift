import Foundation
import UIKit
import ImageIO
import UniformTypeIdentifiers
import JustCuisineKit

/// Stockage local des photos/vidéos de recette (référencées, jamais embarquées).
/// Les fichiers vivent dans le conteneur de l'app ; `MediaRef` ne garde que le
/// chemin relatif -> l'export JSON reste léger.
enum MediaStore {
    /// Cache mémoire des vignettes déjà décodées (clé = chemin + taille demandée).
    /// Évite de redécoder la même photo à chaque redessin de ligne (scroll,
    /// recherche, changement d'onglet…) — voir `image(for:maxPixelSize:)`.
    private static let imageCache = NSCache<NSString, UIImage>()

    private static var mediaDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine/Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    /// Copie une vidéo importée dans le conteneur et renvoie sa référence.
    static func importVideo(from source: URL) throws -> MediaRef {
        let id = UUID()
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let filename = "\(id.uuidString).\(ext)"
        let destination = mediaDirectory.appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return MediaRef(id: id, relativePath: "Media/\(filename)", kind: "video")
    }

    /// Écrit une photo (données choisies via le sélecteur privé) et renvoie sa
    /// référence. Réduite et réencodée en JPEG avant écriture : les photos issues
    /// du sélecteur peuvent peser plusieurs Mo en pleine résolution (12+ Mpx)
    /// alors qu'elles ne sont jamais affichées à plus de ~200 pt de haut dans
    /// l'app — inutile de garder l'original sur disque.
    static func importImage(data: Data, fileExtension: String = "jpg") throws -> MediaRef {
        let id = UUID()
        let filename = "\(id.uuidString).\(fileExtension)"
        let destination = mediaDirectory.appendingPathComponent(filename)
        let toWrite = downsampled(data, maxPixelSize: 1200) ?? data
        try toWrite.write(to: destination, options: .atomic)
        return MediaRef(id: id, relativePath: "Media/\(filename)", kind: "image")
    }

    /// Résout une référence vers une URL de fichier lisible, si elle existe.
    static func url(for ref: MediaRef) -> URL? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine", isDirectory: true)
        let url = base.appendingPathComponent(ref.relativePath)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func delete(_ ref: MediaRef) {
        if let url = url(for: ref) { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: - Décodage optimisé (vignettes)

    /// Charge une image déjà réduite à `maxPixelSize` (son plus grand côté), avec
    /// mise en cache mémoire. Demander directement une miniature à ImageIO évite
    /// de décoder l'image source en pleine résolution juste pour l'afficher dans
    /// une vignette de quelques dizaines de points — c'était une cause majeure de
    /// lenteur des listes contenant des photos (scroll saccadé, clavier lent à
    /// s'afficher pendant qu'une liste se redessine).
    static func image(for ref: MediaRef, maxPixelSize: CGFloat = 400) -> UIImage? {
        guard let url = url(for: ref) else { return nil }
        let cacheKey = "\(url.path)#\(Int(maxPixelSize))" as NSString
        if let cached = imageCache.object(forKey: cacheKey) { return cached }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage)
        imageCache.setObject(image, forKey: cacheKey)
        return image
    }

    /// Réduit et réencode des données image en JPEG. `nil` si le décodage échoue
    /// (l'appelant retombe alors sur les données d'origine).
    private static func downsampled(_ data: Data, maxPixelSize: CGFloat) -> Data? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else { return nil }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else { return nil }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cgImage, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }
}
