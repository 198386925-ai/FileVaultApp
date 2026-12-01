import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("文件", systemImage: "folder") {
                FileListView()
            }
            Tab("设置", systemImage: "gearshape") {
                SettingsView()
            }
        }
        // iOS 26 原生：向下滚动时标签栏自动收起
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}
