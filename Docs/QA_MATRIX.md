# RimeGlass · 璃韵 全场景 QA 验收矩阵

> 目标运行环境：**macOS 26.0 (Tahoe) 及以上 · Apple Silicon (`arm64`)**
> 开源协议：GPL-3.0

本清单覆盖 M5 发布前的所有功能、安装、兼容性与无障碍场景，供每次发布候选（RC）在真实 Apple Silicon macOS 26 机器上逐项回归验证。

---

## 1. 安装包（`.pkg`）、升级与卸载

| 用例编号 | 检查场景 | 操作步骤 | 预期结果 | 状态 |
| :--- | :--- | :--- | :--- | :--- |
| `PKG-01` | 架构与最低系统检查 | 在 Intel Mac 或低于 macOS 26 的系统尝试打开 `.pkg`（或检查 `Distribution` XML） | 安装器明确拒绝安装，并提示仅支持 macOS 26.0+ Apple Silicon (`arm64`) | [ ] |
| `PKG-02` | 干净机器全新安装 | 运行 `RimeGlass-<version>-arm64.pkg` 完成安装 | 唯一安装于 `/Library/Input Methods/RimeGlass.app`（`BundleIsRelocatable=false` 不重定位至用户开发目录）；`postinstall` 在控制台用户会话内调用 `--register-input-source` | [ ] |
| `PKG-03` | 系统输入法启用与图标渲染 | 前往 `系统设置 → 键盘 → 输入法 → 编辑 → + → 简体中文` 添加 `RimeGlass` 并切换 | 正片透明底矢量图标在菜单栏与系统切换 HUD 中透出原生液态玻璃折射效果，无白底遮罩方块；必要时注销重登刷新图标缓存 | [ ] |
| `PKG-04` | 覆盖升级与数据保留 | 在后台运行旧版 `RimeGlass` 并存在自造词库时直接安装新版 `.pkg` | `preinstall` 平滑终止旧进程并等待 LevelDB 锁释放；升级后版本号更新且 `~/Library/Application Support/RimeGlass/` 配置、词库、`*.custom.yaml` 完好保留 | [ ] |
| `PKG-05` | Squirrel 零锁冲突共存 | 同机同时启用 Squirrel 与 RimeGlass，交替在中英文场景快速切换输入 | RimeGlass 使用 `~/Library/Application Support/RimeGlass/Rime/`，与 `~/Library/Rime` 物理隔离，无 `*.userdb/LOCK` 锁死或串词库现象 | [ ] |
| `PKG-06` | 安全卸载 | 运行 `./Scripts/uninstall.sh`（默认保留数据）及 `--purge-user-data` | 输入源停用，`/Library/Input Methods/RimeGlass.app` 移除，pkg receipt 清理；默认模式下个人词库与设置保留 | [ ] |

---

## 2. Liquid Glass 候选窗与系统无障碍适配

| 用例编号 | 检查场景 | 操作步骤 | 预期结果 | 状态 |
| :--- | :--- | :--- | :--- | :--- |
| `UI-01` | 默认横向胶囊与弹簧选框 | 连续键入拼音并按方向键 / `Tab` 移动高亮 | `NSGlassEffectContainerView` + `NSGlassEffectView` 无闪烁重采样，高亮选中胶囊具备柔和弹簧滑块动效 | [ ] |
| `UI-02` | 多行网格展开与 2D 选词 | 点击底部展开按钮或按展开快捷键切换至 5 列多行网格 | 支持按 `candidate_list_from_index` 分页展示、2D 方向键移动、滚轮翻页及绝对索引点击选词 | [ ] |
| `UI-03` | 纵向列表与窗内编码开关 | 切换候选窗为纵向列表模式，并开关“在候选窗内显示 Preedit” | Preedit 顶栏与候选项对齐自然，切换全局或单应用覆盖时零重启实时生效 | [ ] |
| `UI-04` | 右键删词与交互操作 | 鼠标悬停候选项、滚轮翻页、左键选词、右键删除用户自造词 | 悬停态与点击选词准确，右键成功调用引擎删词接口移除自造词 | [ ] |
| `UI-05` | Caret 旁状态胶囊（Status Pill HUD） | 触发中英切换、全半角切换或词库部署完成事件 | 光标附近浮现克制的液态玻璃状态胶囊并在短时后平滑淡出 | [ ] |
| `UI-06` | 降低透明度（Reduce Transparency） | 开启 `系统设置 → 辅助功能 → 显示 → 降低透明度` | 候选窗与 HUD 自动切换为清晰易读的高对比不透明背板，无文字对比度塌陷 | [ ] |
| `UI-07` | 减弱动态效果（Reduce Motion） | 开启 `系统设置 → 辅助功能 → 动态效果 → 减弱动态效果` | 弹簧缩放、滑块弹性与展开动效平滑退化为无位移瞬切或轻淡入 | [ ] |
| `UI-08` | Squirrel 皮肤兼容 | 在“外观与材质”中粘贴或导入含 `abgr`/`argb`/`rgba` 的经典 Squirrel `color_scheme` | 在“玻璃融色（GlassTint）”与“忠实还原（Faithful）”双模式下色值与背景均准确呈现 | [ ] |

