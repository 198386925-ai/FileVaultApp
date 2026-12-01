import SwiftUI

struct ContentView: View {
    @EnvironmentObject var api: APIService

    var body: some View {
        TabView {
            Tab("文件", systemImage: "folder") {
                FileListView()
            }
            Tab("分享", systemImage: "square.and.arrow.up") {
                ShareListView()
            }
            Tab("设置", systemImage: "gearshape") {
                SettingsView()
            }
        }
        // iOS 26 原生：向下滚动时标签栏自动收起，玻璃材质由系统提供
        .tabBarMinimizeBehavior(.onScrollDown)
        .overlay(alignment: .top) {
            if api.offlineMode {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash")
                    Text("离线模式 · 显示本地缓存")
                        .font(.caption.weight(.medium))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                // 系统原生 Liquid Glass（灰阶色调），非自绘
                .glassEffect(.regular.tint(Theme.slate), in: .capsule)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.default, value: api.offlineMode)
            }
        }
    }
}
