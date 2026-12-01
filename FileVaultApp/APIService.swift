import Foundation
import CryptoKit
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
        // 导入后自动上传到百度网盘（不阻塞导入，失败只提示一次）
        if BaiduService.shared.isBound && BaiduService.shared.autoUpload {
            let batch: [(URL, String)] = imported.map {
                (LocalStore.shared.localURL(for: $0.id, originalName: $0.originalName), $0.originalName)
            }
            Task.detached {
                var failed: [String] = []
                for (url, name) in batch {
                    do {
                        try await BaiduService.shared.uploadFile(localURL: url, filename: name)
                    } catch {
                        failed.append(name)
                    }
                }
                if !failed.isEmpty {
                    NotificationCenter.default.post(name: .baiduBatchUploadFailed, object: failed)
                }
            }
        }
    }

    /// 把已下载到临时文件的数据存为本地文件（流式拷，不占内存；同名自动加 " (2)"），返回新建的 FileItem
    func addLocalFile(from tempURL: URL, name: String) -> FileItem {
        let ext = (name as NSString).pathExtension.lowercased()
        let deduped = dedupedName(name, in: files)
        let id = UUID().uuidString
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let size = (try? FileManager.default.attributesOfItem(atPath: tempURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        let dest = LocalStore.shared.localURL(for: id, originalName: deduped)
        try? FileManager.default.copyItem(at: tempURL, to: dest)
        let item = FileItem(
            id: id,
            originalName: deduped,
            storedName: ext.isEmpty ? id : "\(id).\(ext)",
            size: size,
            mimeType: FileTypeHelper.mimeType(forExtension: ext),
            uploadedAt: formatter.string(from: Date()),
            category: FileTypeHelper.category(forExtension: ext)
        )
        files.append(item)
        LocalStore.shared.saveMeta(files)
        loadFiles()
        return item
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

// MARK: - 百度网盘

extension Notification.Name {
    /// 批量上传到百度网盘失败（object 为 [String] 失败文件名）
    static let baiduBatchUploadFailed = Notification.Name("baiduBatchUploadFailed")
}

enum BaiduError: LocalizedError {
    case message(String)
    case invalidURL
    case tokenExpired
    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        case .invalidURL: return "无效的请求地址"
        case .tokenExpired: return "百度登录已过期，请重新授权"
        }
    }
}

/// 网盘里的一个文件（/apps/FileVault/ 下）
struct BaiduFileItem: Identifiable {
    let fs_id: Int64
    let filename: String
    let size: Int64
    let mtime: Date
    var id: Int64 { fs_id }

    var formattedSize: String { LocalStore.formatBytes(size) }
    var formattedDate: String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df.string(from: mtime)
    }
}

/// 百度网盘：第三方应用只能进自己的文件夹 /apps/FileVault/，看不到用户网盘里的其他文件。
/// AppKey/Secret 由用户在设置页填写，只存本机，不写进源码。
final class BaiduService: @unchecked Sendable {
    static let shared = BaiduService()
    private init() {}

    private let remoteDir = "/apps/FileVault"
    private let chunkSize = 4 * 1024 * 1024

    // MARK: - 本机存储（UserDefaults）

