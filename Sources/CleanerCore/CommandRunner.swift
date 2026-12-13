import Foundation

public struct CommandTimeout: Error {}

/// Finds developer tools. A login app does not get the shell's PATH.
public enum ToolLocator {
    public static let systemFolders = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]

    public static func find(_ name: String, home: URL, systemFolders: [String] = systemFolders) -> URL? {
        let nodeVersions = home.appending(path: ".nvm/versions/node")
        let newestFirst = ((try? FileManager.default.contentsOfDirectory(atPath: nodeVersions.path)) ?? [])
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        let folders = [home.appending(path: ".local/bin").path] + systemFolders
            + newestFirst.map { nodeVersions.appending(path: "\($0)/bin").path }
        return folders.map { URL(filePath: $0).appending(path: name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}

public enum CommandRunner {
    /// Runs a tool directly, never through a shell, and kills it after `timeout`.
    public static func run(_ tool: URL, _ arguments: [String], timeout: Duration = .seconds(600)) async throws -> CommandResult {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        // pnpm writes a temp file here to locate its store, so "/" does not work.
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        var environment = ProcessInfo.processInfo.environment
        // npm and pnpm are node scripts, so their own folder has to be on the PATH.
        environment["PATH"] = "\(tool.deletingLastPathComponent().path):/opt/homebrew/bin:/usr/bin:/bin"
        environment["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        environment["LANG"] = "en_US.UTF-8" // CocoaPods needs it.
        // Otherwise `brew cleanup` also uninstalls formulae nothing depends on.
        environment["HOMEBREW_NO_AUTOREMOVE"] = "1"
        // uv refuses to clean while one of its programs runs. Do not stall the run on that.
        environment["UV_LOCK_TIMEOUT"] = "30"
        process.environment = environment

        // Output goes to a file so a chatty tool can never block on a full pipe.
        // With a completely full disk the output is dropped and the tool still runs.
        let log = FileManager.default.temporaryDirectory.appending(path: "maccleaner-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: log) }
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let sink = (try? FileHandle(forWritingTo: log)) ?? .nullDevice
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = sink
        process.standardError = sink

        try process.run()
        defer { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }

        let deadline = ContinuousClock.now + timeout
        while process.isRunning {
            if ContinuousClock.now >= deadline {
                // Listed first: once the parent exits, its children can no longer be found.
                let family = [process.processIdentifier] + descendants(of: process.processIdentifier)
                for pid in family { kill(pid, SIGTERM) }
                try? await Task.sleep(for: .seconds(1))
                for pid in family { kill(pid, SIGKILL) }
                throw CommandTimeout()
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        let output = (try? String(decoding: Data(contentsOf: log), as: UTF8.self)) ?? ""
        return CommandResult(status: process.terminationStatus, output: output)
    }

    private static func descendants(of parent: pid_t) -> [pid_t] {
        var children = [pid_t](repeating: 0, count: 256)
        _ = proc_listchildpids(parent, &children, Int32(children.count * MemoryLayout<pid_t>.size))
        return children.filter { $0 > 0 }.flatMap { [$0] + descendants(of: $0) }
    }
}
