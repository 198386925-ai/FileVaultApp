import SwiftUI

/// 分享弹窗：选择有效期 → 生成链接 → 用系统分享面板发出去
struct ShareSheetView: View {
    let file: FileItem
    @EnvironmentObject var api: APIService
    @Environment(\.dismiss) private var dismiss

    private let options: [(Int, String)] = [
        (0, "永久有效"), (1, "1 小时"), (24, "1 天"), (168, "7 天"), (720, "30 天")
    ]
    @State private var expiry: Int = 0
    @State private var shareURL: String?
    @State private var isCreating = false
    @State private var showSystemShare = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("文件") {
                    Label(file.originalName, systemImage: file.iconName)
                }

                Section("链接有效期") {
                    Picker("有效期", selection: $expiry) {
                        ForEach(options, id: \.0) { hours, label in
                            Text(label).tag(hours)
                        }
                    }
                    .pickerStyle(.inline)
                }

                if let shareURL = shareURL {
                    Section("分享链接") {
                        Text(shareURL)
                            .font(.caption)
                            .textSelection(.enabled)
                        Button {
                            UIPasteboard.general.string = shareURL
                        } label: {
                            Label("复制链接", systemImage: "doc.on.doc")
                        }
                        Button {
                            showSystemShare = true
                        } label: {
                            Label("用其他 App 分享", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                if let error = error {
                    Section { Text(error).foregroundStyle(Theme.ink).font(.caption) }
                }
            }
            .navigationTitle("分享文件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await create() }
                    } label: {
                        if isCreating { ProgressView() }
                        else { Text("生成链接") }
                    }
                    // iOS 26 突出玻璃按钮（主操作），系统原生材质
                    .buttonStyle(.glassProminent)
                    .disabled(isCreating)
                }
            }
            .sheet(isPresented: $showSystemShare) {
                if let url = shareURL {
                    ActivityView(items: [url])
                }
            }
        }
    }

    private func create() async {
        isCreating = true; error = nil
        do {
            shareURL = try await api.createShare(file: file, expiresInHours: expiry)
        } catch {
            self.error = error.localizedDescription
        }
        isCreating = false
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
