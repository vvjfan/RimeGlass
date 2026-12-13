# RimeGlass · 璃韵 发布与签名指南（Releasing）

本文档说明如何本地构建、校验和通过 GitHub Actions 自动化发布 RimeGlass `.pkg` 安装包与 Sparkle 2 `appcast.xml`。

> [!NOTE]
> 根据当前版本规划，M5 阶段专注交付可验证的系统级 `.pkg` 安装包、签名公证链路与 Sparkle 2 Appcast 通道；**暂不发布 Homebrew Cask**，待首个正式公证版本稳定后再行补充。

---

## 1. 本地构建与产物校验（macOS 26+ · Apple Silicon）

```bash
# 1. 拉取锁定的 rime-ice 词库并编译 Release RimeGlass.app + 构建 dist/RimeGlass-<version>-arm64.pkg
bash Scripts/make-pkg.sh 0.1.0 1

# 2. 校验 .app 架构、CLI 参数、Info.plist、图标资产、SharedSupport、签名与展开后的 .pkg 内容
make verify-bundle VERSION=0.1.0 BUILD=1

# 3. 本地生成并校验 Sparkle 2 appcast.xml（可选传入 --ed-signature）
make generate-appcast VERSION=0.1.0 BUILD=1 CHANNEL=stable
```

---

## 2. GitHub Actions Secret 配置清单（可选：Developer ID 公证与 Sparkle）

当未配置以下 Secrets 时，`.github/workflows/release.yml` 与 `.github/workflows/ci.yml` 会优雅降级为 **ad-hoc 签名 `.pkg` 构建**（仍完整校验 `arm64`、Info.plist、资源及 `.pkg` 结构）。配置以下 Repository Secrets 后将自动开启完整 Apple 公证与 Sparkle 签名：

| Secret 名称 | 用途说明 |
| :--- | :--- |
| `APPLE_DEVELOPER_APP_P12_BASE64` | `Developer ID Application` 证书导出的 `.p12` 文件的 Base64 编码 |
| `APPLE_DEVELOPER_INSTALLER_P12_BASE64` | `Developer ID Installer` 证书导出的 `.p12` 文件的 Base64 编码 |
| `APPLE_P12_PASSWORD` | 导入上述 `.p12` 证书文件的密码 |
| `APPLE_DEVELOPER_APP_IDENTITY` | 签名身份全称，例如 `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_DEVELOPER_INSTALLER_IDENTITY` | 安装包签名身份全称，例如 `Developer ID Installer: Your Name (TEAMID)` |
| `APPLE_NOTARY_KEY_P8_BASE64` | App Store Connect API Key（`.p8`）的 Base64 编码，供 `xcrun notarytool` 使用 |
| `APPLE_NOTARY_KEY_ID` | App Store Connect API Key ID |
| `APPLE_NOTARY_ISSUER_ID` | App Store Connect Issuer ID（UUID） |
| `SPARKLE_PUBLIC_ED_KEY` | Sparkle 2 EdDSA 公钥（自动注入 `Info.plist` 的 `SUPublicEDKey` 字段） |

---

## 3. 发布流程（Dry-Run 与正式 Tag 发布）

### 3.1 Dry-Run 验证发布工作流（不创建 GitHub Release）

在 GitHub Actions 页面手动触发 `Release` 工作流，或通过 `gh` CLI 触发演练：

```bash
gh workflow run release.yml \
  -f version=0.1.0 \
  -f channel=stable \
  -f publish_release=false
```

该模式会在 `macos-26` Runner 上完整执行核心单测、macOS `librime` 集成测试、Release 编译、`.pkg` 打包、`verify-bundle.sh` 校验及 `appcast.xml` 生成，并保留 30 天工作流构建产物供下载抽检。

### 3.2 正式 Tag 发布

完成 [QA 验收矩阵](QA_MATRIX.md) 核验后，推送语义化版本号标签即可自动触发构建与 GitHub Release 发布（包含 `RimeGlass-<version>-arm64.pkg`、`.pkg.sha256` 与 `appcast.xml`）：

```bash
git tag -a v0.1.0 -m "Release RimeGlass 0.1.0"
git push origin v0.1.0
```

带有 `-beta` / `-rc` 后缀的标签（如 `v0.2.0-beta.1`）会自动标记为 GitHub Prerelease 并在 `appcast.xml` 中写入 `<sparkle:channel>beta</sparkle:channel>`。
