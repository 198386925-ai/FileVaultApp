import SwiftUI

@main
struct FileVaultApp: App {
    @StateObject private var store = FileStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(Theme.ink)                 // 灰阶强调色
                .preferredColorScheme(.light)    // 固定浅色外观
                .onAppear {
                    store.loadFiles()
                }
        }
    }
}
