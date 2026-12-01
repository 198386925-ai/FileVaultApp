import SwiftUI

struct ShareListView: View {
    @EnvironmentObject var api: APIService
    @State private var deleteShare: ShareItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    heroCard

                    if api.shares.isEmpty {
                        ContentUnavailableView(
                            "还没有分享链接",
                            systemImage: "square.and.arrow.up",
                            description: Text("在文件卡片上长按，选「分享」即可生成")
                        )
                        .frame(height: 180)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("全部链接").font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(api.shares.count) 条").font(.caption2).foregroundStyle(.secondary)
                            }
                            ForEach(api.shares) { share in
                                ShareCard(share: share)
                                    .contextMenu {
                                        Button { deleteShare = share } label: {
                                            Label("删除分享", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }
            .navigationTitle("我的分享")
            .refreshable { await api.loadShares() }
            .onAppear { Task { await api.loadShares() } }
            .alert("删除分享", isPresented: Binding(
                get: { deleteShare != nil },
                set: { if !$0 { deleteShare = nil } }
            )) {
                Button("取消", role: .cancel) { deleteShare = nil }
                Button("删除") {
                    if let s = deleteShare { Task { try? await api.deleteShare(s) } }
                    deleteShare = nil
                }
            } message: {
                Text("删除后该链接立即失效，但文件本身仍保留。")
            }
        }
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("我的分享").font(.title3.weight(.bold))
                Text("\(api.stats?.activeShares ?? 0) 个链接生效中")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "square.and.arrow.up.on.square.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .glassEffect(.regular.tint(Theme.slate), in: .circle)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }
}

/// 单条分享卡片 —— 分区展示：标题/状态、链接、数据、操作
struct ShareCard: View {
    let share: ShareItem
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: "link.circle.fill")
                    .font(.title3)
                    .foregroundStyle(share.expired ? Theme.mist : Theme.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(share.fileName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text(share.expired ? "已过期" : "生效中")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(share.expired ? Theme.gray : Theme.slate)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2).foregroundStyle(.tertiary)
            }

            HStack(spacing: 5) {
                Image(systemName: "link").font(.caption2).foregroundStyle(.secondary)
                Text(share.shareURL)
                    .font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .glassEffect(.regular, in: .rect(cornerRadius: 10))

            HStack(spacing: 12) {
                Label(share.expiresAt == nil ? "永久有效" : "有有效期", systemImage: "clock")
                Label("\(share.accessCount) 次访问", systemImage: "eye")
                Label(share.formattedSize, systemImage: "doc")
            }
            .font(.caption2).foregroundStyle(.secondary)

            Button {
                UIPasteboard.general.string = share.shareURL
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    Text(copied ? "已复制" : "复制链接")
                        .font(.caption2.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
            }
            .buttonStyle(.glass)
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}
