import Foundation

public enum FileCategory: String, CaseIterable, Sendable {
    case image, video, audio, document, archive, code, app, folder, other

    public static func classify(filename: String) -> FileCategory {
        let ext = URL(fileURLWithPath: filename).pathExtension.lowercased()
        let groups: [FileCategory: Set<String>] = [
            .image: ["png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tif", "tiff", "bmp", "svg", "ico", "raw", "psd", "ai"],
            .video: ["mp4", "mov", "m4v", "mkv", "avi", "webm", "mpeg", "mpg", "wmv"],
            .audio: ["mp3", "m4a", "wav", "aiff", "flac", "aac", "ogg", "opus", "mid", "midi"],
            .document: ["pdf", "doc", "docx", "txt", "rtf", "md", "pages", "odt", "xls", "xlsx", "csv", "ppt", "pptx", "key", "numbers"],
            .archive: ["zip", "gz", "tar", "bz2", "xz", "7z", "rar", "dmg", "iso"],
            .code: ["swift", "py", "js", "ts", "jsx", "tsx", "html", "css", "json", "xml", "yml", "yaml", "sh", "c", "h", "cpp", "java", "go", "rs"]
        ]
        return groups.first(where: { $0.value.contains(ext) })?.key ?? .other
    }

    public func quips(filename: String) -> [String] {
        switch self {
        case .image: return ["A snack with excellent pixels.", "I give it 10/10 eyes.", "Finally, art I can digest."]
        case .video: return ["I watched the whole thing. Delicious.", "The plot was thin; the file was not.", "Nom nom, moving pictures."]
        case .audio: return ["That hit the right note. In my stomach.", "I ate the beat.", "Silence never tasted so good."]
        case .document: return ["I filed that under lunch.", "Your paperwork is now stomachwork.", "Consider this document… digested."]
        case .archive: return ["Compressed calories!", "I unpacked it directly into my belly.", "No need to extract; I did."]
        case .code: return ["It compiled into a burp.", "Syntax error: file missing (tasty).", "I ate your homework. You're welcome."]
        case .app: return ["Apps are too powerful to snack on."]
        case .folder: return ["Folders are too lumpy to eat."]
        case .other: return ["Mystery flavor!", "I have no idea what that was. More!", "A weird little treat."]
        }
    }
}

public enum RestoreName {
    /// Returns the original URL if available, otherwise "name 2.ext", "name 3.ext", etc.
    public static func availableURL(original: URL, exists: (URL) -> Bool) -> URL {
        guard exists(original) else { return original }
        let parent = original.deletingLastPathComponent()
        let ext = original.pathExtension
        let stem = ext.isEmpty ? original.lastPathComponent : original.deletingPathExtension().lastPathComponent
        var index = 2
        while true {
            let candidateName = ext.isEmpty ? "\(stem) \(index)" : "\(stem) \(index).\(ext)"
            let candidate = parent.appendingPathComponent(candidateName, isDirectory: false)
            if !exists(candidate) { return candidate }
            index += 1
        }
    }
}

public struct EatenRecord: Equatable, Sendable {
    public let originalURL: URL
    public let trashedURL: URL
    public let filename: String

    public init(originalURL: URL, trashedURL: URL) {
        self.originalURL = originalURL
        self.trashedURL = trashedURL
        self.filename = originalURL.lastPathComponent
    }
}
