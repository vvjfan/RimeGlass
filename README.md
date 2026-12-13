# RimeGlass · 璃韵

基于 Rime（`librime`）从零构建的 **macOS 26 (Tahoe)+ 原生 Liquid Glass 中文输入法**（Apple Silicon `arm64`）。

- **独立共存**：使用独立 Bundle ID（`dev.rimeglass.inputmethod.RimeGlass`）与独立用户数据目录（`~/Library/Application Support/RimeGlass/Rime/`），与 Squirrel（鼠须管）同时存在时不发生 LevelDB 用户词库锁冲突。
- **原生 Liquid Glass**：候选窗采用纯 AppKit（`NSPanel` + `NSGlassEffectContainerView` + `NSGlassEffectView`）与语义色自适应渲染；偏好设置窗口采用 SwiftUI，按需加载并在关闭后释放。
- **开箱即用**：集成 `librime` 1.18.0（静态包含 `librime-lua`、`librime-octagram`、`librime-predict`）及雾凇拼音（`rime-ice`），大体积语法与联想模型支持按需下载。
- **开源协议**：全仓库统一采用 **GPL-3.0**（见 [LICENSE](LICENSE) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)）。

## 环境要求

- **运行时 / Xcode 编译端**：macOS 26.0 (Tahoe) 及以上 · Apple Silicon（`arm64`）· Xcode 26+ · [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- **核心纯逻辑单测端（跨平台）**：Swift 6.0+（支持 Ubuntu 24.04 Linux 与 macOS）

## 快速开始

### macOS 本地开发与安装

```bash
# 1. 一键检查环境、安装 XcodeGen、拉取雾凇拼音、生成 RimeGlass.xcodeproj 并运行核心单测
./Scripts/setup-macos-dev.sh

# 2. 打开 Xcode 工程或命令行编译
open RimeGlass.xcodeproj
# 或：make build-mac && make test-mac

# 3. 本地编译并安装到 ~/Library/Input Methods/RimeGlass.app
./Scripts/install-local.sh
```

### Linux / 云端沙箱核心测试

```bash
# 安装 Swift 6.4.3 开发工具链（幂等）
bash Scripts/setup-linux-dev.sh

# 运行跨平台核心模块单元测试（ThemeKit / AutoSpacer / AppRuleEngine / ModifierTapDetector / ConfigStore）
make test-core
```

## 工程结构

```text
├── Packages/
│   ├── RimeGlassCore/          # 跨平台 Swift 6 核心逻辑（皮肤解析、应用规则、自动空格、配置持久化）
│   └── RimeGlassBridge/        # librime 1.18.0 C-ABI Swift 安全封装
├── Sources/
│   └── RimeGlassApp/           # macOS 26 IMKInputController、纯 AppKit Liquid Glass 候选窗、SwiftUI 设置窗
├── Tests/RimeGlassMacTests/    # macOS librime 端到端集成冒烟测试
├── Packaging/                  # Info.plist 与 .pkg 安装包 postinstall 脚本
├── Resources/                  # 正片透明底矢量输入源图标、模型清单与内置 SharedSupport
├── Scripts/                    # macOS/Linux 开发环境配置、rime-ice 拉取、librime 构建与本地安装脚本
└── .github/workflows/          # Ubuntu 核心测试 + macOS 26 Apple Silicon Xcode 构建与集成测试
```

## 当前阶段（M0）

已完成 M0 工程骨架、`RimeGlassCore` 跨平台模块与测试、`RimeGlassBridge` 引擎封装与端到端冒烟测试、macOS 26 XcodeGen 工程及双平台 GitHub Actions CI。
