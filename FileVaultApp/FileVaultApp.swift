import SwiftUI

@main
struct FileVaultApp: App {
    @StateObject private var api = APIService.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(api)
                .tint(Theme.ink)                 // 灰阶强调色
                .preferredColorScheme(.light)    // 固定浅色外观
                .onAppear {
                    Task { await api.loadFiles() }
                }
        }
    }
}
