import Foundation
import UIKit

/// 网络服务：对接「文件保险箱」后端所有接口
@MainActor
final class APIService: ObservableObject {

    static let shared = APIService()

    @Published var files: [FileItem] = []
    @Published var shares: [ShareItem] = []
    @Published var stats: Stats?
    @Published var offlineMode = false
    @Published var lastError: String?

    private init() {
        // 启动时先加载本地缓存，保证离线也能看到文件
        if let cached = LocalStore.shared.loadMeta(FileItem.self) {
            files = cached
        }
    }

    // MARK: - URL 构造（统一带 sharecode）

    private func url(_ path: String, query: [String: String] = [:]) -> URL {
        var comps = URLComponents(string: Config.baseURL + path)!
        var items = [URLQueryItem(name: "sharecode", value: Config.shareCode)]
        items += query.map { URLQueryItem(name: $0.key, value: $0.value) }
        comps.queryItems = items
        return comps.url!
    }

    // MARK: - 文件列表

    /// 拉远端列表，失败则回退本地缓存并进入离线模式
    func loadFiles() async {
        do {
            let data = try await request(.get, url("/api/files"))
            let resp = try JSONDecoder().decode(FileListResponse.self, from: data)
            files = resp.files
            LocalStore.shared.saveMeta(resp.files)
            offlineMode = false
        } catch {
            offlineMode = true
            if files.isEmpty {
                files = LocalStore.shared.loadMeta(FileItem.self) ?? []
            }
            lastError = error.localizedDescription
        }
        await loadStats()
    }

    // MARK: - 统计

    func loadStats() async {
        do {
            let data = try await request(.get, url("/api/stats"))
            stats = try JSONDecoder().decode(Stats.self, from: data)
        } catch { /* 统计失败不影响主流程 */ }
    }

    // MARK: - 上传（二进制原样，不转码；同时写本地缓存）

    func upload(files fileURLs: [URL], progress: ((Double) -> Void)? = nil) async throws {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()

        for fileURL in fileURLs {
            let name = fileURL.lastPathComponent
            let data = try Data(contentsOf: fileURL)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"files\"; filename=\"\(name)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
            body.append(data)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: url("/api/upload"))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        do {
            let data = try await uploadRequest(req, progress: progress)
            let resp = try JSONDecoder().decode(UploadResponse.self, from: data)
            // 上传成功 → 把每个文件也存一份到本地缓存
            for (i, item) in resp.files.enumerated() {
                if i < fileURLs.count,
                   let localData = try? Data(contentsOf: fileURLs[i]) {
                    LocalStore.shared.saveLocal(fileID: item.id,
                                                originalName: item.originalName,
                                                data: localData)
                }
            }
            await loadFiles()
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }

    // MARK: - 读取文件数据（本地优先，离线可用）

    /// 返回文件二进制：优先本地缓存；没有则从服务器下载并缓存
    func fileData(for item: FileItem, forceRemote: Bool = false) async throws -> Data {
        if !forceRemote,
           let local = LocalStore.shared.readLocal(fileID: item.id, originalName: item.originalName) {
            return local
        }
        let data = try await request(.get, url("/api/download/\(item.id)"))
        LocalStore.shared.saveLocal(fileID: item.id, originalName: item.originalName, data: data)
        return data
    }

    // MARK: - 预览 URL（图片/视频等直接给 SwiftUI 加载）

    /// 返回可加载的 URL：本地缓存优先用 file://，否则用远端
    func previewURL(for item: FileItem) -> URL? {
        let local = LocalStore.shared.localURL(for: item.id, originalName: item.originalName)
        if FileManager.default.fileExists(atPath: local.path) {
            return local
        }
        return url("/api/preview/\(item.id)")
    }

    // MARK: - 重命名

    func rename(file: FileItem, to name: String) async throws {
        var req = URLRequest(url: url("/api/files/\(file.id)"))
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["name": name])
        _ = try await request(req)
        await loadFiles()
    }

