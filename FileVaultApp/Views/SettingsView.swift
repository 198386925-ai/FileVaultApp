import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: FileStore
    @State private var showClearConfirm = false
    @State private var showExportSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("设置")
                        .font(.title.weight(.bold))

                    storageCard
                    storageSection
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

    // MARK: - 关于
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("关于").font(.subheadline.weight(.semibold)).padding(.leading, 4)
            VStack(spacing: 0) {
                infoRow(icon: "info.circle", title: "版本", value: "1.0.2 · iOS 26")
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
