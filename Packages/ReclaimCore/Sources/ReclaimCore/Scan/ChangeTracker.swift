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

    private struct State {
        var changes = Changes(folders: [], needsFullScan: true)
        /// The newest event recorded so far.
        var latestEvent: UInt64 = 0
        /// Every event up to this one has been handed out by `take()`.
        var consumedThrough: UInt64 = 0
        var historyDone = true
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "io.github.kstmostofa.reclaim.changes")
    public private(set) var watchedPath: String?

    public init() {}

    deinit { stop() }

    /// Starts watching `path` from now on, forgetting earlier changes. With `since`, changes made after that event
    /// (while the app wasn't running, say) are replayed first; `waitForHistory` waits until they have all arrived.
    public func start(watching path: String, since: UInt64? = nil) {
        stop()
        let start = since ?? FSEventsGetCurrentEventId()
        state.withLock {
            $0 = State(changes: Changes(folders: [], needsFullScan: false), latestEvent: start, consumedThrough: start,
                       historyDone: since == nil)
        }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, ids in
            guard let info else { return }
            let tracker = Unmanaged<ChangeTracker>.fromOpaque(info).takeUnretainedValue()
            let list = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            tracker.record(list, flags: Array(UnsafeBufferPointer(start: flags, count: count)),
                           ids: Array(UnsafeBufferPointer(start: ids, count: count)))
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot)
        guard let stream = FSEventStreamCreate(nil, callback, &context, [path] as CFArray,
                                               since ?? FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0, flags)
        else {
            state.withLock { $0.changes.needsFullScan = true; $0.historyDone = true }
            return
        }
        self.stream = stream
        watchedPath = path
        FSEventStreamSetDispatchQueue(stream, queue)
        if !FSEventStreamStart(stream) {
            state.withLock { $0.changes.needsFullScan = true; $0.historyDone = true }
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
        let running = stream != nil
        return state.withLock { state in
            let taken = state.changes
            state.changes = Changes(folders: [], needsFullScan: !running)
            state.consumedThrough = state.latestEvent
            return taken
        }
    }

    /// The newest event whose change has been handed out by `take()`, or when watching started if nothing has.
    /// A tree scanned after that point reflects every change up to this event.
    public var consumedThrough: UInt64 { state.withLock { $0.consumedThrough } }

    /// Waits until the changes replayed from `start(watching:since:)` have all arrived. False on timeout.
    public func waitForHistory(timeout: Duration) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while !state.withLock({ $0.historyDone }) {
            guard ContinuousClock.now < deadline, !Task.isCancelled else { return false }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return true
    }

    /// Waits until macOS has delivered the events for changes made so far.
    public func flush() {
        guard let stream else { return }
        FSEventStreamFlushSync(stream)
    }

    func record(_ paths: [String], flags: [FSEventStreamEventFlags], ids: [FSEventStreamEventId] = []) {
        let fullScanFlags = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped
            | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagEventIdsWrapped
            | kFSEventStreamEventFlagMount | kFSEventStreamEventFlagUnmount)
        let historyDone = FSEventStreamEventFlags(kFSEventStreamEventFlagHistoryDone)
        state.withLock { state in
            for (index, (path, flag)) in zip(paths, flags).enumerated() {
                if flag & historyDone != 0 {
                    state.historyDone = true
                    continue
                }
                if flag & fullScanFlags != 0 { state.changes.needsFullScan = true }
                state.changes.folders.insert(path)
                if index < ids.count { state.latestEvent = max(state.latestEvent, ids[index]) }
            }
            if state.changes.folders.count > Self.maximumFolders { state.changes.needsFullScan = true }
        }
    }
}