---

## 3. 重点宿主应用与系统场景兼容性

| 宿主环境 | 光标定位 (`firstRect`) | 行内 / 窗内 Preedit | 自动空格 (`AutoSpacer`) & 应用规则 (`AppRuleEngine`) | 全屏 / 多显示器边界 | 状态 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Safari** | 地址栏、网页表单、富文本区紧贴光标下方 | 默认行内 Preedit 提交无残留字符 | 中英混排自动补 1 个半角空格，URL / 路径前缀跳过加空格 | 多屏跨边界自动夹紧，不飞出屏幕 | [ ] |
| **Notes（备忘录）** | 标题、正文、列表与表格内定位准确 | 行内拼音与选词替换无闪跳 | 中文与英文词之间精准插入单空格，标点处不插空格 | 全屏分屏（Split View）下候选窗正确浮于顶部窗口层级 | [ ] |
| **Xcode** | 代码编辑器注释行与字符串字面量定位准确 | 配合代码补全弹窗时不抢占焦点 | 默认代码编辑器规则支持按需默认英文或静默自动空格 | 全屏工作区与副屏显示器无飘飞 | [ ] |
| **VS Code (Electron)** | 编辑器内部及底部集成终端定位（或安全坐标回退）无卡顿 | 建议对 Electron 启用稳定的窗内编码或安全坐标缓存 | 默认编辑器/终端规则切换准确 | 高刷新率缩放屏坐标无缩放偏差 | [ ] |
| **Google Chrome / 通用 Electron** | Omnibox 与复杂 DOM（如 Notion / Slack）遇到慢返回 `firstRect` 时无主线程卡死 | 提交与取消组合输入不丢字 | URL 栏输入网址不误插空格 | 全屏视频退出及唤醒 Spotlight 不触发闪灭竞态 | [ ] |
| **Ghostty / Terminal / iTerm2** | 终端光标下方正常跟随 | 默认配置自动切至英文输入 | 终端默认静默 `AutoSpacer`，Vim 下按 `Esc` 同步自动切回英文 | 全屏空间下窗口层级高于终端窗口 | [ ] |
| **Spotlight / Raycast** | 唤起后切换或直接输入无候选窗残影（`activationEpoch` 守卫生效） | ESC 退出搜索栏即自动收起候选窗 | 从中文应用切至 Spotlight 后状态独立不污染原应用 | 始终居于聚焦面板最前层 | [ ] |
| **密码输入框 (`SecureEventInput`)** | 系统接管安全输入时自动让出 | 不截获密码键位 | `IsSecureEventInputEnabled()` 检测直接静默，绝不记录上下文缓冲 | — | [ ] |
| **全屏 Space 切换与休眠唤醒** | 在多个全屏应用与桌面 Space 间快速三指滑动 | 切出应用自动终止或隔离残留组合键 | 从休眠唤醒后首次按键响应低于一帧 | `NSPanel` `.canJoinAllSpaces` + `.fullScreenAuxiliary` 表现正常 | [ ] |

---

## 4. 按键人体工学、词库引擎、模型中心与自动更新

| 用例编号 | 检查场景 | 操作步骤 | 预期结果 | 状态 |
| :--- | :--- | :--- | :--- | :--- |
| `ENG-01` | 左/右 Shift 短按与组合键保护 | 分别轻点左/右 Shift；随后快速连击 `Shift+A` 等大写组合键 | 单击按设定切换中英或提交上屏；任意 `Shift+字母/鼠标` 组合操作零误触发 | [ ] |
| `ENG-02` | 大体积模型按需下载与异步部署 | 在“方案与词库”下载 `.gram` / `predict.db`，观察部署期间快速打字 | 下载完成后校验 SHA-256、通过 `RimeYamlPatcher` 安全写入自定义 YAML 补丁（保留注释）；异步部署期间按键保持透传不卡死宿主应用 | [ ] |
| `ENG-03` | Rime 用户词库同步 | 配置 iCloud Drive / Git 同步目录并点击“立即同步词库” | 正确更新 `installation.yaml` 同步路径并完成 `RimeSyncUserData`，反馈同步结果与时间戳 | [ ] |
| `UPD-01` | Sparkle 2 Appcast 检查与通道过滤 | 在“同步与更新”分别选择 Stable 与 Beta 通道点击“检查更新…” | 准确解析 `appcast.xml`，按语义化版本与构建号比较版本，`stable` 过滤测试版本 | [ ] |
| `CLI-01` | 安装器 CLI 辅助参数验证 | 在终端执行 `"/Library/Input Methods/RimeGlass.app/Contents/MacOS/RimeGlass" --version` | 立即输出版本号并退出码为 `0`，不拉起常驻 GUI 进程 | [ ] |
