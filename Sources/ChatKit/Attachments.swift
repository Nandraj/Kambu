import AppKit
import PDFKit
import UniformTypeIdentifiers

public enum AttachmentLoader {
    public static let maxFileBytes = 20 * 1024 * 1024
    public static let maxTextCharacters = 400_000
    static let maxImageSide: CGFloat = 2048

    public static func load(_ url: URL) throws -> Attachment {
        let name = url.lastPathComponent
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
        if values.isDirectory == true { throw APIError("\(name): folders can't be attached.") }
        if (values.fileSize ?? 0) > maxFileBytes { throw APIError("\(name) is larger than 20 MB.") }

        let type = UTType(filenameExtension: url.pathExtension)
        let data = try Data(contentsOf: url)

        if type?.conforms(to: .image) == true, type?.conforms(to: .svg) != true {
            return try image(data, name: name)
        }
        if type?.conforms(to: .pdf) == true {
            guard let text = PDFDocument(data: data)?.string, !text.isEmpty else {
                throw APIError("\(name): no text found in this PDF (scanned pages aren't supported).")
            }
            return try textAttachment(text, name: name)
        }
        if ["doc", "docx", "rtf", "odt"].contains(url.pathExtension.lowercased()) {
            let text = try NSAttributedString(url: url, options: [:], documentAttributes: nil).string
            return try textAttachment(text, name: name)
        }
        guard let text = String(data: data, encoding: .utf8), !text.contains("\0") else {
            throw APIError("\(name): unsupported file type. Use images, PDF, Word, RTF or text files.")
        }
        return try textAttachment(text, name: name)
    }

    static func textAttachment(_ text: String, name: String) throws -> Attachment {
        if text.count > maxTextCharacters { throw APIError("\(name) has too much text to send.") }
        return Attachment(name: name, kind: .text, text: text)
    }

    /// Downscales large images and re-encodes to PNG or JPEG, which every vision API accepts.
    public static func image(_ data: Data, name: String) throws -> Attachment {
        guard let source = NSBitmapImageRep(data: data) else { throw APIError("\(name): unreadable image.") }
        let width = CGFloat(source.pixelsWide), height = CGFloat(source.pixelsHigh)
        let scale = min(1, maxImageSide / max(width, height))

        let small = data.count < 3 * 1024 * 1024
        if scale == 1, small, data.starts(with: [0x89, 0x50, 0x4E, 0x47]) {
            return Attachment(name: name, kind: .image, data: data, mime: "image/png")
        }
        if scale == 1, small, data.starts(with: [0xFF, 0xD8, 0xFF]) {
            return Attachment(name: name, kind: .image, data: data, mime: "image/jpeg")
        }

        let size = NSSize(width: (width * scale).rounded(), height: (height * scale).rounded())
        guard let target = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { throw APIError("\(name): could not resize image.") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: target)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        source.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver,
                    fraction: 1, respectFlipped: false, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        guard let jpeg = target.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else {
            throw APIError("\(name): could not encode image.")
        }
        return Attachment(name: name, kind: .image, data: jpeg, mime: "image/jpeg")
    }
}
