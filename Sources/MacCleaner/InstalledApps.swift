import AppKit
import CleanerCore

extension LeftoverFinder {
    static func live() -> LeftoverFinder {
        LeftoverFinder(context: .live(), installedIDs: installedBundleIDs(),
                       isInstalled: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil })
    }

    /// Bundle IDs of every app, including the helpers and extensions inside them.
    private static func installedBundleIDs() -> Set<String> {
        let folders = [URL(filePath: "/Applications"), URL(filePath: "/System/Applications"),
                       URL.homeDirectory.appending(path: "Applications")]
        var ids: Set<String> = []
        for folder in folders {
            let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
            while let url = walker?.nextObject() as? URL {
                // Xcode's toolchains and app resources are huge and hold no helpers.
                if ["Developer", "Resources"].contains(url.lastPathComponent) {
                    walker?.skipDescendants()
                } else if ["app", "appex", "xpc"].contains(url.pathExtension), let id = Bundle(url: url)?.bundleIdentifier {
                    ids.insert(id)
                }
            }
        }
        return ids
    }
}
