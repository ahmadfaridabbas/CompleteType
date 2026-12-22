import XCTest
@testable import CompleteTypeCore

final class UpdateTests: XCTestCase {
    private var dir: URL!
    private let ours = "identifier \"test.app\""
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testVersions() {
        XCTAssertTrue(Update.isNewer("1.2", than: "1.1"))
        XCTAssertTrue(Update.isNewer("1.10", than: "1.9"))
        XCTAssertTrue(Update.isNewer("1.1.1", than: "1.1"))
        for (a, b) in [("1.1", "1.1"), ("1.1.0", "1.1"), ("1.0", "1.1"), ("2.0-beta", "1.1"), ("", "1.1"), ("1..2", "1.1"), ("-2", "1.1")] {
            XCTAssertFalse(Update.isNewer(a, than: b), a)
        }
    }

    func testParse() throws {
        let page = { URL(string: "https://github.com/ahmadfaridabbas/CompleteType/releases/" + $0) }
        XCTAssertEqual(try Update.parse(latestPage: page("tag/v1.2"), current: "1.1"),
                       Release(version: "1.2", archive: page("download/v1.2/CompleteType-1.2.zip")!))
        XCTAssertNil(try Update.parse(latestPage: page("tag/v1.2"), current: "1.2"))
        XCTAssertNil(try Update.parse(latestPage: page("tag/v1.1"), current: "1.2"))
        for bad in [page("latest"), page("tag/v1.3/../../x"), page("tag/vnext"), page(""), nil,
                    URL(string: "https://example.com/releases/tag/v9")] {
            XCTAssertThrowsError(try Update.parse(latestPage: bad, current: "1.1"), "\(String(describing: bad))")
        }
    }

    @discardableResult
    private func run(_ tool: String, _ args: String...) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(filePath: tool); p.arguments = args
        p.standardError = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        return p.terminationStatus
    }
    private func makeApp(_ folder: String, _ version: String, id: String = "test.app") throws -> URL {
        let app = dir.appending(path: "\(folder)/CompleteType.app")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: app.appending(path: "Contents/Resources"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: app.path + "/Contents/MacOS/CompleteType")
        try Data("hi".utf8).write(to: app.appending(path: "Contents/Resources/a.txt"))
        let info: NSDictionary = ["CFBundleExecutable": "CompleteType", "CFBundleIdentifier": id,
                                  "CFBundlePackageType": "APPL", "CFBundleShortVersionString": version]
        try info.write(to: app.appending(path: "Contents/Info.plist"))
        XCTAssertEqual(try run("/usr/bin/codesign", "--force", "--sign", "-", app.path), 0)
        return app
    }
    private func zip(_ app: URL) throws -> URL {
        let z = dir.appending(path: "\(UUID().uuidString).zip")
        XCTAssertEqual(try run("/usr/bin/ditto", "-c", "-k", "--keepParent", app.path, z.path), 0)
        return z
    }
    private func version(_ app: URL) -> String? {
        NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }
    private func expect(_ e: UpdateError, _ archive: URL, _ v: String, _ app: URL, _ req: String, line: UInt = #line) {
        XCTAssertThrowsError(try Update.install(archive: archive, version: v, over: app, requirement: req), line: line) {
            XCTAssertEqual($0 as? UpdateError, e, line: line)
        }
        XCTAssertEqual(version(app), "1.1", "the installed app must be untouched", line: line)
    }

    func testInstallReplacesOnlyWithAGenuineIntactApp() throws {
        let app = try makeApp("installed", "1.1")
        let good = try zip(makeApp("good", "1.2"))
        expect(.signature, good, "1.2", app, "")
        expect(.signature, good, "1.2", app, "identifier \"test.app\" and certificate leaf = H\"0000000000000000000000000000000000000000\"")
        expect(.signature, try zip(makeApp("other", "1.2", id: "other.app")), "1.2", app, ours)
        expect(.wrongVersion, good, "1.3", app, ours)
        let bad = try makeApp("tampered", "1.2")
        try Data("changed".utf8).write(to: bad.appending(path: "Contents/Resources/a.txt"))
        expect(.signature, try zip(bad), "1.2", app, ours)
        let junk = dir.appending(path: "junk.zip"); try Data("not a zip".utf8).write(to: junk)
        expect(.unpack, junk, "1.2", app, ours)
        try Update.install(archive: good, version: "1.2", over: app, requirement: ours)
        XCTAssertEqual(version(app), "1.2")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.appending(path: "installed").path), ["CompleteType.app"])
    }
    func testRefusesReadOnlyPlaces() throws {
        let app = try makeApp("installed", "1.1")
        let folder = app.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        expect(.location, try zip(makeApp("good", "1.2")), "1.2", app, ours)
    }
}
