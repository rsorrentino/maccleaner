import Foundation
import Testing
@testable import CleanerCore

/// Records what the fake context was asked to run.
final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []
    func add(_ value: String) { lock.withLock { values.append(value) } }
    var all: [String] { lock.withLock { values } }
}

@Suite struct CleanerTests {
    let fixture = Fixture()
    let ran = Recorder()
    let trashed = Recorder()

    func context(running: [RunningApp] = [], processes: [String] = [], installed: Bool = true,
                 status: Int32 = 0, throwing: Bool = false) -> CleanerContext {
        let ran = self.ran
        return CleanerContext(
            home: fixture.home, now: { Date() }, freeBytes: { 1000 },
            findTool: { installed ? URL(filePath: "/fake/\($0)") : nil },
            run: { tool, arguments in
                ran.add(([tool.lastPathComponent] + arguments).joined(separator: " "))
                if throwing { throw CommandTimeout() }
                return CommandResult(status: status, output: "")
            },
            runningApps: { running }, processCommands: { processes })
    }

    func cleaner(_ context: CleanerContext? = nil, rules: [Rule], history: String = "history.jsonl",
                 added: @escaping @Sendable (URL) -> Date? = { _ in nil }) -> Cleaner {
        let trashed = self.trashed
        return Cleaner(context: context ?? self.context(), rules: rules, settings: Settings(),
                       history: History(file: fixture.url(history)), dateAdded: added,
                       moveToTrash: { trashed.add($0.lastPathComponent) })
    }

    func sweep(_ root: String = "Library/Caches", age: AgeRule = .untouched, id: String = "caches") -> Rule {
        let action = Action.deleteChildren(root: root, age: age, excluding: [])
        return Rule(id: id, title: id, explanation: "", gentle: [action], strong: [action])
    }

    func tool(_ name: String) -> Rule {
        let action = Action.command(tool: name, arguments: ["clean"])
        return Rule(id: name, title: name, explanation: "", gentle: [action], strong: [action])
    }

    var ask: Rule {
        Rule(id: "models", title: "m", explanation: "", treatment: .ask,
             gentle: [.delete(path: ".ollama/models")], strong: [.delete(path: ".ollama/models")])
    }

    @Test func previewDeletesNothing() async throws {
        try fixture.file("Library/Caches/old/a", age: 8 * day)
        let preview = await cleaner(rules: [sweep(), tool("uv")]).preview(level: .strong)
        #expect(preview.candidates.map(\.url.lastPathComponent) == ["old"])
        #expect(preview.commands.map(\.arguments) == [["clean"]])
        #expect(fixture.exists("Library/Caches/old/a"))
        #expect(ran.all.isEmpty)
    }

    @Test func keepsItemsYoungerThanAge() async throws {
        try fixture.file("Library/Caches/six/a", age: 6 * day)
        try fixture.file("Library/Caches/eight/a", age: 8 * day)
        let report = await cleaner(rules: [sweep()]).clean(level: .gentle)
        #expect(report.deleted == 1)
        #expect(fixture.exists("Library/Caches/six/a"))
        #expect(!fixture.exists("Library/Caches/eight"))
    }

    @Test func trashUsesDateAddedNotModified() async throws {
        for name in ["recent", "long", "unknown"] { try fixture.file(".Trash/\(name)", age: 100 * day) }
        let cleaner = cleaner(rules: [sweep(".Trash", age: .inTrash, id: "trash")], added: { url in
            switch url.lastPathComponent {
            case "recent": Date(timeIntervalSinceNow: -day)
            case "long": Date(timeIntervalSinceNow: -31 * day)
            default: nil
            }
        })
        _ = await cleaner.clean(level: .gentle)
        #expect(fixture.exists(".Trash/recent"))
        #expect(fixture.exists(".Trash/unknown"))
        #expect(!fixture.exists(".Trash/long"))
    }

    @Test func skipsRunningAppCache() async throws {
        for name in ["Google", "com.google.Chrome", "com.google.Chrome.helper", "other"] {
            try fixture.file("Library/Caches/\(name)/a", age: 8 * day)
        }
        let chrome = RunningApp(bundleID: "com.google.Chrome", name: "Google Chrome")
        _ = await cleaner(context(running: [chrome]), rules: [sweep()]).clean(level: .gentle)
        #expect(fixture.exists("Library/Caches/Google/a"))
        #expect(fixture.exists("Library/Caches/com.google.Chrome/a"))
        #expect(fixture.exists("Library/Caches/com.google.Chrome.helper/a"))
        #expect(!fixture.exists("Library/Caches/other"))
    }