    // MARK: - 删除

    func delete(file: FileItem) async throws {
        var req = URLRequest(url: url("/api/files/\(file.id)"))
        req.httpMethod = "DELETE"
        _ = try await request(req)
        LocalStore.shared.removeLocal(fileID: file.id, originalName: file.originalName)
        // 同步移除本地元数据
        let remaining = files.filter { $0.id != file.id }
        LocalStore.shared.saveMeta(remaining)
        await loadFiles()
    }

    // MARK: - 分享

    func loadShares() async {
        do {
            let data = try await request(.get, url("/api/shares"))
            let resp = try JSONDecoder().decode(ShareListResponse.self, from: data)
            shares = resp.shares
        } catch {
            lastError = error.localizedDescription
        }
    }

    func createShare(file: FileItem, expiresInHours: Int) async throws -> String {
        var req = URLRequest(url: url("/api/shares"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(CreateShareBody(fileId: file.id, expiresIn: expiresInHours))
        let data = try await request(req)
        let resp = try JSONDecoder().decode(ShareCreateResponse.self, from: data)
        await loadShares()
        return resp.url
    }

    func deleteShare(_ share: ShareItem) async throws {
        var req = URLRequest(url: url("/api/shares/\(share.id)"))
        req.httpMethod = "DELETE"
        _ = try await request(req)
        await loadShares()
        await loadStats()
    }

    // MARK: - 底层请求

    private enum Method: String { case get = "GET", post = "POST" }

    private func request(_ method: Method, _ url: URL) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = method.rawValue
        return try await request(req)
    }

    private func request(_ req: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = (try? JSONDecoder().decode(MessageResponse.self, from: data))?.error
            throw APIError.http(http.statusCode, msg)
        }
        return data
    }

    /// 带上传进度
    private func uploadRequest(_ req: URLRequest, progress: ((Double) -> Void)?) async throws -> Data {
        let data = try await withCheckedThrowingContinuation<Data, Error> { continuation in
            let task = URLSession.shared.uploadTask(with: req, from: req.httpBody) { data, response, error in
                if let error = error { continuation.resume(throwing: error); return }
                guard let http = response as? HTTPURLResponse else {
                    continuation.resume(throwing: APIError.invalidResponse); return
                }
                guard (200...299).contains(http.statusCode) else {
                    continuation.resume(throwing: APIError.http(http.statusCode, nil)); return
                }
                continuation.resume(returning: data ?? Data())
            }
            if let progress = progress {
                task.resume()
                // 进度通过 KVO 观察
                ObservationToken(task: task, handler: progress).start()
            } else {
                task.resume()
            }
        }
        return data
    }
}

// MARK: - 响应包装

private struct FileListResponse: Codable { let files: [FileItem] }
private struct CreateShareBody: Encodable { let fileId: String; let expiresIn: Int }
private struct ShareListResponse: Codable { let shares: [ShareItem] }

// MARK: - 错误 & 进度观察

enum APIError: LocalizedError {
    case invalidResponse
    case http(Int, String?)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "服务器响应异常"
        case .http(let code, let msg): return msg ?? "请求失败（HTTP \(code)）"
        }
    }
}

/// 用 KVO 观察 uploadTask 的进度
private final class ObservationToken: NSObject {
    private let task: URLSessionUploadTask
    private let handler: (Double) -> Void
    private var observation: NSKeyValueObservation?

    init(task: URLSessionUploadTask, handler: @escaping (Double) -> Void) {
        self.task = task
        self.handler = handler
    }

    func start() {
        observation = task.observe(\.countOfBytesSent) { [weak self] task, _ in
            let total = task.countOfBytesExpectedToSend
            guard total > 0 else { return }
            let pct = Double(task.countOfBytesSent) / Double(total)
            DispatchQueue.main.async { self?.handler(pct) }
        }
    }
}
