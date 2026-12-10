import Foundation
import ImageIO
import UniformTypeIdentifiers

enum OutputFormat: String, CaseIterable, Identifiable {
    case png, jpeg, heic, tiff

    var id: String { rawValue }
    var label: String { rawValue.uppercased() }
    var fileExtension: String { self == .jpeg ? "jpg" : rawValue }
    var isLossy: Bool { self == .jpeg || self == .heic }
    var type: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        case .tiff: return .tiff
        }
    }
}

enum ConversionError: LocalizedError {
    case unsupported, unreadable, writeFailed

    var errorDescription: String? {
        switch self {
        case .unsupported: return "Not a supported image"
        case .unreadable: return "Could not read image"
        case .writeFailed: return "Could not write image"
        }
    }
}

enum Converter {
    /// The image type, detected from the file's contents. Nil if it isn't a readable image.
    static func detect(_ url: URL) -> UTType? {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let identifier = CGImageSourceGetType(source) as String?,
            let type = UTType(identifier), type.conforms(to: .image)
        else { return nil }
        return type
    }

    /// Creates a new timestamped folder inside `base`, never reusing an existing one.
    static func makeBatchFolder(in base: URL, date: Date = Date()) throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let stamp = formatter.string(from: date)

        let fm = FileManager.default
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        var folder = base.appendingPathComponent(stamp, isDirectory: true)
        var n = 2
        while fm.fileExists(atPath: folder.path) {
            folder = base.appendingPathComponent("\(stamp)-\(n)", isDirectory: true)
            n += 1
        }
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    /// Writes `source` into `folder` in the given format and returns the new file's URL.
    /// `quality` (0...1) only applies to lossy formats.
    @discardableResult
    static func convert(_ source: URL, into folder: URL, as format: OutputFormat,
                        quality: Double = 0.9) throws -> URL {
        guard detect(source) != nil else { throw ConversionError.unsupported }
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil) else {
            throw ConversionError.unreadable
        }
        let index = CGImageSourceGetPrimaryImageIndex(imageSource)
        guard
            let props = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil) as? [CFString: Any],
            let width = props[kCGImagePropertyPixelWidth] as? Int,
            let height = props[kCGImagePropertyPixelHeight] as? Int
        else { throw ConversionError.unreadable }

        // A full-size "thumbnail" is the simplest way to have ImageIO apply the
        // camera's rotation to the pixels, so portrait photos stay upright.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(imageSource, index, options as CFDictionary) else {
            throw ConversionError.unreadable
        }

        let output = unusedURL(for: source.deletingPathExtension().lastPathComponent,
                               extension: format.fileExtension, in: folder)
        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL, format.type.identifier as CFString, 1, nil
        ) else { throw ConversionError.writeFailed }
        let final = format == .jpeg ? try flattened(image) : image
        let settings: [CFString: Any] = format.isLossy
            ? [kCGImageDestinationLossyCompressionQuality: quality] : [:]
        CGImageDestinationAddImage(destination, final, settings as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.writeFailed
        }
        return output
    }

    /// JPEG has no transparency, so put the image on white instead of getting black.
    private static func flattened(_ image: CGImage) throws -> CGImage {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return image
        default: break
        }
        let original = image.colorSpace
        let space = original?.model == .rgb ? original! : CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw ConversionError.writeFailed }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)
        guard let result = context.makeImage() else { throw ConversionError.writeFailed }
        return result
    }

    private static func unusedURL(for name: String, extension ext: String, in folder: URL) -> URL {
        var url = folder.appendingPathComponent("\(name).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(name)-\(n).\(ext)")
            n += 1
        }
        return url
    }
}
