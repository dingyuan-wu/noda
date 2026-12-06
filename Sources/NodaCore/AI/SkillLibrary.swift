import Foundation

/// Persists custom `SKILL.md` skills in `~/Documents/Noda/Skills/` and supports importing local agent skills.
public final class SkillLibrary: Sendable {
    public let skillsDirectory: URL

    public init(skillsDirectory: URL? = nil) {
        if let skillsDirectory {
            self.skillsDirectory = skillsDirectory
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents")
            self.skillsDirectory = docs
                .appendingPathComponent("Noda", isDirectory: true)
                .appendingPathComponent("Skills", isDirectory: true)
        }
    }

    public func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: skillsDirectory, withIntermediateDirectories: true)
    }

    public func loadAllSkills() -> [DiagramSkill] {
        var result = DiagramSkill.builtInSkills
        let custom = loadCustomSkills()
        for item in custom {
            if let idx = result.firstIndex(where: { $0.id == item.id }) {
                result[idx] = item
            } else {
                result.append(item)
            }
        }
        return result
    }

    public func loadCustomSkills() -> [DiagramSkill] {
        try? ensureDirectory()
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: skillsDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var loaded: [DiagramSkill] = []
        for url in items {
            if url.pathExtension.lowercased() == "md" {
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    loaded.append(DiagramSkill.fromMarkdown(text, fileURL: url))
                }
            } else {
                let nested = url.appendingPathComponent("SKILL.md")
                if FileManager.default.fileExists(atPath: nested.path),
                   let text = try? String(contentsOf: nested, encoding: .utf8) {
                    loaded.append(DiagramSkill.fromMarkdown(text, fileURL: nested))
                }
            }
        }
        return loaded.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @discardableResult
    public func saveSkill(_ skill: DiagramSkill) throws -> URL {
        try ensureDirectory()
        let safeFile = skill.name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let filename = (safeFile.isEmpty ? skill.id : safeFile) + ".md"
        let targetURL = skill.sourcePath.map { URL(fileURLWithPath: $0) }
            ?? skillsDirectory.appendingPathComponent(filename)
        try skill.toMarkdown().write(to: targetURL, atomically: true, encoding: .utf8)
        return targetURL
    }

    public func deleteSkill(_ skill: DiagramSkill) throws {
        guard !skill.isBuiltIn, let path = skill.sourcePath else { return }
        try FileManager.default.removeItem(atPath: path)
    }

    /// Scans common local skill directories (`~/.claude/skills`, `~/.gemini/config/skills`) and imports `.md` / `SKILL.md` files into Noda's Skills folder.
    public func discoverExternalSkillFiles() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let roots = [
            home.appendingPathComponent(".claude/skills"),
            home.appendingPathComponent(".gemini/config/skills"),
        ]
        var found: [URL] = []
        for root in roots {
            guard let items = try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for item in items {
                let skillMD = item.appendingPathComponent("SKILL.md")
                if FileManager.default.fileExists(atPath: skillMD.path) {
                    found.append(skillMD)
                } else if item.pathExtension.lowercased() == "md" {
                    found.append(item)
                }
            }
        }
        return found
    }

    @discardableResult
    public func importSkillFile(from url: URL) throws -> DiagramSkill {
        let text = try String(contentsOf: url, encoding: .utf8)
        var skill = DiagramSkill.fromMarkdown(text, fileURL: url)
        skill.id = "imported-\(UUID().uuidString.prefix(8))"
        skill.sourcePath = nil
        let savedURL = try saveSkill(skill)
        skill.sourcePath = savedURL.path
        return skill
    }
}
