import Foundation
import Testing
@testable import CleanerCore

@Suite struct RulesTests {
    let fixture = Fixture()

    @Test func askRulesAreExactlyTheFour() {
        #expect(Set(Rules.all.filter { $0.treatment == .ask }.map(\.id)) == ["playwright", "puppeteer", "cypress", "ollama-models"])
    }

    @Test func uvNeverForced() {
        for action in Rules.all.flatMap({ $0.gentle + $0.strong }) {
            if case .command("uv", let arguments) = action { #expect(!arguments.contains("--force")) }
        }
    }

    @Test func appCachesExcludeAskFolders() throws {
        let rule = try #require(Rules.all.first { $0.id == "app-caches" })
        guard case .deleteChildren(_, _, let excluding) = rule.gentle[0] else { Issue.record("wrong action"); return }
        #expect(excluding.contains("ms-playwright"))
        #expect(excluding.contains("Cypress"))
    }

    private func tool(_ path: String) throws {
        try fixture.file(path)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fixture.url(path).path)
    }

    @Test func findsNewestNvmNpm() throws {
        try tool(".nvm/versions/node/v9.0.0/bin/npm")
        try tool(".nvm/versions/node/v24.15.0/bin/npm")
        let found = try #require(ToolLocator.find("npm", home: fixture.home, systemFolders: []))
        #expect(found.path.hasSuffix("v24.15.0/bin/npm"))
    }

    @Test func missingToolIsNil() {
        #expect(ToolLocator.find("nope", home: fixture.home, systemFolders: []) == nil)
    }
}
