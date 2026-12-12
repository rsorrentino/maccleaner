import Foundation

/// A throwaway home folder. Tests never touch the real one.
final class Fixture {
    let home: URL

    init() {
        home = FileManager.default.temporaryDirectory.appending(path: "mc-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: home) }

    func url(_ path: String) -> URL { home.appending(path: path) }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: url(path).path) }

    /// `age` is applied to the file and to every folder between it and `home`.
    @discardableResult
    func file(_ path: String, bytes: Int = 1, age: TimeInterval = 0) throws -> URL {
        let target = url(path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 7, count: bytes).write(to: target)
        var parts = path.split(separator: "/").map(String.init)
        while !parts.isEmpty {
            try setAge(parts.joined(separator: "/"), age)
            parts.removeLast()
        }
        return target
    }

    func setAge(_ path: String, _ age: TimeInterval) throws {
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: url(path).path)
    }

    @discardableResult
    func link(_ path: String, to target: URL) throws -> URL {
        let link = url(path)
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        return link
    }
}

let day: TimeInterval = 86_400
