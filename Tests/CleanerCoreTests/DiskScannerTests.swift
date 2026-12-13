import Foundation
import Testing
@testable import CleanerCore

@Suite struct DiskScannerTests {
    let fixture = Fixture()

    @Test func newestChangeSeesDeepFile() throws {
        try fixture.file("tree/a/old", age: 30 * day)
        try fixture.file("tree/a/b/fresh")
        for folder in ["tree", "tree/a", "tree/a/b"] { try fixture.setAge(folder, 30 * day) }
        let result = try DiskScanner.measure(fixture.url("tree"))
        #expect(abs(result.newestChange.timeIntervalSinceNow) < 60)
    }

    @Test func measureSkipsSymlinkTargets() throws {
        try fixture.file("outside/big", bytes: 1_000_000)
        try fixture.link("tree/link", to: fixture.url("outside"))
        #expect(try DiskScanner.measure(fixture.url("tree")).bytes < 1_000_000)
        #expect(try DiskScanner.measure(fixture.url("tree/link")).bytes < 1_000_000)
    }

    @Test func measuresPlainFile() throws {
        try fixture.file("tree/one", bytes: 5000, age: 30 * day)
        let result = try DiskScanner.measure(fixture.url("tree/one"))
        #expect(result.bytes >= 5000)
        #expect(result.newestChange.timeIntervalSinceNow < -29 * day)
    }

    @Test func childrenIncludesHidden() throws {
        try fixture.file("tree/.hidden")
        try fixture.file("tree/shown")
        #expect(try Set(DiskScanner.children(of: fixture.url("tree")).map(\.lastPathComponent)) == [".hidden", "shown"])
    }
}
