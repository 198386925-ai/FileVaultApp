# 文件保险箱 · iOS 原生 App 源码

一套 SwiftUI 原生 iOS App，连接你现有的「文件保险箱」后端。上传什么格式，分享出去就是什么格式，不压缩、不转码。

> **UI 基于 iOS 26 的 Liquid Glass 设计系统，全部使用系统原生材质与组件，无任何自绘玻璃效果。**

## ✨ 核心特性

- **iOS 26 原生玻璃**：采用 Apple 官方 Liquid Glass —— 导航栏、标签栏、工具栏、弹窗由系统自动上玻璃材质；按钮用 `.glass` / `.glassProminent`；筛选、提示等自定义元素用系统原生 `.glassEffect()`，随内容折射、按压高光、辅助功能设置自动适配
- **原格式传输**：二进制完整保存，分享/下载均为原文件
- **本地离线缓存**：上传时自动在手机本地存一份；**即使链接失效或没网络，已缓存的文件照样能打开和分享**
- **系统级分享**：调用 iOS 原生分享面板，可分享到微信、邮件、备忘录等任意 App
- **文件预览**：图片、视频、PDF、文档用系统 QuickLook 打开
- **浅色灰阶界面**：固定浅色外观，纯黑/白/灰配色（Theme 色板），无任何彩色点缀
- **完整功能**：上传、搜索、分类、重命名、删除、分享链接（可设有效期）

## 🪟 Liquid Glass 实现说明

本 App 严格遵循 Apple《采用 Liquid Glass》指南：**移除自定义背景，让系统框架自动采用材质**。具体用到的原生 API：

| 位置 | 原生 API | 效果 |
|------|---------|------|
| 导航栏 / 工具栏 / Sheet / Alert | `NavigationStack`、`.toolbar`、`.sheet`、`.alert` | 系统自动 Liquid Glass，无需代码 |
| 标签栏 | iOS 26 `Tab` + `.tabBarMinimizeBehavior(.onScrollDown)` | 玻璃标签栏，下滑自动收起 |
| 搜索 | `.searchable()` | 系统原生搜索栏 |
| 主操作按钮 | `.buttonStyle(.glassProminent)` | 突出玻璃按钮 |
| 普通按钮 | `.buttonStyle(.glass)` | 标准玻璃按钮 |
| 上传卡片 | `.glassEffect(.regular.interactive(), in: .rect(...))` | 可交互玻璃，按压有反馈 |
| 分类筛选 | `GlassEffectContainer` + `.glassEffect()` | 相邻玻璃统一折射、可融合形变 |
| 状态标签 / Toast / 离线提示 | `.glassEffect(.regular.tint(...), in: .capsule)` | 带色调的原生玻璃胶囊 |
| 空状态 | `ContentUnavailableView` | 系统标准空状态视图 |

> 由于 Glass 会折射下层内容，**背景不要放纯白/纯黑大色块**，这样玻璃效果最明显。当前 App 的列表背景由系统提供，天然适配。

## ⚠️ 运行环境要求

- **Xcode 26 或更高版本**（Liquid Glass API 需 iOS 26 SDK 编译）
- **iOS 26 或更高版本**的设备/模拟器才能看到玻璃效果
- 低版本系统仍可安装运行，但玻璃会由系统降级为普通材质外观（Apple 自动处理）

## 📁 项目结构

```
FileVaultApp.xcodeproj/
└── project.pbxproj          Xcode 工程文件
FileVaultApp/
├── FileVaultApp.swift        App 入口
├── ContentView.swift         主界面（TabBar + 离线提示）
├── Config.swift              ⚙️ 后端地址与 sharecode（改这里）
├── Models.swift              数据模型
├── LocalStore.swift          本地离线缓存层
├── APIService.swift          网络层（对接全部后端接口）
├── Info.plist                应用配置
├── Assets.xcassets/          图标与主题色
└── Views/
    ├── FileListView.swift     文件列表 / 上传 / 搜索 / 增删改
    ├── PreviewView.swift      文件预览（QuickLook / 视频 / 图片）
    ├── ShareSheetView.swift   生成分享链接
    ├── ShareListView.swift    分享管理
    └── SettingsView.swift     设置 / 缓存管理
```

