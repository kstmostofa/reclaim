import CoreServices
import Foundation

/// A scan saved to disk, so the first scan after launch only has to look at what changed since: the tree,
/// and the file-system event ID up to which every change is already in it.
public struct ScanSnapshot: Sendable {
    public struct Info: Codable, Sendable, Equatable {
        public var startedAt: Date
        public var duration: TimeInterval
        public var unreadableFolders: Int
        /// When the full scan this tree descends from ran; rescans of changes only are trusted for a day after it.
        public var lastFullScan: Date
        /// Every change with a file-system event ID up to this one is reflected in the tree.
        public var eventID: UInt64
        /// The volume's event database, which changes when macOS resets it; event IDs are only comparable within one.
        public var eventDatabase: String
        /// Whatever else the scan depended on (scanned folder, exclusions, rules, app version), as the app sees it.
        public var configuration: String

        public init(startedAt: Date, duration: TimeInterval, unreadableFolders: Int, lastFullScan: Date,
                    eventID: UInt64, eventDatabase: String, configuration: String) {
            self.startedAt = startedAt
            self.duration = duration
            self.unreadableFolders = unreadableFolders
            self.lastFullScan = lastFullScan
            self.eventID = eventID
            self.eventDatabase = eventDatabase
            self.configuration = configuration
        }
    }

    public var info: Info
    public var root: FileNode

    public init(info: Info, root: FileNode) {
        self.info = info
        self.root = root
    }

    public var result: ScanResult {
        ScanResult(root: root, startedAt: info.startedAt, duration: info.duration, unreadableFolders: info.unreadableFolders)
    }

    /// The identifier of the file-system event database of the volume holding `path`, or nil if it has none.
    public static func eventDatabase(for path: String) -> String? {
        guard let entry = EntryStat.lstat(path), let uuid = FSEventsCopyUUIDForDevice(entry.device) else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }

    /// The newest file-system event ID right now.
    public static var currentEventID: UInt64 { FSEventsGetCurrentEventId() }

    // MARK: File format
    //
    // "RCLM", format version, JSON info, the distinct rule matches as JSON, then each node depth first:
    // flags, name, path (only when it isn't the parent's path plus the name), size, file count, modified,
    // owner, match index and number of children.

    static let magic: [UInt8] = Array("RCLM".utf8)
    static let formatVersion: UInt32 = 1

    public enum FormatError: Error {
        case notASnapshot
        case truncated
    }

    public func write(to url: URL) throws {
        var out = Writer()
        out.bytes(Self.magic)
        out.int(Int64(Self.formatVersion))
        out.blob(try JSONEncoder().encode(info))
        var matches: [RuleMatch] = []
        var matchIndex: [RuleMatch: Int] = [:]
        func collect(_ node: FileNode) {
            if let match = node.match, matchIndex[match] == nil {
                matchIndex[match] = matches.count
                matches.append(match)
            }
            node.children.forEach(collect)
        }
        collect(root)
        out.blob(try JSONEncoder().encode(matches))
        func write(_ node: FileNode, parentPath: String?) {
            let derived = parentPath.map { Self.childPath($0, node.name) }
            var flags: UInt8 = 0
            if node.isDirectory { flags |= 1 }
            if node.isUnreadable { flags |= 2 }
            if node.match != nil { flags |= 4 }
            if derived != node.path { flags |= 8 }
            out.bytes([flags])
            out.string(node.name)
            if flags & 8 != 0 { out.string(node.path) }
            out.int(node.size)
            out.int(Int64(node.fileCount))
            out.double(node.modified.timeIntervalSinceReferenceDate)
            out.int(Int64(node.owner))
            if let match = node.match { out.int(Int64(matchIndex[match]!)) }
            out.int(Int64(node.children.count))
            for child in node.children { write(child, parentPath: node.path) }
        }
        write(root, parentPath: nil)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(out.data).write(to: url, options: .atomic)
    }

