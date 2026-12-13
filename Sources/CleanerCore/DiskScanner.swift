import Foundation

public struct Measurement: Equatable, Sendable {
    public let bytes: Int64
    public let newestChange: Date
}

public enum DiskScanner {
    private static let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .contentModificationDateKey, .isSymbolicLinkKey, .isDirectoryKey]

    /// Size and most recent change of a whole tree. Symlinks are not followed.
    /// Throws if any part cannot be read, because its age would then be unknown.
    public static func measure(_ url: URL) throws -> Measurement {
        var item = url
        item.removeAllCachedResourceValues()
        let top = try item.resourceValues(forKeys: keys)
        var bytes = Int64(top.totalFileAllocatedSize ?? 0)
        var newest = top.contentModificationDate ?? .distantFuture
        guard top.isDirectory == true, top.isSymbolicLink != true else { return Measurement(bytes: bytes, newestChange: newest) }

        var failure: Error?
        let walker = FileManager.default.enumerator(at: item, includingPropertiesForKeys: Array(keys), options: []) { _, error in
            failure = error
            return false
        }
        while let child = walker?.nextObject() as? URL {
            let values = try child.resourceValues(forKeys: keys)
            bytes += Int64(values.totalFileAllocatedSize ?? 0)
            newest = max(newest, values.contentModificationDate ?? .distantFuture)
        }
        if let failure { throw failure }
        return Measurement(bytes: bytes, newestChange: newest)
    }

    /// Direct children, hidden ones included.
    public static func children(of root: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(atPath: root.path).map { root.appending(path: $0) }
    }
}
