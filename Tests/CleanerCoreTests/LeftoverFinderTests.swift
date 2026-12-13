import Foundation
import Testing
@testable import CleanerCore

@Suite struct LeftoverFinderTests {
    let fixture = Fixture()

    func found(_ folders: [String], installed: Set<String> = [], running: [RunningApp] = [],
               root: String = "Library/Application Support") throws -> [String] {
        for folder in folders { try fixture.file("\(root)/\(folder)/data") }
        let context = CleanerContext(
            home: fixture.home, now: { Date() }, freeBytes: { 0 }, findTool: { _ in nil },
            run: { _, _ in CommandResult(status: 0, output: "") },
            runningApps: { running }, processCommands: { [] })
        let finder = LeftoverFinder(context: context, installedIDs: installed, isInstalled: { installed.contains($0) })
        return finder.find().map(\.url.lastPathComponent).sorted()
    }

    @Test func findsSupportFolderOfRemovedApp() throws {
        #expect(try found(["com.gone.App"]) == ["com.gone.App"])
    }

    @Test func ignoresInstalledAppleSelfAndRunning() throws {
        let running = RunningApp(bundleID: "org.busy.Tool", name: "Tool")
        let names = ["io.here.App", "com.apple.thing", "local.maccleaner", "org.busy.Tool"]
        #expect(try found(names, installed: ["io.here.App"], running: [running]).isEmpty)
    }

    @Test func ignoresSameVendorHelpers() throws {
        let names = ["com.microsoft.VSCode.ShipIt", "com.Microsoft.other"]
        #expect(try found(names, installed: ["com.microsoft.VSCode"]).isEmpty)
    }

    @Test func ignoresPlainNames() throws {
        #expect(try found(["Code", "Google", "some.app", "zz.too.many"]).isEmpty)
    }

    @Test func stripsSavedStateSuffix() throws {
        let root = "Library/Saved Application State"
        #expect(try found(["com.gone.App.savedState", "com.here.App.savedState"], installed: ["com.here.App"], root: root)
                == ["com.gone.App.savedState"])
    }
}
