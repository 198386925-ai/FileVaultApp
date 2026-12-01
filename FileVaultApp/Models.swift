import Foundation
import UniformTypeIdentifiers

/// 文件元数据
struct FileItem: Codable, Identifiable, Hashable {
    let id: String
    let originalName: String
    let storedName: String
    let size: Int64
    let mimeType: String
    let uploadedAt: String
    let category: String

    var displayName: String { originalName }
    var formattedSize: String { LocalStore.formatBytes(size) }

    /// 上传时间（相对描述）
    var relativeDate: String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = f.date(from: uploadedAt) else { return uploadedAt }
        let diff = Date().timeIntervalSince(date)
        if diff < 60 { return "刚刚" }
        if diff < 3600 { return "\(Int(diff/60)) 分钟前" }
        if diff < 86400 { return "\(Int(diff/3600)) 小时前" }
        if diff < 604800 { return "\(Int(diff/86400)) 天前" }
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd"
        return df.string(from: date)
    }

    /// 导入时间（用于排序；解析失败时排最后）
    var uploadDate: Date {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: uploadedAt) ?? .distantPast
    }

    var iconName: String {
        switch category {
        case "image": return "photo"
        case "video": return "video"
        case "audio": return "music.note"
        case "document": return "doc.text"
        case "archive": return "archivebox"
        case "app": return "app.badge"
        default: return "doc"
        }
    }

    var categoryLabel: String {
        switch category {
        case "image": return "图片"
        case "video": return "视频"
        case "audio": return "音频"
        case "document": return "文档"
        case "archive": return "压缩包"
        case "app": return "应用"
        default: return "其他"
        }
    }

    /// 是否可在线预览
    var canPreview: Bool {
        ["image", "video", "audio"].contains(category) || mimeType == "application/pdf"
    }
}

/// 根据文件扩展名推断分类与 MIME 类型（本地版：服务器以前负责分类，现在 App 自己算）
enum FileTypeHelper {
    static func category(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg", "png", "gif", "heic", "heif", "webp", "bmp", "tif", "tiff", "svg":
            return "image"
        case "mp4", "mov", "m4v", "mkv", "avi", "webm":
            return "video"
        case "mp3", "m4a", "wav", "flac", "aac", "ogg", "opus":
            return "audio"
        case "pdf", "doc", "docx", "txt", "md", "rtf", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "csv":
            return "document"
        case "zip", "rar", "7z", "tar", "gz", "bz2":
            return "archive"
        case "ipa", "apk":
            return "app"
        default:
            return "other"
        }
    }

    static func mimeType(forExtension ext: String) -> String {
        UTType(filenameExtension: ext.lowercased())?.preferredMIMEType ?? "application/octet-stream"
    }
}
