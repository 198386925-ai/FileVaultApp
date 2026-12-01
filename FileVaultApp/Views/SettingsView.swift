import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: FileStore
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("设置")
                        .font(.title.weight(.bold))

                    storageCard
                    storageSection
                    baiduCard
                    aboutSection
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }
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
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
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
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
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
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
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
                infoRow(icon: "info.circle", title: "版本", value: "1.0.3 · iOS 26")
            }
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))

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
