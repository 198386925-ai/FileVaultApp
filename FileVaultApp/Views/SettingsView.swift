import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: FileStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showClearConfirm = false
    @State private var showExportSheet = false

    @AppStorage("baidu.appKey") private var appKey = ""
    @AppStorage("baidu.appSecret") private var appSecret = ""
    @AppStorage("baidu.accessToken") private var baiduToken = ""
    @AppStorage("baidu.boundName") private var boundName = ""
    @AppStorage("baidu.autoUpload") private var autoUpload = false
    @State private var showSecret = false
    @State private var showAuthCode = false
    @State private var authCode = ""
    @State private var isAuthorizing = false
    @State private var showKeyAlert = false
    @State private var authError: String?
    @State private var showUnbindConfirm = false
    @State private var showAutoUploadTip = false

    /// YHub 纸底：浅色 #EDEDED，深色 #111111
    private var paperColor: Color {
        colorScheme == .dark
            ? Color(red: 17/255, green: 17/255, blue: 17/255)
            : Color(red: 237/255, green: 237/255, blue: 237/255)
    }

    /// YHub 风格卡片：毛玻璃 + 白罩，圆角 20，无阴影
    private var yhubCardBackground: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(.regularMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .fill(.white.opacity(colorScheme == .dark ? 0.08 : 0.55))
            )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    storageCard
                    storageSection
                    baiduCard
                    aboutSection
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }
            .background(paperColor)
            .navigationTitle("设置")
            .sheet(isPresented: $showExportSheet) {
                ActivityView(items: store.files.map { store.localURL(for: $0) })
            }
            .alert("清空全部文件", isPresented: $showClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) {
                    store.clearAll()
                }
            } message: {
                Text("将删除 App 内的全部文件，此操作无法恢复。")
            }
            .alert("先填 AppKey 和 SecretKey", isPresented: $showKeyAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("请先粘贴 AppKey 和 SecretKey，再点授权登录。")
            }
            .alert("授权失败", isPresented: Binding(
                get: { authError != nil },
                set: { if !$0 { authError = nil } }
            )) {
                Button("知道了", role: .cancel) { authError = nil }
            } message: {
                Text(authError ?? "")
            }
            .alert("解除绑定", isPresented: $showUnbindConfirm) {
                Button("取消", role: .cancel) {}
                Button("解除", role: .destructive) {
                    BaiduService.shared.unbind()
                }
            } message: {
                Text("确定要解除绑定吗？")
            }
            .alert("导入时自动上传到百度网盘", isPresented: $showAutoUploadTip) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("导入文件后会自动上传到百度网盘 /apps/FileVault/。")
            }
        }
    }

    // MARK: - 本地文件概览卡
    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "internaldrive")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.regularMaterial, in: Circle())
                    .overlay(Circle().fill(Theme.slate.opacity(0.3)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("本地文件").font(.subheadline.weight(.semibold))
                    Text("文件只存在这台手机上，卸载 App 会一并删除")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }

            HStack {
                Text("共 \(store.totalFiles) 个文件").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("占用 \(store.totalSizeFormatted)").font(.caption2.weight(.semibold))
            }
        }
        .padding(14)
        .background(yhubCardBackground)
    }

    // MARK: - 存储管理
    private var storageSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("存储管理").font(.subheadline.weight(.semibold)).padding(.leading, 4)
            VStack(spacing: 0) {
                infoRow(icon: "internaldrive", title: "本地文件",
                        value: "\(store.totalFiles) 个 · \(store.totalSizeFormatted)")
                Divider().padding(.leading, 46)
                Button {
                    showExportSheet = true
                } label: {
                    Label("导出全部", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 11)
                        .padding(.horizontal, 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(store.totalFiles == 0)
                Divider().padding(.leading, 46)
                Button {
                    showClearConfirm = true
                } label: {
                    Label("清空全部文件", systemImage: "trash")
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 11)
                        .padding(.horizontal, 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(yhubCardBackground)
        }
    }

    // MARK: - 百度网盘
    private var baiduCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("百度网盘").font(.subheadline.weight(.semibold)).padding(.leading, 4)
            VStack(alignment: .leading, spacing: 12) {
                if baiduToken.isEmpty {
                    // 未绑定
                    TextField("粘贴 AppKey", text: $appKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    HStack(spacing: 8) {
                        Group {
                            if showSecret {
                                TextField("粘贴 SecretKey", text: $appSecret)
                            } else {
                                SecureField("粘贴 SecretKey", text: $appSecret)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        Button {
                            showSecret.toggle()
                        } label: {
                            Image(systemName: showSecret ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    Button {
                        if appKey.isEmpty || appSecret.isEmpty {
                            showKeyAlert = true
                        } else if let url = BaiduService.shared.authorizeURL(appKey: appKey) {
                            UIApplication.shared.open(url)
                            showAuthCode = true
                        }
                    } label: {
                        Text("授权登录")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    if showAuthCode {
                        TextField("粘贴授权码", text: $authCode)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                        Button {
                            Task {
                                isAuthorizing = true
                                do {
                                    try await BaiduService.shared.exchangeCode(authCode)
                                    authCode = ""
                                    showAuthCode = false
                                } catch {
                                    authError = error.localizedDescription
                                }
                                isAuthorizing = false
                            }
                        } label: {
                            Text(isAuthorizing ? "授权中…" : "完成授权")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(authCode.isEmpty || isAuthorizing)
                    }
                } else {
                    // 已绑定
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("已绑定").font(.subheadline.weight(.semibold))
                        Text(boundName).font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "folder")
                            .frame(width: 22)
                            .foregroundStyle(Color.accentColor)
                        Text("网盘文件夹").font(.subheadline)
                        Spacer()
                        Text("/apps/FileVault").font(.caption2).foregroundStyle(.secondary)
                    }
                    NavigationLink {
                        BaiduFilesView()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "cloud")
                                .frame(width: 22)
                                .foregroundStyle(Color.accentColor)
                            Text("查看网盘文件").font(.subheadline)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    Toggle("导入时自动上传到百度网盘", isOn: $autoUpload)
                        .font(.subheadline)
                        .onChange(of: autoUpload) { _, newValue in
                            if newValue { showAutoUploadTip = true }
                        }
                    Button {
                        showUnbindConfirm = true
                    } label: {
                        Label("解除绑定", systemImage: "xmark.circle")
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(yhubCardBackground)
            Text("AppKey 和 SecretKey 只保存在这台手机上，不会上传。")
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.top, 2)
        }
    }

    // MARK: - 关于
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("关于").font(.subheadline.weight(.semibold)).padding(.leading, 4)
            VStack(spacing: 0) {
                infoRow(icon: "info.circle", title: "版本", value: "1.0.5 · iOS 26")
            }
            .background(yhubCardBackground)

            Text("卸载 App 会删除全部文件，重要文件请先备份到 iCloud 或电脑。")
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.top, 2)
        }
    }

    private func infoRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .frame(width: 22)
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.subheadline)
            Spacer()
            Text(value).font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.vertical, 11).padding(.horizontal, 14)
    }
}

/// 网盘文件列表（/apps/FileVault/）：点一行下载回手机，左滑删除网盘文件
struct BaiduFilesView: View {
    @State private var items: [BaiduFileItem] = []
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var downloadingIDs: Set<Int64> = []
    @State private var deleteTarget: BaiduFileItem?
    @State private var toast: String?
    @State private var alertError: String?

    var body: some View {
        Group {
            if isLoading && items.isEmpty {
                ProgressView("正在加载网盘文件…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let loadError = loadError, items.isEmpty {
                ContentUnavailableView(
                    "加载失败",
                    systemImage: "exclamationmark.icloud",
                    description: Text(loadError)
                )
            } else if items.isEmpty {
                ContentUnavailableView(
                    "网盘里还没有文件",
                    systemImage: "cloud",
                    description: Text("导入文件并打开自动上传，或直接在百度网盘里传到 /apps/FileVault/")
                )
            } else {
                List {
                    ForEach(items) { item in
                        Button {
                            download(item)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "doc")
                                    .frame(width: 22)
                                    .foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.filename)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    HStack(spacing: 3) {
                                        Text(item.formattedSize)
                                        Text("·")
                                        Text(item.formattedDate)
                                    }
                                    .font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if downloadingIDs.contains(item.fs_id) {
                                    ProgressView()
                                } else {
                                    Image(systemName: "arrow.down.circle")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(downloadingIDs.contains(item.fs_id))
                    }
                    .onDelete { indexSet in
                        if let index = indexSet.first {
                            deleteTarget = items[index]
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("网盘文件")
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
        .refreshable { await reload() }
        .alert("删除网盘文件", isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("取消", role: .cancel) { deleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = deleteTarget {
                    Task { await deleteFile(target) }
                }
                deleteTarget = nil
            }
        } message: {
            Text("确定要删除网盘里的这个文件吗？手机本地的文件不会动。")
        }
        .alert("出错了", isPresented: Binding(
            get: { alertError != nil },
            set: { if !$0 { alertError = nil } }
        )) {
            Button("知道了", role: .cancel) { alertError = nil }
        } message: {
            Text(alertError ?? "")
        }
        .overlay(alignment: .bottom) {
            if let toast = toast {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 16)
                    .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.toast = nil } }
            }
        }
    }

    private func reload() async {
        isLoading = true
        do {
            items = try await BaiduService.shared.listFiles()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func download(_ item: BaiduFileItem) {
        guard !downloadingIDs.contains(item.fs_id) else { return }
        downloadingIDs.insert(item.fs_id)
        Task {
            do {
                let saved = try await BaiduService.shared.downloadFile(filename: item.filename)
                downloadingIDs.remove(item.fs_id)
                toast = "已下载到本地：\(saved.originalName)"
            } catch {
                downloadingIDs.remove(item.fs_id)
                alertError = "下载失败：\(error.localizedDescription)"
            }
        }
    }

    private func deleteFile(_ item: BaiduFileItem) async {
        do {
            try await BaiduService.shared.deleteRemoteFile(filename: item.filename)
            items.removeAll { $0.fs_id == item.fs_id }
            toast = "已删除网盘文件"
        } catch {
            alertError = "删除失败：\(error.localizedDescription)"
        }
    }
}
