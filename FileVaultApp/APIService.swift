import Foundation
import UniformTypeIdentifiers

/// 本地文件库：文件只存在这台手机上，不联网。
/// 文件名仍叫 APIService.swift，避免改动工程文件。
@MainActor
final class FileStore: ObservableObject {

    static let shared = FileStore()

    @Published var files: [FileItem] = []

    var totalFiles: Int { files.count }
    var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }
    var totalSizeFormatted: String { LocalStore.formatBytes(totalSize) }

    private init() {
        files = LocalStore.shared.loadMeta(FileItem.self) ?? []
    }

    // MARK: - 列表

    func loadFiles() {
        files = LocalStore.shared.loadMeta(FileItem.self) ?? []
        // 磁盘上已不存在的文件自动清理，列表永远是对的
        let kept = files.filter { LocalStore.shared.hasLocal(fileID: $0.id, originalName: $0.originalName) }
        if kept.count != files.count {
            files = kept
            LocalStore.shared.saveMeta(files)
        }
    }

    func localURL(for file: FileItem) -> URL {
        LocalStore.shared.localURL(for: file.id, originalName: file.originalName)
    }

    func fileData(for file: FileItem) -> Data? {
        LocalStore.shared.readLocal(fileID: file.id, originalName: file.originalName)
    }

    // MARK: - 导入

    func importFiles(_ urls: [URL], progress: ((Double) -> Void)? = nil) async throws {
        var imported: [FileItem] = []
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        for (index, url) in urls.enumerated() {
            // 流式拷文件，不整文件读进内存（大文件也不占内存）
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let rawName = url.lastPathComponent
            let ext = (rawName as NSString).pathExtension.lowercased()
            let name = dedupedName(rawName, in: files + imported)
            let id = UUID().uuidString
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            let dest = LocalStore.shared.localURL(for: id, originalName: name)
            do {
                try FileManager.default.copyItem(at: url, to: dest)
            } catch {
                try? FileManager.default.removeItem(at: dest)
                throw error
            }
            let item = FileItem(
                id: id,
                originalName: name,
                storedName: ext.isEmpty ? id : "\(id).\(ext)",
                size: size,
                mimeType: FileTypeHelper.mimeType(forExtension: ext),
                uploadedAt: formatter.string(from: Date()),
                category: FileTypeHelper.category(forExtension: ext)
            )
            imported.append(item)
            progress?(Double(index + 1) / Double(urls.count))
        }
        files.append(contentsOf: imported)
        LocalStore.shared.saveMeta(files)
        loadFiles()
    }

    /// 同名时在扩展名前插入 " (2)"、" (3)"……
    private func dedupedName(_ name: String, in existing: [FileItem]) -> String {
        let taken = Set(existing.map { $0.originalName })
        guard taken.contains(name) else { return name }
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var n = 2
        while true {
            let candidate = ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"
            if !taken.contains(candidate) { return candidate }
            n += 1
        }
    }

    // MARK: - 删除 / 重命名 / 清空

    func delete(file: FileItem) async throws {
        LocalStore.shared.removeLocal(fileID: file.id, originalName: file.originalName)
        files.removeAll { $0.id == file.id }
        LocalStore.shared.saveMeta(files)
        loadFiles()
    }

    func rename(file: FileItem, to name: String) async throws {
        let oldURL = LocalStore.shared.localURL(for: file.id, originalName: file.originalName)
        let newExt = (name as NSString).pathExtension
        let newStoredName = newExt.isEmpty ? file.id : "\(file.id).\(newExt)"
        let newURL = LocalStore.shared.localURL(for: file.id, originalName: name)
        if oldURL != newURL {
            // 扩展名变了，把磁盘上的二进制文件移到新路径
            try? FileManager.default.moveItem(at: oldURL, to: newURL)
        }
        let renamed = FileItem(
            id: file.id, originalName: name, storedName: newStoredName,
            size: file.size, mimeType: file.mimeType,
            uploadedAt: file.uploadedAt, category: file.category
        )
        if let i = files.firstIndex(where: { $0.id == file.id }) {
            files[i] = renamed
        }
        LocalStore.shared.saveMeta(files)
        loadFiles()
    }

    func clearAll() {
        LocalStore.shared.clearAll()
        files = []
    }
}