    public static func read(from url: URL) throws -> ScanSnapshot {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return try data.withUnsafeBytes { buffer in
            var input = Reader(buffer: buffer)
            guard try input.bytes(4) == magic, try input.int() == Int64(formatVersion) else { throw FormatError.notASnapshot }
            let info = try JSONDecoder().decode(Info.self, from: try input.blob())
            let matches = try JSONDecoder().decode([RuleMatch].self, from: try input.blob())
            func node(parentPath: String?) throws -> FileNode {
                let flags = try input.bytes(1)[0]
                let name = try input.string()
                let path: String
                if flags & 8 != 0 {
                    path = try input.string()
                } else if let parentPath {
                    path = childPath(parentPath, name)
                } else {
                    throw FormatError.notASnapshot
                }
                let size = try input.int()
                let fileCount = Int(try input.int())
                let modified = Date(timeIntervalSinceReferenceDate: try input.double())
                let owner = uid_t(truncatingIfNeeded: try input.int())
                var match: RuleMatch?
                if flags & 4 != 0 {
                    let index = Int(try input.int())
                    guard matches.indices.contains(index) else { throw FormatError.notASnapshot }
                    match = matches[index]
                }
                let count = Int(try input.int())
                guard count >= 0 else { throw FormatError.notASnapshot }
                var children: [FileNode] = []
                children.reserveCapacity(count)
                for _ in 0..<count { children.append(try node(parentPath: path)) }
                return FileNode(name: name, path: path, isDirectory: flags & 1 != 0, size: size, fileCount: fileCount,
                                modified: modified, children: children, match: match, isUnreadable: flags & 2 != 0,
                                owner: owner)
            }
            return ScanSnapshot(info: info, root: try node(parentPath: nil))
        }
    }

    static func childPath(_ parent: String, _ name: String) -> String {
        parent == "/" ? "/" + name : parent + "/" + name
    }

    private struct Writer {
        var data: [UInt8] = []

        mutating func bytes(_ bytes: [UInt8]) { data.append(contentsOf: bytes) }

        /// A zigzag varint.
        mutating func int(_ value: Int64) {
            var v = UInt64(bitPattern: (value << 1) ^ (value >> 63))
            while v >= 0x80 {
                data.append(UInt8(v & 0x7F) | 0x80)
                v >>= 7
            }
            data.append(UInt8(v))
        }

        mutating func double(_ value: Double) {
            withUnsafeBytes(of: value.bitPattern.littleEndian) { data.append(contentsOf: $0) }
        }

        mutating func blob(_ blob: Data) {
            int(Int64(blob.count))
            data.append(contentsOf: blob)
        }

        mutating func string(_ string: String) {
            let utf8 = Array(string.utf8)
            int(Int64(utf8.count))
            data.append(contentsOf: utf8)
        }
    }

    private struct Reader {
        let buffer: UnsafeRawBufferPointer
        var offset = 0

        mutating func bytes(_ count: Int) throws -> [UInt8] {
            guard count >= 0, offset + count <= buffer.count else { throw FormatError.truncated }
            defer { offset += count }
            return Array(buffer[offset..<offset + count])
        }

        mutating func int() throws -> Int64 {
            var result: UInt64 = 0
            var shift: UInt64 = 0
            while true {
                guard offset < buffer.count, shift < 64 else { throw FormatError.truncated }
                let byte = buffer[offset]
                offset += 1
                result |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 { break }
                shift += 7
            }
            return Int64(bitPattern: result >> 1) ^ -Int64(bitPattern: result & 1)
        }

        mutating func double() throws -> Double {
            guard offset + 8 <= buffer.count else { throw FormatError.truncated }
            var bits: UInt64 = 0
            for i in 0..<8 { bits |= UInt64(buffer[offset + i]) << (8 * UInt64(i)) }
            offset += 8
            return Double(bitPattern: bits)
        }

        mutating func blob() throws -> Data {
            let count = Int(try int())
            guard count >= 0, offset + count <= buffer.count else { throw FormatError.truncated }
            defer { offset += count }
            return Data(buffer[offset..<offset + count])
        }

        mutating func string() throws -> String {
            let count = Int(try int())
            guard count >= 0, offset + count <= buffer.count else { throw FormatError.truncated }
            defer { offset += count }
            return String(decoding: UnsafeRawBufferPointer(rebasing: buffer[offset..<offset + count]), as: UTF8.self)
        }
    }
}
