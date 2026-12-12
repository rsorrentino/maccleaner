import Foundation
import Testing
@testable import CleanerCore

@Suite struct SafetyGuardTests {
    let fixture = Fixture()
    var guardian: SafetyGuard { SafetyGuard(home: fixture.home) }
    var caches: URL { fixture.url("Library/Caches") }

    @Test func allowsChildOfRoot() throws {
        try fixture.file("Library/Caches/foo/a")
        try guardian.validate(fixture.url("Library/Caches/foo"), inside: caches)
    }

    @Test func rejectsRootItself() throws {
        try fixture.file("Library/Caches/foo")
        #expect(throws: SafetyError.isRoot) { try guardian.validate(caches, inside: caches) }
    }

    @Test func rejectsSiblingAndDotDot() throws {
        try fixture.file("Library/Caches/foo")
        try fixture.file("Library/CachesOld/x")
        try fixture.file("Documents/x")
        #expect(throws: SafetyError.outsideRoot) { try guardian.validate(fixture.url("Library/CachesOld/x"), inside: caches) }
        #expect(throws: SafetyError.outsideRoot) {
            try guardian.validate(URL(filePath: caches.path + "/../../Documents/x"), inside: caches)
        }
    }

    @Test(arguments: [
        "Documents/x", "Desktop/x", "Downloads/x", "Pictures/x", ".ssh/id", "documents/x",
        "Library/Keychains/x", "Library/Preferences/x", "Library/Mobile Documents/x", "Library/Caches/com.apple.foo",
    ])
    func rejectsProtected(path: String) throws {
        try fixture.file(path)
        #expect(throws: SafetyError.protected) { try guardian.validate(fixture.url(path), inside: fixture.home) }
    }

    @Test func rejectsSymlinkedRoot() throws {
        try fixture.file("Documents/thesis")
        try fixture.link("Library/Caches", to: fixture.url("Documents"))
        #expect(throws: SafetyError.rootIsSymlink) { try guardian.validate(caches.appending(path: "thesis"), inside: caches) }
    }

    @Test func symlinkItemIsAllowedAsLink() throws {
        try fixture.file("Documents/thesis")
        try fixture.link("Library/Caches/link", to: fixture.url("Documents"))
        let item = caches.appending(path: "link")
        try guardian.validate(item, inside: caches)
        try FileManager.default.removeItem(at: item)
        #expect(fixture.exists("Documents/thesis"))
    }
}
