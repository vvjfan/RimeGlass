import AppKit
import RimeGlassBridge
import RimeGlassCore
import SwiftUI

@MainActor
struct SchemaAndModelsSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var schemas: [RimeSchemaInfo] = []
    @State private var selectedPrimarySchemaID: String = "rime_ice"
    @State private var existingSchemaListIDs: [String] = []
    @State private var pageSize: Int = 5
    @State private var existingDefaultCustomYaml: String?
    @State private var isDeploying = false
    @State private var deployFeedback: (isError: Bool, message: String)?
    @State private var showSquirrelImportAlert = false
    @State private var importFeedback: (isError: Bool, message: String)?

    var body: some View {
        ScrollView {
            VStack(spacing: LiquidGlassTokens.Space.s4) {
                schemaSection
                yamlPatchPreviewSection
                modelsSection
                quickActionsSection
            }
            .frame(maxWidth: LiquidGlassTokens.Window.contentMaxWidth)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LiquidGlassTokens.Space.s5)
            .padding(.vertical, LiquidGlassTokens.Space.s4)
        }
        .onAppear {
            loadState()
        }
        .alert("从 Squirrel (~/Library/Rime) 导入配置与词库？", isPresented: $showSquirrelImportAlert) {
            Button("取消", role: .cancel) {}
            Button("确认导入") {
                performSquirrelImport()
            }
        } message: {
            Text("请先从系统输入法菜单切出 Squirrel（鼠须管），避免 LevelDB 用户词库锁竞争。导入将一次性单向复制不冲突的配置与词库到 RimeGlass 独立目录，不会修改原有 Squirrel 目录。")
        }
    }

    private var schemaSection: some View {
        LiquidGlassSectionCard("已部署输入方案", systemImage: "character.book.closed") {
            LiquidGlassStatusPill("共 \(schemas.count) 个方案", dotColor: schemas.isEmpty ? LiquidGlassTokens.Accent.amber : LiquidGlassTokens.Accent.emerald)
        } content: {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s3) {
                if schemas.isEmpty {
                    HStack(spacing: LiquidGlassTokens.Space.s3) {
                        Image(systemName: "tray")
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("暂未读取到已部署方案")
                                .font(.system(size: 13, weight: .medium))
                            Text("可点击右侧“刷新列表”或“重新部署词库”同步 Rime 引擎方案。")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        LiquidGlassGroup {
                            Button("刷新列表") {
                                refreshSchemas()
                            }
                            .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                        }
                    }
                    .padding(.vertical, 4)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(schemas.enumerated()), id: \.element.id) { index, schema in
                            if index > 0 {
                                LiquidGlassHairlineDivider(horizontalInset: 10)
                            }
                            let isPrimary = selectedPrimarySchemaID == schema.id
                            HStack(spacing: 10) {
                                Image(systemName: isPrimary ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 14))
                                    .foregroundStyle(isPrimary ? LiquidGlassTokens.Accent.blue : .secondary)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(schema.name)
                                        .font(.system(size: 13, weight: isPrimary ? .semibold : .medium))
                                    Text(schema.id)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if isPrimary {
                                    LiquidGlassMicroBadge("首选方案")
                                } else {
                                    Button("设为首选") {
                                        selectedPrimarySchemaID = schema.id
                                    }
                                    .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                                }
                            }
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedPrimarySchemaID = schema.id
                            }
                        }
                    }
                }

                LiquidGlassHairlineDivider()

                Stepper(value: $pageSize, in: 5...9) {
                    HStack {
                        Text("每页候选词数量 (menu/page_size)")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("\(pageSize) 项")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                LiquidGlassHairlineDivider()

                HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                    LiquidGlassGroup(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                        HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                            Button("写入安全补丁并部署") {
                                applyYamlPatchAndDeploy()
                            }
                            .buttonStyle(LiquidGlassActionButtonStyle(.prominent))
                            .disabled(isDeploying)

                            Button {
                                triggerDeploy()
                            } label: {
                                HStack(spacing: 6) {
                                    if isDeploying {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                                    Text(isDeploying ? "正在部署…" : "重新部署词库")
                                }
                            }
                            .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                            .disabled(isDeploying)
                        }
                    }

                    Spacer()

                    LiquidGlassGroup {
                        Button("刷新方案列表") {
                            refreshSchemas()
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                        .disabled(isDeploying)
                    }
                }

                if let feedback = deployFeedback {
                    Label(feedback.message, systemImage: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(feedback.isError ? LiquidGlassTokens.Accent.amber : LiquidGlassTokens.Accent.emerald)
                }
            }
        }
    }

    private var yamlPatchPreviewSection: some View {
        LiquidGlassSectionCard("default.custom.yaml 安全补丁预览（RimeYamlPatcher）", systemImage: "doc.text.magnifyingglass") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2) {
                Text("仅替换 `# >>> RimeGlass Managed` 托管块，完整保留您手写的注释与其他自定义规则。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                let codeShape = RoundedRectangle(cornerRadius: LiquidGlassTokens.Radius.md, style: .continuous)
                ScrollView {
                    Text(patchPreviewText)
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(10)
                }
                .frame(minHeight: 110, maxHeight: 165)
                .background(Color.black.opacity(colorScheme == .dark ? 0.30 : 0.04), in: codeShape)
                .overlay(
                    codeShape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.28 : 0.09), lineWidth: 0.5)
                )
            }
        }
    }

    private var modelsSection: some View {
        LiquidGlassSectionCard("按需下载增强模型（语法模型 / 词后联想）", systemImage: "arrow.down.circle") {
            if let manager = AppDelegate.shared?.modelDownloadManager {
                if manager.models.isEmpty {
                    Text("当前清单未包含可下载模型。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(manager.models.enumerated()), id: \.element.id) { index, model in
                            if index > 0 {
                                LiquidGlassHairlineDivider()
                                    .padding(.vertical, 6)
                            }
                            modelCard(model: model, manager: manager)
                        }
                    }
                }
            } else {
                Text("模型下载管理器将在应用初始化完成后可用。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func modelCard(model: DownloadableModel, manager: ModelDownloadManager) -> some View {
        let state = manager.states[model.id] ?? .notInstalled

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.displayName)
                        .font(.system(size: 13.5, weight: .semibold))
                    HStack(spacing: 8) {
                        Text(model.filename)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text(ByteCountFormatter.string(fromByteCount: model.sizeBytes, countStyle: .file))
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(model.license)
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                    }
                }

                Spacer()

                sha256Badge(for: model, state: state)
            }

            switch state {
            case .notInstalled:
                HStack {
                    Text("点击下载后将流式校验 SHA-256，并自动写入 rime_ice.custom.yaml。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    LiquidGlassGroup {
                        Button("下载并启用") {
                            manager.downloadAndInstall(model)
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.prominent))
                    }
                }

            case .downloading(let progress):
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: min(max(progress, 0), 1))
                    HStack {
                        Text("正在下载并准备校验 SHA-256…")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(min(max(progress, 0), 1) * 100))%")
                            .font(.system(size: 11.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

            case .installed(let enabled):
                HStack(spacing: 12) {
                    Toggle("在方案中启用", isOn: Binding(
                        get: {
                            MainActor.assumeIsolated {
                                if case .installed(let currentEnabled) = AppDelegate.shared?.modelDownloadManager.states[model.id] {
                                    return currentEnabled
                                }
                                return enabled
                            }
                        },
                        set: { newValue in
                            MainActor.assumeIsolated {
                                AppDelegate.shared?.modelDownloadManager.setEnabled(newValue, for: model)
                            }
                        }
                    ))
                    .toggleStyle(.switch)
                    .font(.system(size: 12.5, weight: .medium))

                    Spacer()

                    LiquidGlassGroup {
                        Button(role: .destructive) {
                            manager.remove(model)
                        } label: {
                            Label("删除模型", systemImage: "trash")
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.destructive))
                    }
                }

            case .failed(let errorMessage):
                HStack(spacing: 10) {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(LiquidGlassTokens.Accent.coral)
                        .lineLimit(2)
                    Spacer()
                    LiquidGlassGroup {
                        Button("重试下载") {
                            manager.downloadAndInstall(model)
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func sha256Badge(for model: DownloadableModel, state: ModelDownloadManager.ModelInstallState) -> some View {
        let isDynamicHash = model.sha256 == "verify-on-download"
        let shortDigest = isDynamicHash ? "SHA-256 动态校验" : "SHA-256: \(model.sha256.prefix(10))…"

        switch state {
        case .installed:
            LiquidGlassMicroBadge(isDynamicHash ? "SHA-256 已记录" : "SHA-256 已校验")
        case .failed:
            LiquidGlassMicroBadge(
                "校验失败",
                tint: LiquidGlassTokens.Accent.coral.opacity(0.45),
                solidFallback: LiquidGlassTokens.Accent.coral
            )
        case .downloading:
            LiquidGlassStatusPill("下载校验中", dotColor: LiquidGlassTokens.Accent.blue)
        case .notInstalled:
            LiquidGlassStatusPill(shortDigest, dotColor: Color.secondary.opacity(0.6))
        }
    }

    private var quickActionsSection: some View {
        LiquidGlassSectionCard("目录与迁移工具", systemImage: "folder.badge.gearshape") {
            VStack(alignment: .leading, spacing: LiquidGlassTokens.Space.s2) {
                LiquidGlassGroup(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                    HStack(spacing: LiquidGlassTokens.Glass.groupSpacing) {
                        Button {
                            let dir = AppDelegate.rimeUserDataDir
                            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(dir)
                        } label: {
                            Label("打开 Rime 用户目录", systemImage: "folder")
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))

                        Button {
                            showSquirrelImportAlert = true
                        } label: {
                            Label("从 Squirrel (~/Library/Rime) 导入…", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(LiquidGlassActionButtonStyle(.secondary))
                        .disabled(isDeploying)
                    }
                }

                if let importFeedback {
                    Label(importFeedback.message, systemImage: importFeedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(importFeedback.isError ? LiquidGlassTokens.Accent.amber : LiquidGlassTokens.Accent.emerald)
                }
            }
        }
    }

    private var patchPreviewText: String {
        var entries: [(key: String, yamlValue: String)] = [
            ("menu/page_size", "\(pageSize)")
        ]
        var keysToDeduplicate: Set<String> = ["menu/page_size", "schema_list/@0/schema"]

        if existingSchemaListIDs.isEmpty {
            entries.append(("schema_list/@0/schema", selectedPrimarySchemaID))
        } else {
            var ordered = existingSchemaListIDs.filter { $0 != selectedPrimarySchemaID }
            ordered.insert(selectedPrimarySchemaID, at: 0)
            let flowArray = "[\(ordered.map { "{schema: \($0)}" }.joined(separator: ", "))]"
            entries.append(("schema_list", flowArray))
            keysToDeduplicate.insert("schema_list")
        }

        let cleanedExisting = sanitizedYamlForManagedKeys(
            existingDefaultCustomYaml,
            managedKeys: keysToDeduplicate
        )
        return RimeYamlPatcher.applyManagedPatch(
            existingYaml: cleanedExisting,
            managedEntries: entries
        )
    }

    private func loadState() {
        refreshSchemas()
        loadDefaultCustomYaml()
        AppDelegate.shared?.modelDownloadManager.refreshInstalledStates()
    }

    private func refreshSchemas() {
        let loaded = RimeEngine.shared.schemaList()
        schemas = loaded
        if !loaded.isEmpty && !loaded.contains(where: { $0.id == selectedPrimarySchemaID }) {
            selectedPrimarySchemaID = loaded[0].id
        }
    }

    private func loadDefaultCustomYaml() {
        let url = AppDelegate.rimeUserDataDir.appendingPathComponent("default.custom.yaml", isDirectory: false)
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            existingDefaultCustomYaml = nil
            existingSchemaListIDs = []
            return
        }
        existingDefaultCustomYaml = content

        if let parsedPageSize = extractScalarValue(forKey: "menu/page_size", in: content),
           let size = Int(parsedPageSize), (5...9).contains(size) {
            pageSize = size
        }

        let parsedList = extractSchemaList(in: content)
        existingSchemaListIDs = parsedList

        if let managedPrimary = extractScalarValue(forKey: "schema_list/@0/schema", in: content),
           !managedPrimary.isEmpty {
            selectedPrimarySchemaID = managedPrimary
        } else if let firstSchema = parsedList.first {
            selectedPrimarySchemaID = firstSchema
        }
    }

    private func sanitizedYamlForManagedKeys(_ yaml: String?, managedKeys: Set<String>) -> String? {
        guard let yaml else { return nil }
        var inManagedBlock = false
        var skippingUnmanagedSchemaList = false
        var filtered: [String] = []

        for line in yaml.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == RimeYamlPatcher.beginMarker {
                inManagedBlock = true
                skippingUnmanagedSchemaList = false
                filtered.append(line)
                continue
            }
            if trimmed == RimeYamlPatcher.endMarker {
                inManagedBlock = false
                filtered.append(line)
                continue
            }

            if !inManagedBlock {
                if skippingUnmanagedSchemaList {
                    if trimmed.hasPrefix("-") {
                        continue
                    }
                    if trimmed.isEmpty || trimmed.hasPrefix("#") {
                        filtered.append(line)
                        continue
                    }
                    skippingUnmanagedSchemaList = false
                }

                if let colon = trimmed.firstIndex(of: ":") {
                    let rawKey = String(trimmed[..<colon])
                        .trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    if managedKeys.contains(rawKey) {
                        if rawKey == "schema_list" {
                            let rest = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                            if rest.isEmpty {
                                skippingUnmanagedSchemaList = true
                            }
                        }
                        continue
                    }
                }
            }
            filtered.append(line)
        }
        return filtered.joined(separator: "\n")
    }

    private func extractScalarValue(forKey key: String, in yaml: String) -> String? {
        for line in yaml.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#"),
                  let colon = trimmed.firstIndex(of: ":") else {
                continue
            }
            let rawKey = String(trimmed[..<colon])
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if rawKey == key {
                return String(trimmed[trimmed.index(after: colon)...])
                    .trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
        }
        return nil
    }

    private func extractSchemaList(in yaml: String) -> [String] {
        var result: [String] = []
        var inSchemaList = false
        for line in yaml.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            if trimmed.hasPrefix("schema_list:") {
                let rest = String(trimmed.dropFirst("schema_list:".count)).trimmingCharacters(in: .whitespaces)
                if rest.hasPrefix("[") {
                    for chunk in rest.components(separatedBy: "schema:").dropFirst() {
                        let candidate = chunk
                            .components(separatedBy: CharacterSet(charactersIn: "},]"))
                            .first?
                            .trimmingCharacters(in: .whitespaces)
                            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'")) ?? ""
                        if !candidate.isEmpty && !result.contains(candidate) {
                            result.append(candidate)
                        }
                    }
                    inSchemaList = false
                } else {
                    inSchemaList = true
                }
                continue
            }
            if inSchemaList {
                if trimmed.hasPrefix("- schema:") {
                    let schemaID = String(trimmed.dropFirst("- schema:".count))
                        .trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    if !schemaID.isEmpty && !result.contains(schemaID) {
                        result.append(schemaID)
                    }
                } else if !trimmed.hasPrefix("-") {
                    inSchemaList = false
                }
            }
        }
        return result
    }

    private func applyYamlPatchAndDeploy() {
        let url = AppDelegate.rimeUserDataDir.appendingPathComponent("default.custom.yaml", isDirectory: false)
        do {
            try FileManager.default.createDirectory(at: AppDelegate.rimeUserDataDir, withIntermediateDirectories: true)
            let patched = patchPreviewText
            try Data(patched.utf8).write(to: url, options: .atomic)
            existingDefaultCustomYaml = patched
            existingSchemaListIDs = extractSchemaList(in: patched)
            triggerDeploy()
        } catch {
            deployFeedback = (true, "写入 default.custom.yaml 失败：\(error.localizedDescription)")
        }
    }

    private func triggerDeploy() {
        isDeploying = true
        deployFeedback = nil
        Task { @MainActor in
            let success = await deployWorkspaceAsync()
            isDeploying = false
            if success {
                refreshSchemas()
                deployFeedback = (false, "词库与方案部署成功。")
            } else {
                deployFeedback = (true, "部署未完成或发生异常，请检查 Logs 目录日志。")
            }
        }
    }

    private func deployWorkspaceAsync() async -> Bool {
        await withCheckedContinuation { continuation in
            RimeEngine.shared.deployWorkspaceAsync { success in
                continuation.resume(returning: success)
            }
        }
    }

    private func performSquirrelImport() {
        do {
            let copiedCount = try RimeBootstrapService.importFromSquirrel(into: AppDelegate.rimeUserDataDir)
            loadDefaultCustomYaml()
            if copiedCount > 0 {
                importFeedback = (false, "已成功从 Squirrel 导入 \(copiedCount) 个文件，正在重新部署词库…")
                triggerDeploy()
            } else {
                importFeedback = (false, "未检测到新增或可导入的文件（已有用户配置已保留）。")
            }
        } catch {
            importFeedback = (true, "从 Squirrel 导入失败：\(error.localizedDescription)")
        }
    }
}
