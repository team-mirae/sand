import Foundation

/// Sandboxed file access rooted at one directory.
///
/// Paths are relative to ``root`` and may not escape it. Writes are atomic and
/// create intermediate directories.
public struct Disk: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root.standardizedFileURL
    }

    /// `~/Library/Application Support/<bundleIdentifier>`, the standard place for game data.
    public static func applicationSupport(bundleIdentifier: String) throws -> Disk {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return Disk(root: base.appending(path: bundleIdentifier, directoryHint: .isDirectory))
    }

    /// `~/Library/Caches/<bundleIdentifier>`, for data that can be regenerated.
    public static func caches(bundleIdentifier: String) throws -> Disk {
        let base = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return Disk(root: base.appending(path: bundleIdentifier, directoryHint: .isDirectory))
    }

    /// Resolves a relative path inside ``root``, rejecting absolute paths and `..` escapes.
    public func url(for path: String) throws -> URL {
        guard !path.hasPrefix("/") else { throw DiskError.invalidPath(path) }
        let url = root.appending(path: path).standardizedFileURL
        let rootPath = root.path(percentEncoded: false)
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard url.path(percentEncoded: false).hasPrefix(prefix) else { throw DiskError.invalidPath(path) }
        return url
    }

    // MARK: Raw data

    public func exists(_ path: String) -> Bool {
        guard let url = try? url(for: path) else { return false }
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    public func read(_ path: String) throws -> Data {
        let url = try url(for: path)
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            throw DiskError.notFound(path)
        }
    }

    public func write(_ data: Data, to path: String) throws {
        let url = try url(for: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    public func delete(_ path: String) throws {
        let url = try url(for: path)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try FileManager.default.removeItem(at: url)
    }

    /// Names of the entries directly inside a directory, sorted. Empty if it does not exist.
    public func list(_ path: String = "") throws -> [String] {
        let url = path.isEmpty ? root : try url(for: path)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false)).sorted()
    }

    // MARK: Codable

    public func readJSON<T: Decodable>(_ type: T.Type = T.self, from path: String) throws -> T {
        try JSONDecoder().decode(type, from: read(path))
    }

    public func writeJSON<T: Encodable>(_ value: T, to path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try write(encoder.encode(value), to: path)
    }
}

public enum DiskError: Error, Equatable {
    case invalidPath(String)
    case notFound(String)
}

extension Disk {
    /// Saves a state snapshot as JSON.
    @MainActor
    public func save(_ state: State, to path: String) throws {
        try writeJSON(state.record(), to: path)
    }

    /// Replaces a state's contents with a snapshot from disk.
    @MainActor
    public func load(_ state: State, from path: String) throws {
        try state.load(readJSON(StateRecord.self, from: path))
    }
}