    @Test func skipsItemNamedInProcessCommand() async throws {
        try fixture.file(".npm/_npx/abc/bin", age: 30 * day)
        try fixture.file(".npm/_npx/def/bin", age: 30 * day)
        let command = "node \(fixture.url(".npm/_npx/abc/bin").path)"
        _ = await cleaner(context(processes: [command]), rules: [sweep(".npm/_npx")]).clean(level: .strong)
        #expect(fixture.exists(".npm/_npx/abc/bin"))
        #expect(!fixture.exists(".npm/_npx/def"))
    }

    @Test func cleanNeverTouchesAskRules() async throws {
        try fixture.file(".ollama/models/m", age: 100 * day)
        let cleaner = cleaner(rules: [ask])
        _ = await cleaner.clean(level: .strong)
        #expect(fixture.exists(".ollama/models/m"))
        #expect(await cleaner.pending().map(\.url.lastPathComponent) == ["models"])
    }

    @Test func missingToolIsSkippedAndRunContinues() async throws {
        try fixture.file("Library/Caches/old/a", age: 8 * day)
        let report = await cleaner(context(installed: false), rules: [tool("uv"), sweep()]).clean(level: .gentle)
        #expect(report.skipped.map(\.ruleID) == ["uv"])
        #expect(report.deleted == 1)
    }

    @Test(arguments: [true, false])
    func failingCommandIsSkippedAndRunContinues(throwing: Bool) async {
        let context = context(status: 1, throwing: throwing)
        let report = await cleaner(context, rules: [tool("uv"), tool("brew")]).clean(level: .gentle)
        #expect(report.skipped.map(\.ruleID) == ["uv", "brew"])
        #expect(ran.all == ["uv clean", "brew clean"])
    }

    @Test func failureReasonShowsWhatTheToolSaid() async {
        var context = context()
        context.run = { _, _ in CommandResult(status: 2, output: "waiting\nerror: Cache is currently in-use\n") }
        let report = await cleaner(context, rules: [tool("uv")]).clean(level: .gentle)
        #expect(report.skipped.map(\.reason) == ["uv clean failed: error: Cache is currently in-use"])
    }

    @Test(arguments: [true, false])
    func keepsDerivedDataWhileXcodeWorks(gui: Bool) async throws {
        try fixture.file("Library/Developer/Xcode/DerivedData/App-abc/x", age: 8 * day)
        let xcode = RunningApp(bundleID: "com.apple.dt.Xcode", name: "Xcode")
        let context = context(running: gui ? [xcode] : [], processes: gui ? [] : ["/usr/bin/xcodebuild -scheme App"])
        let report = await cleaner(context, rules: [sweep("Library/Developer/Xcode/DerivedData", age: .any)]).clean(level: .strong)
        #expect(fixture.exists("Library/Developer/Xcode/DerivedData/App-abc/x"))
        #expect(report.skipped.count == 1)
    }

