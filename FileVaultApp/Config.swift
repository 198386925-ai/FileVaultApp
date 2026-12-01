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

/// 应用配置 —— 连接你的「文件保险箱」后端
enum Config {
    /// 后端服务地址（发布后的公网域名，结尾不要带 /）
    static let baseURL = "https://ab45febb95def9211.app.workbuddy.host"

    /// 访问凭据（sharecode），网关鉴权用。换链接时改这里即可。
    static let shareCode = "CFURPM3FKT"

    /// App 名称
    static let appName = "文件保险箱"
}
