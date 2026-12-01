import SwiftUI
import UniformTypeIdentifiers

struct FileListView: View {
    @EnvironmentObject var api: APIService

    @State private var search = ""
    @State private var selectedFilter = "all"
    @State private var showDocumentPicker = false
    @State private var isUploading = false
    @State private var uploadProgress: Double = 0
    @State private var previewFile: FileItem?
    @State private var shareFile: FileItem?
    @State private var renameFile: FileItem?
    @State private var deleteFile: FileItem?
    @State private var toast: String?

    private let filters = [
        ("all", "全部"), ("image", "图片"), ("video", "视频"),
        ("document", "文档"), ("audio", "音频"), ("archive", "压缩包"),
        ("app", "应用"), ("other", "其他")
    ]

    private var filtered: [FileItem] {
        api.files.filter { f in
            let matchFilter = selectedFilter == "all" || f.category == selectedFilter
            let matchSearch = search.isEmpty || f.originalName.localizedCaseInsensitiveContains(search)
            return matchFilter && matchSearch
        }
    }

    private var cachedCount: Int {
        api.files.filter { LocalStore.shared.hasLocal(fileID: $0.id, originalName: $0.originalName) }.count
    }

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    heroCard
                    statsRow
                    filterChips
                    fileGrid
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }
            .navigationTitle(Config.appName)
            .searchable(text: $search, prompt: "搜索文件名")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showDocumentPicker = true
                    } label: {
                        Label("上传", systemImage: "plus")
                    }
                    // iOS 26 突出玻璃按钮 —— 主操作
                    .buttonStyle(.glassProminent)
                }
            }
            .refreshable { await api.loadFiles() }
            .sheet(isPresented: $showDocumentPicker) {
                DocumentPicker { urls in
                    Task {
                        isUploading = true; uploadProgress = 0
                        do {
                            try await api.upload(files: urls) { p in uploadProgress = p }
                            toast = "成功上传 \(urls.count) 个文件"
                        } catch {
                            toast = "上传失败：\(error.localizedDescription)"
                        }
                        isUploading = false
                    }
                }
            }
            .sheet(item: $previewFile) { file in
                PreviewView(file: file)
            }
            .sheet(item: $shareFile) { file in
                ShareSheetView(file: file)
            }
            .alert("重命名", isPresented: Binding(
                get: { renameFile != nil },
                set: { if !$0 { renameFile = nil } }
            )) {
                TextField("文件名", text: Binding(
                    get: { renameFile?.originalName ?? "" },
                    set: { if let f = renameFile { renameFile = FileItem(
                        id: f.id, originalName: $0, storedName: f.storedName,
                        size: f.size, mimeType: f.mimeType,
                        uploadedAt: f.uploadedAt, category: f.category) } }
                ))
                Button("取消", role: .cancel) { renameFile = nil }
                Button("保存") {
                    if let f = renameFile {
                        let newName = f.originalName
                        Task { try? await api.rename(file: f, to: newName) }
                    }
                    renameFile = nil
                }
            }
            .alert("确认删除", isPresented: Binding(
                get: { deleteFile != nil },
                set: { if !$0 { deleteFile = nil } }
            )) {
                Button("取消", role: .cancel) { deleteFile = nil }
                Button("删除") {
                    if let f = deleteFile {
                        Task { try? await api.delete(file: f) }
                    }
                    deleteFile = nil
                }
            } message: {
                Text("删除后本地缓存和服务器文件都会移除，相关分享链接也会失效。")
            }
            .overlay(alignment: .bottom) {
                if let toast = toast {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, 16)
                        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.toast = nil } }
                }
            }
        }
    }

    // MARK: - Hero 卡
    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "icloud.and.arrow.up")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .glassEffect(.regular.tint(Theme.slate), in: .circle)
                Spacer()
                if isUploading {
                    ProgressView()
                        .tint(Theme.ink)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("把文件放进来").font(.title3.weight(.bold))
                Text("任意格式 · 原样保存 · 随时分享")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button {
                showDocumentPicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                    Text(isUploading ? "上传中 \(Int(uploadProgress * 100))%" : "选择文件上传")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
            }
            .buttonStyle(.glassProminent)
            .disabled(isUploading)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    // MARK: - 统计卡
    private var statsRow: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                statCard(title: "文件", value: "\(api.stats?.totalFiles ?? 0)", icon: "doc.fill", tint: Theme.ink)
                statCard(title: "占用", value: api.stats?.totalSizeFormatted ?? "0 B", icon: "internaldrive.fill", tint: Theme.slate)
                statCard(title: "已缓存", value: "\(cachedCount)", icon: "arrow.down.circle.fill", tint: Theme.gray)
            }
        }
    }

    private func statCard(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    // MARK: - 分类胶囊
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(filters, id: \.0) { key, label in
                        Button {
                            withAnimation { selectedFilter = key }
                        } label: {
                            Text(label)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .foregroundStyle(selectedFilter == key ? .primary : .secondary)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(
                            selectedFilter == key
                                ? .regular.tint(Color.accentColor.opacity(0.35))
                                : .regular,
                            in: .capsule
                        )
                    }
                }
            }
        }
    }

    // MARK: - 文件网格
    private var fileGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(selectedFilter == "all" ? "全部文件" : (filters.first { $0.0 == selectedFilter }?.1 ?? "文件"))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(filtered.count) 项").font(.caption2).foregroundStyle(.secondary)
            }

            if filtered.isEmpty {
                ContentUnavailableView(
                    "这里还没有文件",
                    systemImage: "folder",
                    description: Text("点右上角 ＋ 上传你的第一个文件")
                )
                .frame(height: 180)
            } else {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(filtered) { file in
                        FileCard(file: file)
                            .onTapGesture { previewFile = file }
                            .contextMenu {
                                Button { shareFile = file } label: {
                                    Label("分享", systemImage: "square.and.arrow.up")
                                }
                                Button { renameFile = file } label: {
                                    Label("重命名", systemImage: "pencil")
                                }
                                Button { previewFile = file } label: {
                                    Label("预览", systemImage: "eye")
                                }
                                Divider()
                                Button { deleteFile = file } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                    }
                }
            }
        }
    }
}

/// 网格中的单个文件卡
struct FileCard: View {
    let file: FileItem
    private var cached: Bool {
        LocalStore.shared.hasLocal(fileID: file.id, originalName: file.originalName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: file.iconName)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 40, height: 40)
                    .glassEffect(.regular.tint(Color.accentColor.opacity(0.18)), in: .circle)
                if cached {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(Theme.ink)
                        .offset(x: 5, y: -5)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(file.displayName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(height: 28, alignment: .top)
                HStack(spacing: 3) {
                    Text(file.formattedSize)
                    Text("·")
                    Text(file.relativeDate)
                }
                .font(.caption2).foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
    }
}

/// 系统文件选择器（支持所有类型、批量）
struct DocumentPicker: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}
