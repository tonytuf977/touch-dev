import Foundation

struct ClaudeUsage {
    var sessionPercent: Int?
    var sessionResetsAt: Date?
    var weeklyPercent: Int?
    var weeklyResetsAt: Date?
}

/// Reads plan limits through the `codexbar` CLI (https://github.com/steipete/CodexBar).
enum ClaudeUsageProvider {
    private static let candidates = ["/opt/homebrew/bin/codexbar", "/usr/local/bin/codexbar"]

    static func fetch() -> ClaudeUsage? {
        guard let binary = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = ["usage", "--provider", "claude", "--format", "json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return parse(data)
    }

    static func parse(_ data: Data) -> ClaudeUsage? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let usage = root.first?["usage"] as? [String: Any] else { return nil }
        let iso = ISO8601DateFormatter()
        func window(_ key: String) -> (Int?, Date?) {
            guard let w = usage[key] as? [String: Any] else { return (nil, nil) }
            let pct = (w["usedPercent"] as? NSNumber).map { Int($0.doubleValue.rounded()) }
            let reset = (w["resetsAt"] as? String).flatMap { iso.date(from: $0) }
            return (pct, reset)
        }
        let (sp, sr) = window("primary")
        let (wp, wr) = window("secondary")
        return ClaudeUsage(sessionPercent: sp, sessionResetsAt: sr, weeklyPercent: wp, weeklyResetsAt: wr)
    }
}