    /// Runs the real rule table, so a wrong root or age in it fails here.
    @Test func builtInRulesDeleteOnlyWhatTheyShould() async throws {
        let gone = ["Library/Caches/old", "Library/Logs/old", ".npm/_npx/old", ".Trash/old", "Library/Caches/Google/Chrome"]
        let kept = ["Library/Caches/fresh", "Library/Logs/fresh", ".npm/_npx/fresh", ".Trash/fresh",
                    "Library/Application Support/App", "Documents/d", ".ollama/models/m",
                    "Library/Caches/ms-playwright/p", "Library/Caches/JetBrains/LocalHistory",
                    "Library/Caches/pypoetry/virtualenvs", "Library/Caches/llama.cpp/model",
                    "Library/Caches/Google2/AndroidStudio2026/x"]
        for path in gone { try fixture.file("\(path)/f", age: 40 * day) }
        for path in kept { try fixture.file("\(path)/f", age: path.contains("fresh") ? day : 40 * day) }
        let cleaner = cleaner(context(installed: false), rules: Rules.all, added: { url in
            Date(timeIntervalSinceNow: url.lastPathComponent == "fresh" ? -day : -40 * day)
        })
        _ = await cleaner.clean(level: .strong)
        for path in gone { #expect(!fixture.exists("\(path)/f"), "\(path)") }
        for path in kept { #expect(fixture.exists("\(path)/f"), "\(path)") }
    }

    @Test func unknownProcessListDeletesNothing() async throws {
        try fixture.file("Library/Caches/old/a", age: 8 * day)
        var context = context()
        context.processCommands = { nil }
        _ = await cleaner(context, rules: [sweep()]).clean(level: .gentle)
        #expect(fixture.exists("Library/Caches/old/a"))
    }

    @Test func checksAgainRightBeforeDeleting() async throws {
        try fixture.file("Library/Caches/old/a", age: 8 * day)
        let calls = Recorder()
        let path = fixture.url("Library/Caches/old").path
        var context = context()
        context.processCommands = { calls.add("x"); return calls.all.count > 1 ? ["node \(path)/a"] : [] }
        _ = await cleaner(context, rules: [sweep()]).clean(level: .gentle)
        #expect(fixture.exists("Library/Caches/old/a"))
    }

    @Test func uvIsLeftAloneWhileItsProgramsRun() async {
        let running = fixture.url(".cache/uv/archive-v0/x/bin/python").path
        let report = await cleaner(context(processes: [running]), rules: [tool("uv")]).clean(level: .strong)
        #expect(ran.all.isEmpty)
        #expect(report.skipped.map(\.ruleID) == ["uv"])
    }

    @Test func failedCommandsAreLogged() async throws {
        _ = await cleaner(context(status: 1), rules: [tool("brew")]).clean(level: .gentle)
        #expect(try History(file: fixture.url("history.jsonl")).entries().map(\.path) == ["failed: brew clean"])
    }

    @Test func cutOffHistoryLineDoesNotSwallowTheNext() throws {
        let file = try fixture.file("history.jsonl", bytes: 3)
        let entry = HistoryEntry(date: Date(timeIntervalSince1970: 1), ruleID: "a", path: "p", bytes: 1)
        try History(file: file).append(entry)
        #expect(try History(file: file).entries() == [entry])
    }

    @Test func appleItemsWithoutPrefixAreKept() async throws {
        let paths = ["Library/Caches/GameKit/a", "Library/Caches/Animoji/a", "Library/Logs/Baseband/a", "Library/Logs/fsck_hfs.log"]
        for path in paths { try fixture.file(path, age: 40 * day) }
        _ = await cleaner(context(installed: false), rules: Rules.all).clean(level: .strong)
        for path in paths { #expect(fixture.exists(path), "\(path)") }
    }

    @Test func unreadableRootIsSkipped() async throws {
        try fixture.file(".Trash/a")
        let trash = fixture.url(".Trash").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: trash)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: trash) }
        let report = await cleaner(rules: [sweep(".Trash", age: .any, id: "trash")]).clean(level: .gentle)
        #expect(report.skipped.map(\.ruleID) == ["trash"])
    }

    @Test func symlinkedRootIsSkippedOnce() async throws {
        try fixture.file("Documents/a", age: 8 * day)
        try fixture.file("Documents/b", age: 8 * day)
        try fixture.link("Library/Caches", to: fixture.url("Documents"))
        let report = await cleaner(rules: [sweep()]).clean(level: .gentle)
        #expect(report.skipped.map(\.ruleID) == ["caches"])
        #expect(fixture.exists("Documents/a") && fixture.exists("Documents/b"))
    }

    @Test func historyFailureDoesNotStopCleaning() async throws {
        try fixture.file("Library/Caches/old/a", age: 8 * day)
        try FileManager.default.createDirectory(at: fixture.url("history.jsonl"), withIntermediateDirectories: true)
        let report = await cleaner(rules: [sweep()]).clean(level: .gentle)
        #expect(report.deleted == 1)
        #expect(!fixture.exists("Library/Caches/old"))
    }

    @Test func approvedItemsGoThroughGuard() async throws {
        try fixture.file(".ollama/models/m")
        try fixture.file("Documents/x")
        let cleaner = cleaner(rules: [ask])
        let outside = Candidate(ruleID: "models", url: fixture.url("Documents/x"), root: fixture.url(".ollama"), bytes: 1)
        let report = await cleaner.removeApproved(await cleaner.pending() + [outside])
        #expect(trashed.all == ["models"])
        #expect(report.deleted == 1)
        #expect(report.skipped.count == 1)
    }

    @Test func historyRoundTripAndFreedSince() throws {
        let history = History(file: fixture.url("new/history.jsonl"))
        let old = HistoryEntry(date: Date(timeIntervalSince1970: 1000), ruleID: "a", path: "p", bytes: 5)
        let new = HistoryEntry(date: Date(timeIntervalSince1970: 3000), ruleID: "a", path: "q", bytes: 7)
        let kept = HistoryEntry(date: Date(timeIntervalSince1970: 3000), ruleID: "a", path: "r", bytes: 100, movedToTrash: true)
        for entry in [old, new, kept] { try history.append(entry) }
        #expect(try history.entries() == [old, new, kept])
        #expect(try history.freed(since: Date(timeIntervalSince1970: 2000)) == 7)
    }
}
