import Foundation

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

/// 分享记录
struct ShareItem: Codable, Identifiable, Hashable {
    let id: String
    let fileId: String
    let token: String
    let createdAt: String
    let expiresAt: String?
    let accessCount: Int
    let fileName: String
    let fileSize: Int64
    let expired: Bool
    let url: String?

    var shareURL: String {
        if let u = url, !u.isEmpty { return u }
        return "\(Config.baseURL)/s/\(token)?sharecode=\(Config.shareCode)"
    }

    var formattedSize: String { LocalStore.formatBytes(fileSize) }
}

/// 存储统计
struct Stats: Codable {
    let totalFiles: Int
    let totalSize: Int64
    let totalSizeFormatted: String
    let activeShares: Int
    let byCategory: [String: Int]
}

/// 创建分享的返回
struct ShareCreateResponse: Codable {
    let success: Bool
    let share: ShareItem
    let url: String
}

/// 上传的返回
struct UploadResponse: Codable {
    let success: Bool
    let files: [FileItem]
}

/// 通用消息返回
struct MessageResponse: Codable {
    let success: Bool?
    let error: String?
}
