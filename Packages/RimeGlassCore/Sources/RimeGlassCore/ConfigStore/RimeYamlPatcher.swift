import Foundation

public enum RimeYamlPatcher {
    public static let beginMarker = "# >>> RimeGlass Managed"
    public static let endMarker = "# <<< RimeGlass Managed"

    /// Safely inserts or replaces only the RimeGlass-managed block inside a `*.custom.yaml` file,
    /// preserving all user comments and handwritten YAML rules outside the managed block.
    public static func applyManagedPatch(existingYaml: String?, managedEntries: [(key: String, yamlValue: String)]) -> String {
        let renderedEntries = managedEntries.map { entry in
            let formattedKey = entry.key.contains("/") || entry.key.contains(":") ? "\"\(entry.key)\"" : entry.key
            return "  \(formattedKey): \(entry.yamlValue)"
        }
        let blockLines = [beginMarker] + renderedEntries + [endMarker]
        let managedBlock = blockLines.joined(separator: "\n")

        guard let existing = existingYaml, !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "patch:\n\(managedBlock)\n"
        }

        var lines = existing.components(separatedBy: "\n")
        if lines.last == "" {
            lines.removeLast()
        }

        if let startIdx = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == beginMarker }),
           let endIdx = lines[startIdx...].firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == endMarker }) {
            lines.replaceSubrange(startIdx...endIdx, with: blockLines)
            return lines.joined(separator: "\n") + "\n"
        }

        if let patchIdx = lines.firstIndex(where: { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed == "patch:" || trimmed.hasPrefix("patch:")
        }) {
            lines.insert(contentsOf: blockLines, at: patchIdx + 1)
            return lines.joined(separator: "\n") + "\n"
        }

        lines.append("patch:")
        lines.append(contentsOf: blockLines)
        return lines.joined(separator: "\n") + "\n"
    }
}
