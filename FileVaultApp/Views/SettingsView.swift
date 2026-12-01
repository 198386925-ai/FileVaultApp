import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var api: APIService
    @State private var cacheSize: Int64 = 0
    @State private var cachedCount = 0
    @State private var showClearConfirm = false

    private var cacheProgress: Double {
        let total = api.stats?.totalFiles ?? 0
        guard total > 0 else { return 0 }
        return min(1, Double(cachedCount) / Double(total))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("设置")
                        .font(.title.weight(.bold))

                    overviewCard
                    cacheSection
                    serverSection
                    aboutSection
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }
            .navigationTitle("设置")
            .onAppear { refreshCache() }
            .alert("清空本地缓存", isPresented: $showClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("清空") {
                    LocalStore.shared.clearAll()
                    refreshCache()
                    Task { await api.loadFiles() }
                }
            } message: {
                Text("仅删除手机本地缓存，服务器上的文件不受影响。清空后离线将无法打开这些文件。")
            }
        }
    }

    // MARK: - 离线缓存概览卡
    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .glassEffect(.regular.tint(Theme.slate), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("本地离线缓存").font(.subheadline.weight(.semibold))
                    Text("链接失效或没网络，已缓存文件照样能打开、能分享")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("缓存进度").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(cachedCount) / \(api.stats?.totalFiles ?? 0) 个")
                        .font(.caption2.weight(.semibold))
                }
                ProgressView(value: cacheProgress)
                    .tint(Theme.ink)
                HStack {
                    Label("\(LocalStore.formatBytes(cacheSize)) 已占用", systemImage: "internaldrive")
                    Spacer()
                    if api.offlineMode {
                        Label("离线模式", systemImage: "wifi.slash").foregroundStyle(Theme.gray)
                    } else {
                        Label("已连接", systemImage: "wifi").foregroundStyle(Theme.slate)
                    }
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    // MARK: - 缓存管理
    private var cacheSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("缓存管理").font(.subheadline.weight(.semibold)).padding(.leading, 4)
            VStack(spacing: 0) {
                infoRow(icon: "internaldrive", title: "已缓存文件",
                        value: "\(cachedCount) 个 · \(LocalStore.formatBytes(cacheSize))")
                Divider().padding(.leading, 46)
                Button {
                    showClearConfirm = true
                } label: {
                    Label("清空本地缓存", systemImage: "trash")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 11)
                        .padding(.horizontal, 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
    }

    // MARK: - 服务器
    private var serverSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("服务器").font(.subheadline.weight(.semibold)).padding(.leading, 4)
            VStack(spacing: 0) {
                infoRow(icon: "wifi", title: "连接状态",
                        value: api.offlineMode ? "离线模式" : "已连接")
                Divider().padding(.leading, 46)
                infoRow(icon: "server.rack", title: "服务器文件",
                        value: "\(api.stats?.totalFiles ?? 0) 个 · \(api.stats?.totalSizeFormatted ?? "0 B")")
                Divider().padding(.leading, 46)
                infoRow(icon: "link", title: "生效分享",
                        value: "\(api.stats?.activeShares ?? 0) 个")
            }
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
    }

    // MARK: - 关于
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("关于").font(.subheadline.weight(.semibold)).padding(.leading, 4)
            VStack(spacing: 0) {
                infoRow(icon: "info.circle", title: "版本", value: "1.0.0 · iOS 26")
                Divider().padding(.leading, 46)
                Link(destination: URL(string: Config.baseURL)!) {
                    HStack(spacing: 10) {
                        Image(systemName: "safari")
                            .frame(width: 22)
                            .foregroundStyle(Color.accentColor)
                        Text("打开网页版")
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 11).padding(.horizontal, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .glassEffect(.regular, in: .rect(cornerRadius: 16))

            Text("卸载 App 会清除所有本地缓存，重要文件请同时在 iCloud 或电脑备份。")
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

    private func refreshCache() {
        cacheSize = LocalStore.shared.cacheSize()
        cachedCount = LocalStore.shared.cachedCount()
    }
}
