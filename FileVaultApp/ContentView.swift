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
        // 底栏保持 iOS 26 系统默认液态玻璃，不上毛玻璃、不自绘
        .toolbarBackgroundVisibility(.visible, for: .tabBar)
    }
}
