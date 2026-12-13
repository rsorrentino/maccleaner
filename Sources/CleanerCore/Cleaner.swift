import Foundation

public struct Candidate: Sendable, Equatable, Identifiable {
    public let ruleID: String
    public let url: URL
    public let root: URL
    public let bytes: Int64
    public var id: URL { url }

    public init(ruleID: String, url: URL, root: URL, bytes: Int64) {
        self.ruleID = ruleID
        self.url = url
        self.root = root
        self.bytes = bytes
    }
}

public struct PlannedCommand: Sendable, Equatable {
    public let ruleID: String
    public let tool: URL
    public let arguments: [String]
    public let upToBytes: Int64
}

public struct Skip: Sendable, Equatable {
    public let ruleID: String
    public let reason: String
}

public struct Preview: Sendable {
    public var candidates: [Candidate] = []
    public var commands: [PlannedCommand] = []
    public var skipped: [Skip] = []
}

public struct Report: Sendable {
    public var freedBytes: Int64 = 0
    public var deleted = 0
    public var skipped: [Skip] = []
}

public struct Cleaner: Sendable {
    private let context: CleanerContext
    private let rules: [Rule]
    private let settings: Settings
    private let history: History
    private let dateAdded: @Sendable (URL) -> Date?
    private let moveToTrash: @Sendable (URL) throws -> Void

    public init(context: CleanerContext, rules: [Rule] = Rules.all, settings: Settings, history: History,
                dateAdded: @escaping @Sendable (URL) -> Date? = Cleaner.dateAddedToTrash,
                moveToTrash: @escaping @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) {
        self.context = context
        self.rules = rules
        self.settings = settings
        self.history = history
        self.dateAdded = dateAdded
        self.moveToTrash = moveToTrash
    }

    public static let dateAddedToTrash: @Sendable (URL) -> Date? = {
        try? $0.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate
    }

    private var autoRules: [Rule] { rules.filter { $0.treatment == .auto } }

    private func actions(_ rule: Rule, _ level: Level) -> [Action] {
        level == .gentle ? rule.gentle : rule.strong
    }

    /// What `clean` would do. Deletes and runs nothing.
    public func preview(level: Level) async -> Preview {
        var preview = Preview()
        for rule in autoRules {
            for action in actions(rule, level) {
                if case .command(let name, let arguments) = action {
                    guard let tool = context.findTool(name) else {
                        preview.skipped.append(Skip(ruleID: rule.id, reason: "\(name) is not installed"))
                        continue
                    }
                    let upTo = rule.sizePaths.reduce(Int64(0)) {
                        $0 + ((try? DiskScanner.measure(context.home.appending(path: $1)).bytes) ?? 0)
                    }
                    preview.commands.append(PlannedCommand(ruleID: rule.id, tool: tool, arguments: arguments, upToBytes: upTo))
                } else {
                    preview.candidates += candidates(rule, action, skipped: &preview.skipped)
                }
            }
        }
        return preview
    }

    /// Items waiting for approval.
    public func pending() async -> [Candidate] {
        var skipped: [Skip] = []
        return rules.filter { $0.treatment == .ask }.flatMap { rule in
            rule.strong.flatMap { candidates(rule, $0, skipped: &skipped) }
        }
    }

    public func clean(level: Level) async -> Report {
        var report = Report()
        let before = try? context.freeBytes()
        for rule in autoRules {
            for action in actions(rule, level) {
                if case .command(let name, let arguments) = action {
                    await run(name, arguments, rule: rule, report: &report)
                } else {
                    // Looked up now, never taken from an earlier preview.
                    for item in candidates(rule, action, skipped: &report.skipped) {
                        // Measuring takes a while; something may have started since.
                        if isProtectedByUse(item, rule: rule) { continue }
                        do {
                            try SafetyGuard(home: context.home).validate(item.url, inside: item.root)
                            try FileManager.default.removeItem(at: item.url)
                            report.deleted += 1
                            log(rule.id, item.url.path, item.bytes)
                        } catch {
                            report.skipped.append(Skip(ruleID: rule.id, reason: "\(item.url.lastPathComponent): \(error.localizedDescription)"))
                        }
                    }
                }
            }
        }
        if let before, let after = try? context.freeBytes() { report.freedBytes = max(0, after - before) }
        return report
    }

    /// Moves approved items to the Trash.
    public func removeApproved(_ items: [Candidate]) async -> Report {
        var report = Report()
        let guardian = SafetyGuard(home: context.home)
        for item in items {
            do {
                try guardian.validate(item.url, inside: item.root)
                try moveToTrash(item.url)
                report.deleted += 1
                log(item.ruleID, item.url.path, item.bytes, movedToTrash: true)
            } catch {
                report.skipped.append(Skip(ruleID: item.ruleID, reason: "\(item.url.lastPathComponent): \(error.localizedDescription)"))
            }
        }
        return report
    }

