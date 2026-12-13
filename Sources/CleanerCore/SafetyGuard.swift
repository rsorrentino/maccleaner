import Foundation

public enum SafetyError: Error, Equatable {
    case outsideRoot, isRoot, protected, rootIsSymlink
}

/// Every file deletion passes through here.
public struct SafetyGuard: Sendable {
    private let home: URL

    public init(home: URL) {
        self.home = home
    }

    /// Throws unless `item` sits strictly inside `root`, `root` is a real folder
    /// under the home folder, and nothing on the way is protected.
    public func validate(_ item: URL, inside root: URL) throws {
        guard !item.pathComponents.contains(".."), !root.pathComponents.contains("..") else {
            throw SafetyError.outsideRoot
        }
        let realHome = Self.realPath(home.pathComponents)
        let homeCount = home.pathComponents.count
        let rootParts = root.pathComponents
        guard rootParts.starts(with: home.pathComponents) else { throw SafetyError.outsideRoot }

        let realRoot = Self.realPath(rootParts)
        guard realRoot == realHome + rootParts.dropFirst(homeCount) else { throw SafetyError.rootIsSymlink }

        // Only the parent is resolved: deleting a symlink removes the link, not its target.
        let itemParts = item.pathComponents
        let resolved = Self.realPath(Array(itemParts.dropLast())) + itemParts.suffix(1)
        if resolved == realRoot { throw SafetyError.isRoot }
        guard resolved.starts(with: realRoot) else { throw SafetyError.outsideRoot }

        if Self.isProtected(Array(resolved.dropFirst(realHome.count))) { throw SafetyError.protected }
    }

    private static func isProtected(_ relative: [String]) -> Bool {
        let parts = relative.map { $0.lowercased() }
        if let first = parts.first, ["documents", "desktop", "downloads", "pictures", ".ssh"].contains(first) {
            return true
        }
        if parts.count > 1, parts[0] == "library", ["keychains", "preferences", "mobile documents"].contains(parts[1]) {
            return true
        }
        return parts.contains { $0.hasPrefix("com.apple.") }
    }

    /// Resolves symlinks of the longest existing prefix; the rest is kept as written.
    private static func realPath(_ components: [String]) -> [String] {
        var existing = components
        var missing: [String] = []
        while !existing.isEmpty {
            if let resolved = realpath(NSString.path(withComponents: existing), nil) {
                defer { free(resolved) }
                return (String(cString: resolved) as NSString).pathComponents + missing
            }
            missing.insert(existing.removeLast(), at: 0)
        }
        return missing
    }
}
