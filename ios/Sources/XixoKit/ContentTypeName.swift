import Foundation

public enum ContentTypeName {
    static let known: [String: String] = [
        "application/pdf": "PDF",
        "application/msword": "Word document",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document": "Word document",
        "application/vnd.ms-excel": "Excel spreadsheet",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet": "Excel spreadsheet",
        "application/vnd.ms-powerpoint": "PowerPoint deck",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation": "PowerPoint deck",
        "application/vnd.oasis.opendocument.text": "OpenDocument text",
        "application/vnd.oasis.opendocument.spreadsheet": "OpenDocument spreadsheet",
        "application/vnd.oasis.opendocument.presentation": "OpenDocument presentation",
        "application/vnd.apple.pages": "Pages document",
        "application/vnd.apple.numbers": "Numbers spreadsheet",
        "application/vnd.apple.keynote": "Keynote deck",
        "application/epub+zip": "EPUB book",
        "application/zip": "ZIP archive",
        "application/x-tar": "TAR archive",
        "application/gzip": "Gzip archive",
        "application/x-7z-compressed": "7-Zip archive",
        "application/json": "JSON",
        "application/xml": "XML",
        "application/rtf": "Rich text",
        "application/octet-stream": "Binary file",
        "text/plain": "Plain text",
        "text/markdown": "Markdown",
        "text/html": "Web page",
        "text/csv": "CSV table",
        "text/rtf": "Rich text",
        "text/vcard": "Contact card",
        "text/calendar": "Calendar event",
        "message/rfc822": "Email",
        "image/jpeg": "JPEG photo",
        "image/png": "PNG image",
        "image/gif": "GIF",
        "image/heic": "HEIC photo",
        "image/heif": "HEIF photo",
        "image/webp": "WebP image",
        "image/svg+xml": "SVG drawing",
        "image/tiff": "TIFF image",
        "image/bmp": "Bitmap image",
        "video/quicktime": "QuickTime video",
        "video/mp4": "MP4 video",
        "video/x-matroska": "MKV video",
        "video/webm": "WebM video",
        "audio/mpeg": "MP3 audio",
        "audio/ogg": "OGG audio",
        "audio/wav": "WAV audio",
        "audio/x-wav": "WAV audio",
        "audio/mp4": "M4A audio",
        "audio/x-m4a": "M4A audio",
        "audio/aac": "AAC audio",
        "audio/flac": "FLAC audio",
    ]

    public static func named(_ mime: String) -> String {
        let lowered = mime.lowercased()
        if let known = known[lowered] { return known }

        let parts = lowered.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return mime }

        var subtype = parts[1]
        if let plus = subtype.firstIndex(of: "+") { subtype = String(subtype[..<plus]) }
        for prefix in ["vnd.", "x-"] where subtype.hasPrefix(prefix) { subtype = String(subtype.dropFirst(prefix.count)) }
        let word = subtype.split(whereSeparator: { $0 == "." || $0 == "-" }).last.map(String.init) ?? subtype

        let family = switch parts[0] {
        case "image": "image"
        case "video": "video"
        case "audio": "audio"
        case "text": "text"
        case "font": "font"
        default: "file"
        }

        return word.uppercased() + " " + family
    }
}
