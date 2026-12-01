import Foundation

/// 本地文件存储层（本地版的主存储，没有服务器）
/// 文件元数据与二进制文件都存一份到 App 沙盒 Documents 目录。
/// 以前缓存过的本地文件（同一目录 + 同一元数据文件）会原样保留。
final class LocalStore {

    static let shared = LocalStore()

    private let fm = FileManager.default
    /// 二进制文件缓存目录
    private let filesDir: URL
    /// 元数据缓存文件
    private let metaURL: URL

    private init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        filesDir = docs.appendingPathComponent("CachedFiles", isDirectory: true)
        metaURL = docs.appendingPathComponent("files_meta.json")
        if !fm.fileExists(atPath: filesDir.path) {
            try? fm.createDirectory(at: filesDir, withIntermediateDirectories: true)
        }
    }

    // MARK: - 文件二进制缓存

    /// 某个文件在本地的缓存路径（用 id 作文件名，保留原始扩展名）
    func localURL(for fileID: String, originalName: String) -> URL {
        let ext = (originalName as NSString).pathExtension
        let name = ext.isEmpty ? fileID : "\(fileID).\(ext)"
        return filesDir.appendingPathComponent(name)
    }

    /// 本地是否已有该文件的缓存
    func hasLocal(fileID: String, originalName: String) -> Bool {
        fm.fileExists(atPath: localURL(for: fileID, originalName: originalName).path)
    }

    /// 把数据写入本地缓存
    @discardableResult
    func saveLocal(fileID: String, originalName: String, data: Data) -> URL? {
        let url = localURL(for: fileID, originalName: originalName)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            print("本地缓存写入失败: \(error)")
            return nil
        }
    }

    /// 读取本地缓存的数据
    func readLocal(fileID: String, originalName: String) -> Data? {
        let url = localURL(for: fileID, originalName: originalName)
        return try? Data(contentsOf: url)
    }

    /// 删除某个文件的本地缓存
    func removeLocal(fileID: String, originalName: String) {
        let url = localURL(for: fileID, originalName: originalName)
        if fm.fileExists(atPath: url.path) {
            try? fm.removeItem(at: url)
        }
    }

    // MARK: - 元数据缓存（文件列表）

    /// 缓存文件列表元数据（Codable 数组）
    func saveMeta<T: Encodable>(_ files: [T]) {
        do {
            let data = try JSONEncoder().encode(files)
            try data.write(to: metaURL, options: .atomic)
        } catch {
            print("元数据缓存失败: \(error)")
        }
    }

    /// 读取缓存的文件列表元数据
    func loadMeta<T: Decodable>(_ type: T.Type) -> [T]? {
        guard fm.fileExists(atPath: metaURL.path),
              let data = try? Data(contentsOf: metaURL) else { return nil }
        return try? JSONDecoder().decode([T].self, from: data)
    }

    // MARK: - 缓存管理

    /// 本地缓存总占用字节数
    func cacheSize() -> Int64 {
        guard let enumerator = fm.enumerator(at: filesDir,
                                             includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
            total += Int64(size ?? 0)
        }
        return total
    }

    /// 已缓存文件数量
    func cachedCount() -> Int {
        guard let enumerator = fm.enumerator(at: filesDir, includingPropertiesForKeys: nil) else { return 0 }
        return enumerator.allObjects.count
    }

    /// 清空所有本地缓存
    func clearAll() {
        guard let enumerator = fm.enumerator(at: filesDir, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in enumerator {
            try? fm.removeItem(at: url)
        }
        try? fm.removeItem(at: metaURL)
    }

    /// 格式化字节数
    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var i = 0
        while value >= 1024 && i < units.count - 1 {
            value /= 1024
            i += 1
        }
        return String(format: "%.1f %@", value, units[i])
    }
}
