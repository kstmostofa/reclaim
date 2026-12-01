import CoreServices
import Foundation
import os

/// Collects the folders that change under a path, through macOS file-system events, so the next scan can
/// rescan only those. Start it when a scan starts; changes made during the scan are kept too.
public final class ChangeTracker: @unchecked Sendable {
    public struct Changes: Sendable, Equatable {
        /// Folders whose contents changed.
        public var folders: Set<String>
        /// True when macOS dropped events or a change covered a whole tree, so only a full scan is reliable.
        public var needsFullScan: Bool
    }

    /// Beyond this many changed folders a full scan is about as fast and simpler.
    public static let maximumFolders = 20_000

    private let state = OSAllocatedUnfairLock(initialState: Changes(folders: [], needsFullScan: true))
    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "io.github.kstmostofa.reclaim.changes")
    public private(set) var watchedPath: String?

    public init() {}

    deinit { stop() }

    /// Starts watching `path` from now on, forgetting earlier changes.
    public func start(watching path: String) {
        stop()
        state.withLock { $0 = Changes(folders: [], needsFullScan: false) }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let tracker = Unmanaged<ChangeTracker>.fromOpaque(info).takeUnretainedValue()
            let list = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            tracker.record(list, flags: Array(UnsafeBufferPointer(start: flags, count: count)))
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot)
        guard let stream = FSEventStreamCreate(nil, callback, &context, [path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0, flags)
        else {
            state.withLock { $0.needsFullScan = true }
            return
        }
        self.stream = stream
        watchedPath = path
        FSEventStreamSetDispatchQueue(stream, queue)
        if !FSEventStreamStart(stream) {
            state.withLock { $0.needsFullScan = true }
        }
    }

    public func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
        watchedPath = nil
    }

    /// What changed since watching started or since the last call, and starts collecting afresh.
    /// Events still in flight (under a second old) arrive with the next call.
    public func take() -> Changes {
        state.withLock { changes in
            let taken = changes
            changes = Changes(folders: [], needsFullScan: stream == nil)
            return taken
        }
    }

    /// Waits until macOS has delivered the events for changes made so far.
    public func flush() {
        guard let stream else { return }
        FSEventStreamFlushSync(stream)
    }

    func record(_ paths: [String], flags: [FSEventStreamEventFlags]) {
        let fullScanFlags = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped
            | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagEventIdsWrapped
            | kFSEventStreamEventFlagMount | kFSEventStreamEventFlagUnmount)
        state.withLock { changes in
            for (path, flag) in zip(paths, flags) {
                if flag & fullScanFlags != 0 { changes.needsFullScan = true }
                changes.folders.insert(path)
            }
            if changes.folders.count > Self.maximumFolders { changes.needsFullScan = true }
        }
    }
}