## 🔧 第一步：修改配置（重要）

打开 `FileVaultApp/Config.swift`，确认这两个值：

```swift
static let baseURL = "https://ab45febb95def9211.app.workbuddy.host"
static let shareCode = "CFURPM3FKT"
```

> 如果以后后端链接变了（比如重新发布换了域名或 sharecode），只需改这两行重新编译即可。

同时把 `project.pbxproj` 里的 `PRODUCT_BUNDLE_IDENTIFIER` 改成你自己的（搜索 `com.filevault.app` 替换）：

```
PRODUCT_BUNDLE_IDENTIFIER = com.你的名字.filevault;
```

## 🛠 第二步：编译成 IPA

需要一台 **Mac + Xcode**（App Store 免费下载）。

### 方式 A：Xcode 图形界面（推荐新手）

1. 双击 `FileVaultApp.xcodeproj` 用 Xcode 打开
2. 左侧选中项目蓝色图标 → `Signing & Capabilities` 标签
3. 勾选 **Automatically manage signing**，Team 选你的 Apple ID（没有就登录一个免费的）
4. 把 Bundle Identifier 改成全局唯一（比如加你的名字）
5. 顶部设备选 **Any iOS Device (arm64)**
6. 菜单 `Product` → `Archive`
7. Archive 完成后点 `Distribute App` → 选 **Development** 或 **Ad Hoc**
8. 按向导导出，得到 `.ipa` 文件

### 方式 B：命令行打包

```bash
cd filevault-ios

# 1. 先改签名配置和 Bundle ID（见上）

# 2. 归档
xcodebuild -workspace - \
  -project FileVaultApp.xcodeproj \
  -scheme FileVaultApp \
  -configuration Release \
  -archivePath ./build/FileVaultApp.xcarchive \
  -destination 'generic/platform=iOS' \
  archive

# 3. 导出 IPA（需准备 ExportOptions.plist）
xcodebuild -exportArchive \
  -archivePath ./build/FileVaultApp.xcarchive \
  -exportPath ./build/ipa \
  -exportOptionsPlist ExportOptions.plist
```

## 📱 第三步：安装到 iPhone

编译出的 IPA 有几种安装方式：

| 方式 | 要求 | 说明 |
|------|------|------|
| **Xcode 直接运行** | Mac + 数据线 | 最简单，选你的手机点 Run |
| **TestFlight** | Apple 开发者账号($99/年) | 上传到 App Store Connect，邀请测试 |
| **App Store 上架** | 开发者账号 + 审核 | 正式发布 |
| **AltStore / Sideloadly** | 免费 Apple ID | 电脑端侧载，7 天需重签 |
| **爱思助手等** | 无 | 第三方工具安装 |

> ⚠️ 苹果对 IPA 安装有签名要求，免费 Apple ID 侧载的应用 7 天后会过期需要重签。正式长期使用建议走 TestFlight 或 App Store。

## 🔑 关于离线可用（你关心的重点）

App 的工作机制：

- **上传时**：文件同时写入服务器 + 手机本地缓存
- **查看/分享时**：优先读本地缓存，不依赖网络
- **链接失效后**：App 仍能列出已缓存文件、打开、通过系统面板分享出去

⚠️ 注意：

- 本地缓存的文件是**上传过**的那些；没上传过的文件服务器上没有，本地自然也没有
- **卸载 App 会清空所有本地缓存**
- 换手机不会自动同步本地缓存（需要重新从服务器拉取，前提是服务器还可用）

## 📝 技术说明

- 最低系统：**iOS 26.0+**（工程 `IPHONEOS_DEPLOYMENT_TARGET = 26.0`）
- 编译环境：**Xcode 26+**（iOS 26 SDK）
- 语言：Swift 5 / SwiftUI
- 无任何第三方依赖，纯系统框架（UIKit / SwiftUI / QuickLook / AVKit）
- UI 全部采用系统原生 Liquid Glass，无自绘玻璃
- 网络上传用 `URLSession uploadTask`，二进制流原样传输
