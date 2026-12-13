# RimeGlass · 璃韵

基于 Rime（`librime`）从零构建的 **macOS 26 (Tahoe)+ 原生 Liquid Glass 中文输入法**（Apple Silicon `arm64`）。

- **独立共存**：使用独立 Bundle ID（`dev.rimeglass.inputmethod.RimeGlass`）与独立用户数据目录（`~/Library/Application Support/RimeGlass/Rime/`），与 Squirrel（鼠须管）同时存在时不发生 LevelDB 用户词库锁冲突。
- **原生 Liquid Glass**：候选窗采用纯 AppKit（`NSPanel` + `NSGlassEffectContainerView` + `NSGlassEffectView`）与语义色自适应渲染；偏好设置窗口采用 SwiftUI，按需加载并在关闭后释放。
- **开箱即用**：集成 `librime` 1.18.0（静态包含 `librime-lua`、`librime-octagram`、`librime-predict`）及雾凇拼音（`rime-ice`），大体积语法与联想模型支持按需下载。
- **人体工学与皮肤兼容**：左/右 `Shift` 短按切换、`CapsLock` 同步、Vim `Esc` 自动切换英文、应用规则引擎（`AppRuleEngine`）、智能中英自动空格（`AutoSpacer`）以及 Squirrel `color_scheme` 解析（支持 `glassTint` 与 `faithful` 双模式）。
- **开源协议**：全仓库统一采用 **GPL-3.0**（见 [LICENSE](LICENSE) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)）。

## 环境要求

- **运行时 / Xcode 编译端**：macOS 26.0 (Tahoe) 及以上 · Apple Silicon（`arm64`）· Xcode 26+ · [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- **核心纯逻辑单测端（跨平台）**：Swift 6.0+（支持 Ubuntu 24.04 Linux 与 macOS）

## 快速开始

### 安装 `.pkg` 安装包（推荐）

从发布产物下载 `RimeGlass-<version>-arm64.pkg` 并运行安装（安装至 `/Library/Input Methods/RimeGlass.app`）：

1. 安装完成后打开 **系统设置 → 键盘 → 输入法 → 编辑… → + → 简体中文 → RimeGlass（璃韵）**。
2. 如需卸载，可运行 `bash Scripts/uninstall.sh`（默认保留 `~/Library/Application Support/RimeGlass/` 个人配置与词库；加入 `--purge-user-data` 可一并清理）。

### macOS 本地开发与打包

```bash
# 1. 一键检查环境、安装 XcodeGen、拉取雾凇拼音、生成 RimeGlass.xcodeproj 并运行核心单测
./Scripts/setup-macos-dev.sh

# 2. 编译与端到端冒烟测试
make build-mac && make test-mac

# 3. 本地开发安装到 ~/Library/Input Methods/RimeGlass.app
./Scripts/install-local.sh

# 4. 构建系统级 .pkg 安装包并执行完整包体校验
make make-pkg VERSION=0.1.0 BUILD=1
make verify-bundle VERSION=0.1.0 BUILD=1
```

### Linux / 云端沙箱核心测试

```bash
# 安装 Swift 6.4.3 开发工具链（幂等）
bash Scripts/setup-linux-dev.sh

# 运行跨平台核心模块单元测试（ThemeKit / AutoSpacer / AppRuleEngine / ModifierTapDetector / ConfigStore / AppcastParser）
make test-core
```

## 工程结构

```text
├── Packages/
│   ├── RimeGlassCore/          # 跨平台 Swift 6 核心逻辑（皮肤解析、应用规则、自动空格、配置持久化、Sparkle Appcast 解析）
│   └── RimeGlassBridge/        # librime 1.18.0 C-ABI Swift 安全封装
├── Sources/
│   └── RimeGlassApp/           # macOS 26 IMKInputController、纯 AppKit Liquid Glass 候选窗、SwiftUI 设置窗与更新检查
├── Tests/RimeGlassMacTests/    # macOS librime 端到端集成冒烟测试
├── Packaging/                  # Info.plist、Entitlements、Distribution.xml 模板与安装脚本（preinstall / postinstall）
├── Resources/                  # AppIcon.appiconset、正片透明底矢量输入源图标、模型清单与内置 SharedSupport
├── Scripts/                    # 环境配置、AppIcon 生成、.pkg 打包、包体校验、Appcast 生成与卸载脚本
├── Docs/                       # 全场景 QA 验收矩阵（QA_MATRIX.md）与发布签名指南（RELEASING.md）
└── .github/workflows/          # 双平台 CI 测试与打包校验（ci.yml）及自动 Release 发布流水线（release.yml）
```

## 文档与当前进度（M0–M5）

- [全场景 QA 验收矩阵](Docs/QA_MATRIX.md)
- [发布、签名公证与 Sparkle 指南](Docs/RELEASING.md)

已完成 **M0–M5** 全部核心开发与分发工程能力：`librime 1.18.0` 静态集成、原生 macOS 26 Liquid Glass 候选窗体系、输入人体工学与 Squirrel 皮肤兼容、SwiftUI 设置中心、可验证的 macOS 26 Apple Silicon `.pkg` 安装包流水线、Sparkle 2 Appcast 生成与客户端检查器以及双平台 CI/Release 自动化工作流。