    var appKey: String {
        get { UserDefaults.standard.string(forKey: "baidu.appKey") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "baidu.appKey") }
    }
    var appSecret: String {
        get { UserDefaults.standard.string(forKey: "baidu.appSecret") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "baidu.appSecret") }
    }
    private var accessToken: String {
        get { UserDefaults.standard.string(forKey: "baidu.accessToken") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "baidu.accessToken") }
    }
    private var refreshToken: String {
        get { UserDefaults.standard.string(forKey: "baidu.refreshToken") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "baidu.refreshToken") }
    }
    private var tokenExpiry: Date? {
        get { UserDefaults.standard.object(forKey: "baidu.tokenExpiry") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "baidu.tokenExpiry") }
    }
    var boundName: String {
        get { UserDefaults.standard.string(forKey: "baidu.boundName") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "baidu.boundName") }
    }
    var autoUpload: Bool {
        get { UserDefaults.standard.bool(forKey: "baidu.autoUpload") }
        set { UserDefaults.standard.set(newValue, forKey: "baidu.autoUpload") }
    }

    var isBound: Bool { !accessToken.isEmpty }

    func unbind() {
        accessToken = ""
        refreshToken = ""
        tokenExpiry = nil
        boundName = ""
    }

    // MARK: - 授权

    func authorizeURL(appKey: String) -> URL? {
        var comps = URLComponents(string: "https://openapi.baidu.com/oauth/2.0/authorize")
        comps?.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: appKey),
            URLQueryItem(name: "redirect_uri", value: "oob"),
            URLQueryItem(name: "scope", value: "basic,netdisk"),
        ]
        return comps?.url
    }

    private struct BaiduTokenResp: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Int
    }
    private struct BaiduTokenErrorResp: Decodable {
        let error: String?
        let error_description: String?
    }

    private func postToken(params: [String: String]) async throws -> BaiduTokenResp {
        guard let url = URL(string: "https://openapi.baidu.com/oauth/2.0/token") else {
            throw BaiduError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = params.map { "\($0.key)=\($0.value.formEncoded)" }.joined(separator: "&")
        req.httpBody = body.data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let err = try? JSONDecoder().decode(BaiduTokenErrorResp.self, from: data)
            throw BaiduError.message(err?.error_description ?? err?.error ?? "授权失败（HTTP \(http.statusCode)）")
        }
        return try JSONDecoder().decode(BaiduTokenResp.self, from: data)
    }

    /// 用 oob 授权码换 token，成功后拉取账号名
    func exchangeCode(_ code: String) async throws {
        let token = try await postToken(params: [
            "grant_type": "authorization_code",
            "code": code,
            "client_id": appKey,
            "client_secret": appSecret,
            "redirect_uri": "oob",
        ])
        accessToken = token.access_token
        if let rt = token.refresh_token, !rt.isEmpty { refreshToken = rt }
        tokenExpiry = Date().addingTimeInterval(TimeInterval(token.expires_in))
        boundName = try await userInfo()
    }

    func refreshAccessToken() async throws {
        let token = try await postToken(params: [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": appKey,
            "client_secret": appSecret,
        ])
        accessToken = token.access_token
        if let rt = token.refresh_token, !rt.isEmpty { refreshToken = rt }
        tokenExpiry = Date().addingTimeInterval(TimeInterval(token.expires_in))
    }

    private func validAccessToken() async throws -> String {
        guard !accessToken.isEmpty else { throw BaiduError.message("未绑定百度网盘") }
        if let expiry = tokenExpiry, Date() >= expiry {
            try await refreshAccessToken()
        }
        guard !accessToken.isEmpty else { throw BaiduError.message("未绑定百度网盘") }
        return accessToken
    }

    private struct BaiduUInfoResp: Decodable {
        let errno: Int
        let baidu_name: String?
        let netdisk_name: String?
    }

    func userInfo() async throws -> String {
        let token = try await validAccessToken()
        var comps = URLComponents(string: "https://pan.baidu.com/rest/2.0/xpan/nas")
        comps?.queryItems = [
            URLQueryItem(name: "method", value: "uinfo"),
            URLQueryItem(name: "access_token", value: token),
        ]
        guard let url = comps?.url else { throw BaiduError.invalidURL }
        let (data, _) = try await URLSession.shared.data(from: url)
        let info = try JSONDecoder().decode(BaiduUInfoResp.self, from: data)
        if info.errno == 111 { throw BaiduError.tokenExpired }
        guard info.errno == 0 else { throw BaiduError.message("获取账号失败（errno \(info.errno)）") }
        return info.baidu_name ?? info.netdisk_name ?? "百度用户"
    }

    // MARK: - 上传

    /// token 过期（errno 111）时刷新一次再重试
    private func performWithTokenRefresh<T>(_ work: (String) async throws -> T) async throws -> T {
        let token = try await validAccessToken()
        do {
            return try await work(token)
        } catch BaiduError.tokenExpired {
            try await refreshAccessToken()
            return try await work(accessToken)
        }
    }

    /// 上传一个本地文件到 /apps/FileVault/<filename>（预上传 → 分片上传 → 创建文件）
    func uploadFile(localURL: URL, filename: String) async throws {
        let remotePath = "\(remoteDir)/\(filename)"
        let size = fileSize(of: localURL)
        let blockList = try chunkMD5s(of: localURL, size: size)
        let blockListJSON = jsonString(blockList)
        try await performWithTokenRefresh { token in
            // 预上传；返回 nil 表示秒传成功，文件已在网盘
            guard let uploadID = try await precreate(path: remotePath, size: size, blockListJSON: blockListJSON, token: token) else {
                return
            }
            for (i, md5) in blockList.enumerated() {
                let chunk = try chunkData(of: localURL, index: i, size: size)
                try await uploadChunk(path: remotePath, uploadID: uploadID, partseq: i, data: chunk, md5: md5, token: token)
            }
            try await createFile(path: remotePath, size: size, uploadID: uploadID, blockListJSON: blockListJSON, token: token)
        }
    }

    private struct PrecreateResp: Decodable {
        let errno: Int
        let uploadid: String?
        let return_type: Int?
    }

    /// 预上传；返回 uploadid，秒传时返回 nil
    private func precreate(path: String, size: Int64, blockListJSON: String, token: String) async throws -> String? {
        var comps = URLComponents(string: "https://pan.baidu.com/rest/2.0/xpan/file")
        comps?.queryItems = [
            URLQueryItem(name: "method", value: "precreate"),
            URLQueryItem(name: "access_token", value: token),
        ]
        guard let url = comps?.url else { throw BaiduError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "path=\(path.formEncoded)&size=\(size)&isdir=0&autoinit=1&rtype=1&block_list=\(blockListJSON.formEncoded)"
        req.httpBody = body.data(using: .utf8)
        let (data, _) = try await URLSession.shared.data(for: req)
        let resp = try JSONDecoder().decode(PrecreateResp.self, from: data)
        if resp.errno == 111 { throw BaiduError.tokenExpired }
        guard resp.errno == 0 else {
            throw BaiduError.message("预上传失败（errno \(resp.errno)）")
        }
        if resp.return_type == 2 { return nil }
        guard let uploadid = resp.uploadid else {
            throw BaiduError.message("预上传失败（无 uploadid）")
        }
        return uploadid
    }

    private struct UploadChunkResp: Decodable {
        let md5: String?
        let errno: Int?
        let error_code: Int?
        let error_msg: String?
    }

    /// 上传一个 4MB 分片（multipart/form-data，字段名 file）
    private func uploadChunk(path: String, uploadID: String, partseq: Int, data: Data, md5: String, token: String) async throws {
        var comps = URLComponents(string: "https://d.pcs.baidu.com/rest/2.0/pcs/superfile2")
        comps?.queryItems = [
            URLQueryItem(name: "method", value: "upload"),
            URLQueryItem(name: "access_token", value: token),
            URLQueryItem(name: "partseq", value: "\(partseq)"),
            URLQueryItem(name: "path", value: path),
            URLQueryItem(name: "uploadid", value: uploadID),
            URLQueryItem(name: "type", value: "tmpfile"),
        ]
        guard let url = comps?.url else { throw BaiduError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        let boundary = "FileVault-\(UUID().uuidString)"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let safeName = (path as NSString).lastPathComponent.replacingOccurrences(of: "\"", with: "_")
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        req.httpBody = body
        let (respData, _) = try await URLSession.shared.data(for: req)
        let resp = try JSONDecoder().decode(UploadChunkResp.self, from: respData)
        if resp.errno == 111 || resp.error_code == 111 { throw BaiduError.tokenExpired }
        if let code = resp.error_code, code != 0 {
            throw BaiduError.message("上传分片失败（\(resp.error_msg ?? "error \(code)")）")
        }
        guard let got = resp.md5, got.lowercased() == md5.lowercased() else {
            throw BaiduError.message("分片校验失败")
        }
    }

    private struct CreateResp: Decodable {
        let errno: Int
        let fs_id: Int64?
    }

    /// 创建文件（合并分片）；返回即成功
    private func createFile(path: String, size: Int64, uploadID: String, blockListJSON: String, token: String) async throws {
        var comps = URLComponents(string: "https://pan.baidu.com/rest/2.0/xpan/file")
        comps?.queryItems = [
            URLQueryItem(name: "method", value: "create"),
            URLQueryItem(name: "access_token", value: token),
        ]
        guard let url = comps?.url else { throw BaiduError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "path=\(path.formEncoded)&size=\(size)&isdir=0&uploadid=\(uploadID.formEncoded)&block_list=\(blockListJSON.formEncoded)&rtype=1"
        req.httpBody = body.data(using: .utf8)
        let (data, _) = try await URLSession.shared.data(for: req)
        let resp = try JSONDecoder().decode(CreateResp.self, from: data)
        if resp.errno == 111 { throw BaiduError.tokenExpired }
        guard resp.errno == 0, resp.fs_id != nil else {
            throw BaiduError.message("创建文件失败（errno \(resp.errno)）")
        }
    }

    // MARK: - 网盘文件列表 / 下载 / 删除

    private struct BaiduListResp: Decodable {
        let errno: Int
        let list: [BaiduListEntry]?
        struct BaiduListEntry: Decodable {
            let fs_id: Int64
            let server_filename: String
            let size: Int64?
            let server_mtime: Int
            let isdir: Int
        }
    }

    /// 列出 /apps/FileVault/ 里的文件（最新在前；不含子文件夹）
    func listFiles() async throws -> [BaiduFileItem] {
        try await performWithTokenRefresh { token in
            var comps = URLComponents(string: "https://pan.baidu.com/rest/2.0/xpan/file")
            comps?.queryItems = [
                URLQueryItem(name: "method", value: "list"),
                URLQueryItem(name: "access_token", value: token),
                URLQueryItem(name: "dir", value: remoteDir),
                URLQueryItem(name: "order", value: "time"),
                URLQueryItem(name: "desc", value: "1"),
                URLQueryItem(name: "limit", value: "100"),
            ]
            guard let url = comps?.url else { throw BaiduError.invalidURL }
            let (data, _) = try await URLSession.shared.data(from: url)
            let resp = try JSONDecoder().decode(BaiduListResp.self, from: data)
            if resp.errno == 111 { throw BaiduError.tokenExpired }
            // 目录还没建过（一次都没传过）时按空列表算
            if resp.errno == 31034 { return [] }
            guard resp.errno == 0 else {
                throw BaiduError.message("获取网盘文件失败（errno \(resp.errno)）")
            }
            let items = (resp.list ?? []).filter { $0.isdir == 0 }.map {
                BaiduFileItem(
                    fs_id: $0.fs_id,
                    filename: $0.server_filename,
                    size: $0.size ?? 0,
                    mtime: Date(timeIntervalSince1970: TimeInterval($0.server_mtime))
                )
            }
            return items.sorted { $0.mtime > $1.mtime }
        }
    }

    /// 下载网盘文件到本地（PCS 按路径下载，流式落盘；返回存好的本地文件）
    /// 不走 filemetas/dlink：filemetas 的 fsids 是 JSON 数组，URLComponents 会把 [ ] 编码成 %5B %5D，
    /// 百度不认这种写法，回 errno 0 但 info 为空，拿不到 dlink（1.0.4 真机实测失败）。
    /// PCS 按路径下载是 bypy 的做法，只传普通路径，直接回文件字节。
    func downloadFile(filename: String) async throws -> FileItem {
        let tempURL = try await performWithTokenRefresh { token in
            try await downloadToTempFile(filename: filename, token: token)
        }
        defer { try? FileManager.default.removeItem(at: tempURL) }
        return await FileStore.shared.addLocalFile(from: tempURL, name: filename)
    }

    /// PCS 下载到临时文件（302 跳转由 URLSession 自动跟随；非会员百度会限速，大文件会慢）
    private func downloadToTempFile(filename: String, token: String) async throws -> URL {
        var comps = URLComponents(string: "https://d.pcs.baidu.com/rest/2.0/pcs/file")
        comps?.queryItems = [
            URLQueryItem(name: "method", value: "download"),
            URLQueryItem(name: "access_token", value: token),
            URLQueryItem(name: "path", value: "\(remoteDir)/\(filename)"),
        ]
        guard let url = comps?.url else { throw BaiduError.invalidURL }
        var req = URLRequest(url: url)
        req.setValue("pan.baidu.com", forHTTPHeaderField: "User-Agent")
        let (tempURL, response) = try await URLSession.shared.download(for: req)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw BaiduError.tokenExpired
            }
            guard (200...299).contains(http.statusCode) else {
                throw BaiduError.message("下载失败（HTTP \(http.statusCode)）")
            }
        }
        return tempURL
    }

    private struct BaiduDeleteResp: Decodable {
        let errno: Int
    }

    /// 删除网盘里的文件（只删百度，不动手机本地）
    func deleteRemoteFile(filename: String) async throws {
        try await performWithTokenRefresh { token in
            var comps = URLComponents(string: "https://pan.baidu.com/rest/2.0/xpan/file")
            comps?.queryItems = [
                URLQueryItem(name: "method", value: "filemanager"),
                URLQueryItem(name: "access_token", value: token),
                URLQueryItem(name: "opera", value: "delete"),
            ]
            guard let url = comps?.url else { throw BaiduError.invalidURL }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let filelistJSON = jsonString(["\(remoteDir)/\(filename)"])
            req.httpBody = "async=0&filelist=\(filelistJSON.formEncoded)".data(using: .utf8)
            let (data, _) = try await URLSession.shared.data(for: req)
            let resp = try JSONDecoder().decode(BaiduDeleteResp.self, from: data)
            if resp.errno == 111 { throw BaiduError.tokenExpired }
            guard resp.errno == 0 else {
                throw BaiduError.message("删除失败（errno \(resp.errno)）")
            }
        }
    }

    // MARK: - 分片工具（流式读文件，内存只占一个分片）

    private func fileSize(of url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
    }

    private func chunkCount(size: Int64) -> Int {
        size <= 0 ? 1 : Int((size + Int64(chunkSize) - 1) / Int64(chunkSize))
    }

    private func md5Hex(of data: Data) -> String {
        Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// 流式读一遍文件，算出每个分片的 MD5
    private func chunkMD5s(of url: URL, size: Int64) throws -> [String] {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            throw BaiduError.message("无法读取文件")
        }
        defer { try? handle.close() }
        var md5s: [String] = []
        for _ in 0..<chunkCount(size: size) {
            md5s.append(md5Hex(of: handle.readData(ofLength: chunkSize)))
        }
        return md5s
    }

    /// 读出第 i 个分片的数据
    private func chunkData(of url: URL, index: Int, size: Int64) throws -> Data {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            throw BaiduError.message("无法读取文件")
        }
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(index * chunkSize))
        return handle.readData(ofLength: chunkSize)
    }

    private func jsonString(_ array: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: array),
              let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }
}

private extension String {
    /// form-urlencoded 的值：只留字母数字和 -._~，其余全部百分号编码
    var formEncoded: String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }
}
