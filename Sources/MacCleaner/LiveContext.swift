import AppKit
import CleanerCore

extension CleanerContext {
    static func live() -> CleanerContext {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return CleanerContext(
            home: home,
            now: { Date() },
            freeBytes: {
                // Matches `df`: space that is free now, without purgeable files.
                let values = try URL(filePath: home.path).resourceValues(forKeys: [.volumeAvailableCapacityKey])
                // Unknown must not read as "0 bytes free" and start a strong clean.
                guard let free = values.volumeAvailableCapacity else { throw CocoaError(.fileReadUnknown) }
                return Int64(free)
            },
            findTool: { ToolLocator.find($0, home: home) },
            run: { try await CommandRunner.run($0, $1) },
            runningApps: {
                NSWorkspace.shared.runningApplications.compactMap { app in
                    app.bundleIdentifier.map { RunningApp(bundleID: $0, name: app.localizedName ?? $0) }
                }
            },
            processCommands: {
                let ps = Process()
                let pipe = Pipe()
                ps.executableURL = URL(filePath: "/bin/ps")
                ps.arguments = ["-axww", "-o", "command="]
                ps.standardOutput = pipe
                guard (try? ps.run()) != nil, let data = try? pipe.fileHandleForReading.readToEnd() else { return nil }
                ps.waitUntilExit()
                guard ps.terminationStatus == 0, !data.isEmpty else { return nil }
                return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
            })
    }
}
