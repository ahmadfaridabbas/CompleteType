import Foundation
import Security

/// A published version that can be installed.
public struct Release: Equatable, Sendable {
    public let version: String
    public let archive: URL
}

public enum UpdateError: LocalizedError, Equatable {
    case server, noArchive, unpack, signature, wrongVersion, location, replace
    public var errorDescription: String? {
        switch self {
        case .server: "The update server could not be reached. Try again later."
        case .noArchive: "The latest release has no update file. Download it from GitHub instead."
        case .unpack: "The update could not be opened. Nothing was changed."
        case .signature: "The update is not signed by CompleteType's developer, so it was discarded. Nothing was changed."
        case .wrongVersion: "The update is not the version it claims to be, so it was discarded. Nothing was changed."
        case .location: "CompleteType can't update itself from where it is now. Move it to Applications and open it from there."
        case .replace: "macOS did not let CompleteType replace itself. Download the update from GitHub instead."
        }
    }
}

/// The steps of an update, kept free of UI so they can be tested.
public enum Update {
    public static let page = URL(string: "https://github.com/ahmadfaridabbas/CompleteType/releases/latest")!
    public static let feed = URL(string: "https://api.github.com/repos/ahmadfaridabbas/CompleteType/releases/latest")!
    static let archives = "https://github.com/ahmadfaridabbas/CompleteType/releases/download/"

    /// "1.2.3" as numbers, or nil for anything else.
    static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0.map { $0 >= 0 } ?? false }) else { return nil }
        return parts.map { $0! }
    }

    public static func isNewer(_ a: String, than b: String) -> Bool {
        guard var x = numbers(a), var y = numbers(b) else { return false }
        while x.count < y.count { x.append(0) }
        while y.count < x.count { y.append(0) }
        return y.lexicographicallyPrecedes(x)
    }

    /// Reads GitHub's answer. Returns nil when this copy is already the newest.
    public static func parse(_ data: Data, current: String) throws -> Release? {
        struct Answer: Decodable {
            struct Asset: Decodable { let name: String; let browser_download_url: String }
            let tag_name: String; let assets: [Asset]
        }
        guard let a = try? JSONDecoder().decode(Answer.self, from: data) else { throw UpdateError.server }
        let version = a.tag_name.hasPrefix("v") ? String(a.tag_name.dropFirst()) : a.tag_name
        guard numbers(version) != nil else { throw UpdateError.server }
        guard isNewer(version, than: current) else { return nil }
        guard let asset = a.assets.first(where: { $0.name == "CompleteType-\(version).zip" }),
              asset.browser_download_url.hasPrefix(archives), let url = URL(string: asset.browser_download_url) else { throw UpdateError.noArchive }
        return Release(version: version, archive: url)
    }

    /// False for a copy on a disk image, in a read-only folder, or one macOS runs from a hidden place.
    public static func canReplace(_ app: URL) -> Bool {
        let fm = FileManager.default
        return !app.path.contains("/AppTranslocation/") && fm.isWritableFile(atPath: app.path)
            && fm.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    /// Unpacks, checks and swaps in the new app. The old one stays in place unless every step works.
    public static func install(archive: URL, version: String, over app: URL, requirement: String) throws {
        guard canReplace(app) else { throw UpdateError.location }
        let fm = FileManager.default
        // A private folder on the same disk, so the final swap is a single step.
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? fm.removeItem(at: work) }
        let p = Process()
        p.executableURL = URL(filePath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", archive.path, work.path]
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { throw UpdateError.unpack }
        p.waitUntilExit()
        let new = work.appending(path: "CompleteType.app")
        let kind = try? fm.attributesOfItem(atPath: new.path)[.type] as? FileAttributeType
        guard p.terminationStatus == 0, kind == .typeDirectory else { throw UpdateError.unpack }
        try verify(new, requirement: requirement)
        // Read only after the signature check, which also covers this file. This stops an old,
        // genuine version from being passed off as new.
        let info = NSDictionary(contentsOf: new.appending(path: "Contents/Info.plist"))
        guard info?["CFBundleShortVersionString"] as? String == version else { throw UpdateError.wrongVersion }
        guard renamex_np(new.path, app.path, UInt32(RENAME_SWAP)) == 0 else { throw UpdateError.replace }
    }

    /// Passes only if every file is intact and the signature meets the requirement.
    static func verify(_ app: URL, requirement: String) throws {
        var code: SecStaticCode?, req: SecRequirement?
        guard !requirement.isEmpty,
              SecRequirementCreateWithString(requirement as CFString, [], &req) == errSecSuccess, let req,
              SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { throw UpdateError.signature }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess else { throw UpdateError.signature }
    }
}
