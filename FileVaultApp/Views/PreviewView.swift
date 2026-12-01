import SwiftUI
import QuickLook
import UIKit

/// 文件预览：图片/视频/PDF 等用 QuickLook，本地缓存优先
struct PreviewView: View {
    let file: FileItem
    @Environment(\.dismiss) private var dismiss
    @State private var localURL: URL?
    @State private var isLoading = true
    @State private var showQuickLook = false
    @State private var loadError: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("加载中...")
                } else if let url = localURL {
                    FilePreviewContent(url: url, file: file)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 48)).foregroundStyle(Theme.gray)
                        Text(loadError ?? "无法加载文件").font(.headline)
                        Text("可能是文件未缓存且当前无网络连接")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                }
            }
            .navigationTitle(file.originalName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let url = localURL {
                        ShareLink(item: url, subject: Text(file.originalName)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .task {
            // 优先本地缓存；没有则从服务器下载（会自动缓存）
            if let cached = LocalStore.shared.localURL(for: file.id, originalName: file.originalName) as URL?,
               FileManager.default.fileExists(atPath: cached.path) {
                localURL = cached
            } else {
                do {
                    _ = try await APIService.shared.fileData(for: file)
                    localURL = LocalStore.shared.localURL(for: file.id, originalName: file.originalName)
                } catch {
                    loadError = error.localizedDescription
                }
            }
            isLoading = false
        }
    }
}

/// 根据类型渲染预览
struct FilePreviewContent: View {
    let url: URL
    let file: FileItem

    var body: some View {
        Group {
            if file.category == "image" {
                if let uiImage = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .padding()
                } else {
                    unsupported
                }
            } else if file.category == "video" {
                VideoPreview(url: url)
            } else {
                // 文档 / 音频 / 压缩包 / 其他 → 用系统 QuickLook
                QuickLookPreview(url: url)
            }
        }
    }

    private var unsupported: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.questionmark").font(.system(size: 48)).foregroundStyle(.secondary)
            Text("无法预览此文件").font(.headline)
        }
    }
}

/// QuickLook 包装
struct QuickLookPreview: View {
    let url: URL
    var body: some View {
        QuickLookRepresentable(url: url)
    }
}

struct QuickLookRepresentable: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> QLPreviewController {
        let vc = QLPreviewController()
        vc.dataSource = context.coordinator
        return vc
    }
    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

/// 视频播放器（用 AVPlayer 桥接）
import AVKit
struct VideoPreview: View {
    let url: URL
    var body: some View {
        VideoPlayer(player: AVPlayer(url: url))
            .frame(maxHeight: .infinity)
    }
}