    private func run(_ name: String, _ arguments: [String], rule: Rule, report: inout Report) async {
        let line = ([name] + arguments).joined(separator: " ")
        guard let tool = context.findTool(name) else {
            report.skipped.append(Skip(ruleID: rule.id, reason: "\(name) is not installed"))
            return
        }
        if name == "uv" {
            let cache = context.home.appending(path: ".cache/uv/").path
            if context.processCommands()?.contains(where: { $0.contains(cache) }) != false {
                report.skipped.append(Skip(ruleID: rule.id, reason: "programs from the uv cache are running"))
                return
            }
        }
        let before = try? context.freeBytes()
        do {
            let result = try await context.run(tool, arguments)
            guard result.status == 0 else {
                log(rule.id, "failed: \(line)", 0)
                let said = result.output.split(separator: "\n").last.map(String.init) ?? "status \(result.status)"
                report.skipped.append(Skip(ruleID: rule.id, reason: "\(line) failed: \(said)"))
                return
            }
            let after = try? context.freeBytes()
            log(rule.id, line, max(0, (after ?? 0) - (before ?? after ?? 0)))
        } catch {
            log(rule.id, "failed: \(line)", 0)
            report.skipped.append(Skip(ruleID: rule.id, reason: "\(line) did not finish"))
        }
    }

    private func log(_ ruleID: String, _ path: String, _ bytes: Int64, movedToTrash: Bool = false) {
        // A full disk must not stop the cleaning that would free it.
        try? history.append(HistoryEntry(date: context.now(), ruleID: ruleID, path: path, bytes: bytes, movedToTrash: movedToTrash))
    }

    private func candidates(_ rule: Rule, _ action: Action, skipped: inout [Skip]) -> [Candidate] {
        let root: URL
        let items: [URL]
        let age: AgeRule
        switch action {
        case .command:
            return []
        case .delete(let path):
            let item = context.home.appending(path: path)
            guard FileManager.default.fileExists(atPath: item.path) else { return [] }
            (root, items, age) = (item.deletingLastPathComponent(), [item], .any)
        case .deleteChildren(let path, let ageRule, let excluding):
            if path.hasSuffix("Xcode/DerivedData"), isXcodeWorking {
                skipped.append(Skip(ruleID: rule.id, reason: "Xcode is running, DerivedData kept"))
                return []
            }
            root = context.home.appending(path: path)
            guard FileManager.default.fileExists(atPath: root.path) else { return [] }
            guard let children = try? DiskScanner.children(of: root) else {
                skipped.append(Skip(ruleID: rule.id, reason: "cannot read \(path)"))
                return []
            }
            let excluded = Set(excluding.map { $0.lowercased() })
            items = children.filter { !excluded.contains($0.lastPathComponent.lowercased()) }
            age = ageRule
        }

        let guardian = SafetyGuard(home: context.home)
        let running = context.runningApps()
        let processes = context.processCommands()
        if processes == nil, rule.treatment == .auto, age != .inTrash {
            skipped.append(Skip(ruleID: rule.id, reason: "cannot tell what is running"))
            return []
        }
        var result: [Candidate] = []
        for item in items {
            do {
                try guardian.validate(item, inside: root)
            } catch SafetyError.rootIsSymlink {
                skipped.append(Skip(ruleID: rule.id, reason: "\(root.lastPathComponent) is a link to another folder"))
                return []
            } catch {
                continue // protected items are simply never offered
            }
            if age != .inTrash, rule.treatment == .auto, isInUse(item, running: running, processes: processes ?? []) { continue }
            if holdsAndroidStudioHistory(item) { continue }
            guard let size = try? DiskScanner.measure(item), isOldEnough(item, age, newestChange: size.newestChange) else { continue }
            result.append(Candidate(ruleID: rule.id, url: item, root: root, bytes: size.bytes))
        }
        return result
    }

    private func isProtectedByUse(_ item: Candidate, rule: Rule) -> Bool {
        if item.root.lastPathComponent == ".Trash" { return false }
        if item.root.lastPathComponent == "DerivedData", isXcodeWorking { return true }
        guard let processes = context.processCommands() else { return true }
        return isInUse(item.url, running: context.runningApps(), processes: processes)
    }

    private var isXcodeWorking: Bool {
        context.runningApps().contains { $0.bundleID == "com.apple.dt.Xcode" }
            || context.processCommands()?.contains { $0.contains("xcodebuild") } != false
    }

    /// Android Studio keeps local file history inside its vendor's cache folder.
    private func holdsAndroidStudioHistory(_ item: URL) -> Bool {
        ((try? DiskScanner.children(of: item)) ?? []).contains { $0.lastPathComponent.hasPrefix("AndroidStudio") }
    }

    private func isOldEnough(_ item: URL, _ age: AgeRule, newestChange: Date) -> Bool {
        let now = context.now()
        switch age {
        case .any:
            return true
        case .untouched:
            return now.timeIntervalSince(newestChange) >= Double(settings.cacheAgeDays) * 86_400
        case .inTrash:
            guard let added = dateAdded(item) else { return false }
            return now.timeIntervalSince(added) >= Double(settings.trashAgeDays) * 86_400
        }
    }

    private func isInUse(_ item: URL, running: [RunningApp], processes: [String]) -> Bool {
        if processes.contains(where: { $0.contains(item.path) }) { return true }
        let name = item.lastPathComponent.lowercased()
        return running.contains { app in
            let id = app.bundleID.lowercased()
            let parts = id.split(separator: ".").map(String.init).filter { !["com", "org", "net", "io", "app"].contains($0) }
            return name == id || name == app.name.lowercased() || name.hasPrefix(id + ".") || parts.contains(name)
        }
    }
}
