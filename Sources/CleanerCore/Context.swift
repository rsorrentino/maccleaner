import Foundation

public struct RunningApp: Sendable, Equatable {
    public let bundleID: String
    public let name: String

    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}

public struct CommandResult: Sendable {
    public let status: Int32
    public let output: String

    public init(status: Int32, output: String) {
        self.status = status
        self.output = output
    }
}

/// Everything the cleaner needs from the outside world, so tests can replace it.
public struct CleanerContext: Sendable {
    public var home: URL
    public var now: @Sendable () -> Date
    public var freeBytes: @Sendable () throws -> Int64
    public var findTool: @Sendable (String) -> URL?
    public var run: @Sendable (URL, [String]) async throws -> CommandResult
    public var runningApps: @Sendable () -> [RunningApp]
    /// nil when the list cannot be read, so nothing can be called unused.
    public var processCommands: @Sendable () -> [String]?

    public init(home: URL,
                now: @escaping @Sendable () -> Date,
                freeBytes: @escaping @Sendable () throws -> Int64,
                findTool: @escaping @Sendable (String) -> URL?,
                run: @escaping @Sendable (URL, [String]) async throws -> CommandResult,
                runningApps: @escaping @Sendable () -> [RunningApp],
                processCommands: @escaping @Sendable () -> [String]?) {
        self.home = home
        self.now = now
        self.freeBytes = freeBytes
        self.findTool = findTool
        self.run = run
        self.runningApps = runningApps
        self.processCommands = processCommands
    }
}
