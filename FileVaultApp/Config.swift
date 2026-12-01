import Foundation
import SwiftUI

/// 灰阶色板 —— 纯黑 / 白 / 灰，无任何彩色
enum Theme {
    static let ink    = Color(white: 0.10)  // 近黑，主文字/主强调
    static let slate  = Color(white: 0.32)  // 深灰，次级强调
    static let gray   = Color(white: 0.55)  // 中灰，图标/标签
    static let mist   = Color(white: 0.78)  // 浅灰，线/底
    static let paper  = Color(white: 0.96)  // 极浅灰，卡片底
}

/// 应用配置 —— 本地版：文件只存在这台手机上，没有服务器
enum Config {
    /// App 名称
    static let appName = "文件保险箱"
}
