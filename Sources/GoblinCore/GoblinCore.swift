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
        case .image: return ["Lovely picture. I'll keep it safe.", "A little color for my hideaway.", "Tucked away without a scratch."]
        case .video: return ["That's going backstage for a moment.", "A moving picture, safely stowed.", "I'll keep that tucked behind the notch."]
        case .audio: return ["A quiet place for that sound.", "Safely tucked away, note and all.", "I'll keep it out of sight for now."]
        case .document: return ["Filed safely behind the notch.", "Your paperwork is tucked away.", "I'll keep that page right here."]
        case .archive: return ["Securely tucked away, zipped and all.", "I'll keep that bundle safe.", "No unpacking needed; it's safely stowed."]
        case .code: return ["That code is safely under wraps.", "A little hideaway for your source.", "Tucked away; nothing lost."]
        case .app: return ["Apps stay right where they are."]
        case .folder: return ["Folders stay right where they are."]
        case .other: return ["Safely tucked away behind the notch.", "A mystery file, kept safe.", "Out of sight, but easy to restore."]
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

public struct StashedFileRecord: Equatable, Sendable {
    public let originalURL: URL
    public let trashedURL: URL
    public let filename: String

    public init(originalURL: URL, trashedURL: URL) {
        self.originalURL = originalURL
        self.trashedURL = trashedURL
        self.filename = originalURL.lastPathComponent
    }
}

/// Pure gate for showing the kobold: a file drag must be a fresh, real left-button drag.
public enum FileDragGate {
    public static func shouldShow(leftButtonHeld: Bool, pasteboardChangedSinceMouseDown: Bool,
                                  containsFileURLs: Bool, distance: Double, threshold: Double = 4) -> Bool {
        leftButtonHeld && pasteboardChangedSinceMouseDown && containsFileURLs && distance >= threshold
    }
}
