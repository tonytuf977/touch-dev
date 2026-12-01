import Foundation

/// File-based link with the TouchDev VS Code extension (~/.touchdev), so no network port is opened.
final class VSCodeBridge {
    private let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".touchdev")
    private var stateURL: URL { dir.appendingPathComponent("vscode-state.json") }
    private var commandURL: URL { dir.appendingPathComponent("vscode-command.json") }

    init() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
    }

    /// Latest state published by the focused VS Code window, nil when the extension is missing or stale.
    func readState() -> RunState? {
        guard let data = try? Data(contentsOf: stateURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ts = json["ts"] as? Double,
              Date().timeIntervalSince1970 * 1000 - ts < 6000 else { return nil }
        return RunState(running: (json["running"] as? Bool) ?? false,
                        debugging: (json["debugging"] as? Bool) ?? false,
                        paused: (json["paused"] as? Bool) ?? false)
    }

    var isAlive: Bool { readState() != nil }

    @discardableResult
    func send(_ action: IDEAction) -> Bool {
        guard isAlive else { return false }
        let payload: [String: Any] = ["id": Int(Date().timeIntervalSince1970 * 1000), "action": action.rawValue]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return false }
        return (try? data.write(to: commandURL, options: .atomic)) != nil
    }
}

/// Best-effort run detection for JetBrains IDEs: run/debug configurations spawn child JVMs carrying IntelliJ's runtime agent.
enum JetBrainsMonitor {
    static func sample(ideProcess pid: pid_t) -> RunState {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,ppid=,command="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return RunState() }
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()

        var children: [pid_t: [(pid: pid_t, command: String)]] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let p = pid_t(parts[0]), let pp = pid_t(parts[1]) else { continue }
            children[pp, default: []].append((p, String(parts[2])))
        }

        var state = RunState()
        var queue = children[pid] ?? []
        var visited = Set<pid_t>()
        while let next = queue.popLast() {
            guard visited.insert(next.pid).inserted else { continue }
            // Run/debug JVMs are launched with IntelliJ's `-javaagent:…/idea_rt.jar=PORT:…`; the build server and
            // helper JVMs only have the jar on their classpath.
            let command = next.command
            if command.contains("idea_rt.jar=") && !command.contains("BuildMain") {
                state.running = true
                if command.contains("jdwp") { state.debugging = true }
            }
            queue += children[next.pid] ?? []
        }
        return state
    }
}
