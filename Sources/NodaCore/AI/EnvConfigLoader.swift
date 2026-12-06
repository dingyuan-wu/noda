import Foundation

/// Loads optional local `.env` credentials (`./.env` and `~/.env`) at runtime without ever storing keys in source code.
public enum EnvConfigLoader {
    public static func loadDotEnv(at url: URL? = nil) -> [String: String] {
        if let url {
            return parseDotEnvFile(at: url)
        }
        // Merge ~/.env first, then allow project-local ./.env to override.
        var merged = parseDotEnvFile(
            at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".env")
        )
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".env")
        for (k, v) in parseDotEnvFile(at: cwdURL) {
            merged[k] = v
        }
        return merged
    }

    private static func parseDotEnvFile(at url: URL) -> [String: String] {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            return [:]
        }
        var result: [String: String] = [:]
        for rawLine in content.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("export ") {
                line = String(line.dropFirst("export ".count)).trimmingCharacters(in: .whitespaces)
            }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
            var value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
                if value.count >= 2 {
                    value = String(value.dropFirst().dropLast())
                }
            }
            if !key.isEmpty {
                result[key] = value
            }
        }
        return result
    }

    public static func resolvedValue(forKeys keys: [String], dotEnvURL: URL? = nil) -> String? {
        let env = ProcessInfo.processInfo.environment
        for key in keys {
            if let v = env[key], !v.isEmpty {
                return v
            }
        }
        let dotEnv = loadDotEnv(at: dotEnvURL)
        for key in keys {
            if let v = dotEnv[key], !v.isEmpty {
                return v
            }
        }
        return nil
    }
}
