import Foundation
import Testing
@testable import CleanerCore

@Suite struct CommandRunnerTests {
    @Test func runReturnsStatusAndOutput() async throws {
        let result = try await CommandRunner.run(URL(filePath: "/bin/echo"), ["hi"])
        #expect(result.status == 0)
        #expect(result.output == "hi\n")
    }

    @Test func runKillsOnTimeout() async {
        let start = ContinuousClock.now
        await #expect(throws: CommandTimeout.self) {
            try await CommandRunner.run(URL(filePath: "/bin/sleep"), ["30"], timeout: .seconds(1))
        }
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test func limitsHowLongUvWaitsForItsLock() async throws {
        let result = try await CommandRunner.run(URL(filePath: "/usr/bin/env"), [])
        #expect(result.output.contains("UV_LOCK_TIMEOUT=30\n"))
    }

    @Test func brewNeverAutoremoves() async throws {
        let result = try await CommandRunner.run(URL(filePath: "/usr/bin/env"), [])
        #expect(result.output.contains("HOMEBREW_NO_AUTOREMOVE=1\n"))
    }

    @Test func runsInHomeFolderSoToolsCanWrite() async throws {
        let result = try await CommandRunner.run(URL(filePath: "/bin/pwd"), [])
        #expect(result.output != "/\n")
    }

    @Test func largeOutputDoesNotDeadlock() async throws {
        let result = try await CommandRunner.run(URL(filePath: "/usr/bin/seq"), ["200000"], timeout: .seconds(30))
        #expect(result.status == 0)
        #expect(result.output.hasSuffix("200000\n"))
    }
}
