import SwiftUI
import UniformTypeIdentifiers

struct FileListView: View {
    @EnvironmentObject var store: FileStore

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
    @State private var sortOrder: SortOrder = .newest
    @State private var baiduFailedNames: [String]?

    private enum SortOrder: String, CaseIterable {
        case newest = "最新在前"
        case oldest = "最旧在前"
        case name = "按名称"
    }

    private let filters = [
        ("all", "全部"), ("image", "图片"), ("video", "视频"),
        ("document", "文档"), ("audio", "音频"), ("archive", "压缩包"),
        ("app", "应用"), ("other", "其他")
    ]

    private var filtered: [FileItem] {
        let list = store.files.filter { f in
            let matchFilter = selectedFilter == "all" || f.category == selectedFilter
            let matchSearch = search.isEmpty || f.originalName.localizedCaseInsensitiveContains(search)
            return matchFilter && matchSearch
        }
        switch sortOrder {
        case .newest:
            return list.sorted { $0.uploadDate > $1.uploadDate }
        case .oldest:
            return list.sorted { $0.uploadDate < $1.uploadDate }
        case .name:
            return list.sorted { $0.originalName.localizedStandardCompare($1.originalName) == .orderedAscending }
        }
    }

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    uploadStrip
                    statsLine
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
                    Menu {
                        Picker("排序", selection: $sortOrder) {
                            ForEach(SortOrder.allCases, id: \.self) { order in
                                Text(order.rawValue).tag(order)
                            }
                        }
                    } label: {
                        Label("排序", systemImage: "arrow.up.arrow.down")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showDocumentPicker = true
                    } label: {
                        Label("导入", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .refreshable { store.loadFiles() }
            .sheet(isPresented: $showDocumentPicker) {
                DocumentPicker { urls in
                    Task {
                        isUploading = true; uploadProgress = 0
                        do {
                            try await store.importFiles(urls) { p in uploadProgress = p }
                            toast = "成功导入 \(urls.count) 个文件"
                        } catch {
                            toast = "导入失败：\(error.localizedDescription)"
                        }
                        isUploading = false
                    }
                }
            }
            .sheet(item: $previewFile) { file in
                PreviewView(file: file)
            }
            .sheet(item: $shareFile) { file in
                ActivityView(items: [store.localURL(for: file)])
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
                        Task { try? await store.rename(file: f, to: newName) }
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
                        Task { try? await store.delete(file: f) }
                    }
                    deleteFile = nil
                }
            } message: {
                Text("删除后文件将从手机中彻底移除，无法恢复。")
            }
            .onReceive(NotificationCenter.default.publisher(for: .baiduBatchUploadFailed)) { note in
                if let names = note.object as? [String] {
                    baiduFailedNames = names
                }
            }
            .alert("上传到百度网盘失败", isPresented: Binding(
                get: { baiduFailedNames != nil },
                set: { if !$0 { baiduFailedNames = nil } }
            )) {
                Button("知道了", role: .cancel) { baiduFailedNames = nil }
            } message: {
                Text((baiduFailedNames ?? []).joined(separator: "\n"))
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
    }

    // MARK: - 导入条
    private var uploadStrip: some View {
        Button {
            showDocumentPicker = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                Text(isUploading ? "导入中 \(Int(uploadProgress * 100))%" : "选择文件导入")
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
        }
        .buttonStyle(.borderedProminent)
        .disabled(isUploading)
    }

    // MARK: - 统计行（无玻璃，一行小字）
    private var statsLine: some View {
        Text("共 \(store.totalFiles) 个文件 · 占用 \(store.totalSizeFormatted)")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 2)
    }

    // MARK: - 分类胶囊
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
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
                    .background(.regularMaterial, in: Capsule())
                    .overlay {
                        if selectedFilter == key {
                            Capsule().fill(Color.accentColor.opacity(0.35))
                        }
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
                    description: Text("点 ＋ 导入你的第一个文件")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: file.iconName)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().fill(Color.accentColor.opacity(0.18)))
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
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// 系统分享面板
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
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
