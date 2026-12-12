import Foundation

/// Finds support folders named after apps that are no longer installed.
/// These are guesses, so they are only ever offered for approval.
public struct LeftoverFinder: Sendable {
    private let context: CleanerContext
    private let installedIDs: Set<String>
    private let isInstalled: @Sendable (String) -> Bool

    public init(context: CleanerContext, installedIDs: Set<String>, isInstalled: @escaping @Sendable (String) -> Bool) {
        self.context = context
        self.installedIDs = installedIDs
        self.isInstalled = isInstalled
    }

    private static let roots = ["Library/Application Support", "Library/Containers", "Library/Saved Application State"]
    private static let domains: Set<String> = ["com", "org", "net", "io", "app", "dev", "co", "me", "ai", "sh"]

    public func find() -> [Candidate] {
        // Helpers and updaters share their app's vendor prefix, such as com.microsoft.
        let presentVendors = Set((Array(installedIDs) + context.runningApps().map(\.bundleID)).map(Self.vendor))
        let guardian = SafetyGuard(home: context.home)
        return Self.roots.flatMap { path -> [Candidate] in
            let root = context.home.appending(path: path)
            return ((try? DiskScanner.children(of: root)) ?? []).compactMap { item in
                var id = item.lastPathComponent
                if id.hasSuffix(".savedState") { id.removeLast(".savedState".count) }
                let parts = id.lowercased().split(separator: ".").map(String.init)
                guard parts.count >= 3, Self.domains.contains(parts[0]), parts[1] != "apple",
                      !presentVendors.contains(Self.vendor(id)), !isInstalled(id),
                      (try? guardian.validate(item, inside: root)) != nil,
                      let size = try? DiskScanner.measure(item)
                else { return nil }
                return Candidate(ruleID: "leftover", url: item, root: root, bytes: size.bytes)
            }
        }
    }

    private static func vendor(_ id: String) -> String {
        id.lowercased().split(separator: ".").prefix(2).joined(separator: ".")
    }
}
