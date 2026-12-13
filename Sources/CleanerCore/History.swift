import Foundation

public struct HistoryEntry: Codable, Sendable, Equatable {
    public let date: Date
    public let ruleID: String
    public let path: String
    public let bytes: Int64
    /// True when the item only moved to the Trash, so no space was freed yet.
    public let movedToTrash: Bool

    public init(date: Date, ruleID: String, path: String, bytes: Int64, movedToTrash: Bool = false) {
        self.date = date
        self.ruleID = ruleID
        self.path = path
        self.bytes = bytes
        self.movedToTrash = movedToTrash
    }
}

/// An append-only log, one JSON object per line.
public struct History: Sendable {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func append(_ entry: HistoryEntry) throws {
        var line = try JSONEncoder().encode(entry)
        line.append(0x0A)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) {
            try line.write(to: file)
            return
        }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        // A write cut off by a full disk leaves no newline; do not append onto it.
        if end > 0 {
            let reader = try FileHandle(forReadingFrom: file)
            defer { try? reader.close() }
            try reader.seek(toOffset: end - 1)
            if try reader.read(upToCount: 1) != Data([0x0A]) { line.insert(0x0A, at: 0) }
        }
        try handle.write(contentsOf: line)
    }

    /// Lines that do not parse (for example, cut off by a full disk) are ignored.
    public func entries() throws -> [HistoryEntry] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let decoder = JSONDecoder()
        return try Data(contentsOf: file).split(separator: 0x0A)
            .compactMap { try? decoder.decode(HistoryEntry.self, from: $0) }
    }

    public func freed(since date: Date) throws -> Int64 {
        try entries().filter { $0.date >= date && !$0.movedToTrash }.reduce(0) { $0 + $1.bytes }
    }
}
