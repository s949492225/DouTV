import Foundation

/// Account-scoped short-video history used only by the recommendation feed.
///
/// Following is chronological content from followed authors, so it must not
/// use this filter. Recommendation history is persisted as a compact text
/// list and capped in insertion order.
@MainActor
public final class RecommendationSeenHistory {
    nonisolated public static let defaultCapacity = 5_000

    private let directory: URL
    private let capacity: Int
    private var scope = ""
    private var order: [String] = []
    private var seen: Set<String> = []
    private var pendingIDs: [String] = []
    private var persistTask: Task<Void, Never>?

    public init(
        directory: URL? = nil,
        capacity: Int = RecommendationSeenHistory.defaultCapacity
    ) {
        self.capacity = max(1, capacity)
        self.directory = directory ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        .appendingPathComponent("DouTV", isDirectory: true)
        .appendingPathComponent("recommendation-seen", isDirectory: true)
    }

    public var count: Int {
        order.count
    }

    public var identifiers: Set<String> {
        ensureActivated()
        return seen
    }

    public func activate(
        scope rawScope: String,
        migratingScopes legacyScopes: [String] = []
    ) {
        let nextScope = Self.sanitizedScope(rawScope)
        guard nextScope != scope else { return }
        flush()
        scope = nextScope
        let persisted = Self.load(directory: directory, scope: nextScope)
        let pending = Self.loadPending(directory: directory, scope: nextScope)
        let destinationExists =
            FileManager.default.fileExists(
                atPath: fileURL(scope: nextScope).path
            )
            || FileManager.default.fileExists(
                atPath: pendingFileURL(scope: nextScope).path
            )
        if !destinationExists {
            let migrated = legacyScopes
                .map(Self.sanitizedScope)
                .filter { $0 != nextScope }
                .flatMap {
                    Self.load(directory: directory, scope: $0)
                        + Self.loadPending(directory: directory, scope: $0)
                }
            order = Self.normalized(migrated, capacity: capacity)
            if !order.isEmpty {
                persist()
            }
        } else {
            order = Self.normalized(
                persisted + pending,
                capacity: capacity
            )
            if !pending.isEmpty {
                persist()
            }
        }
        seen = Set(order)
    }

    public func mark(_ id: String) {
        guard !id.isEmpty else { return }
        ensureActivated()
        guard seen.insert(id).inserted else { return }
        order.append(id)
        pendingIDs.append(id)
        if order.count > capacity {
            let overflow = order.count - capacity
            seen.subtract(order.prefix(overflow))
            order.removeFirst(overflow)
        }
        persistPending()
        schedulePersist()
    }

    public func contains(_ id: String) -> Bool {
        ensureActivated()
        return seen.contains(id)
    }

    public func filterUnseen(_ items: [FeedItem]) -> [FeedItem] {
        ensureActivated()
        return FeedSequencer.uniquePlayable(items).filter {
            !seen.contains($0.id)
        }
    }

    public func clear() {
        ensureActivated()
        order = []
        seen = []
        pendingIDs = []
        persistTask?.cancel()
        persistTask = nil
        persist()
    }

    public func flush() {
        persistTask?.cancel()
        persistTask = nil
        persist()
    }

    private func ensureActivated() {
        if scope.isEmpty {
            activate(scope: "guest")
        }
    }

    private func schedulePersist() {
        guard persistTask == nil else { return }
        persistTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.persistTask = nil
            self.persist()
        }
    }

    private func persist() {
        guard !scope.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            try order.joined(separator: "\n").write(
                to: fileURL(scope: scope),
                atomically: true,
                encoding: .utf8
            )
            pendingIDs = []
            try? FileManager.default.removeItem(
                at: pendingFileURL(scope: scope)
            )
        } catch {
            // Recommendation history is an optimization; network loading
            // remains authoritative when local persistence fails.
        }
    }

    /// A new mark is mirrored to a small append-only-equivalent sidecar
    /// immediately. tvOS may suspend or terminate the process before the
    /// compacted history task runs; the sidecar is merged back on activation.
    private func persistPending() {
        guard !scope.isEmpty, !pendingIDs.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            try pendingIDs.joined(separator: "\n").write(
                to: pendingFileURL(scope: scope),
                atomically: true,
                encoding: .utf8
            )
        } catch {
            // The in-memory set still prevents repeats for this process.
        }
    }

    private func fileURL(scope: String) -> URL {
        directory.appendingPathComponent("\(scope).txt")
    }

    private func pendingFileURL(scope: String) -> URL {
        directory.appendingPathComponent("\(scope).pending.txt")
    }

    private static func load(directory: URL, scope: String) -> [String] {
        let url = directory.appendingPathComponent("\(scope).txt")
        return loadIDs(at: url)
    }

    private static func loadPending(directory: URL, scope: String) -> [String] {
        let url = directory.appendingPathComponent("\(scope).pending.txt")
        return loadIDs(at: url)
    }

    private static func loadIDs(at url: URL) -> [String] {
        guard
            let contents = try? String(contentsOf: url, encoding: .utf8)
        else {
            return []
        }
        return contents
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private static func normalized(
        _ ids: [String],
        capacity: Int
    ) -> [String] {
        var seen = Set<String>()
        return Array(
            ids
                .filter { seen.insert($0).inserted }
                .suffix(capacity)
        )
    }

    private static func sanitizedScope(_ raw: String) -> String {
        let value = raw.unicodeScalars.map {
            CharacterSet.alphanumerics.contains($0) ? String($0) : "_"
        }.joined()
        return value.isEmpty ? "guest" : value
    }
}

public enum RecommendationFeedPolicy {
    /// Keep a deep local queue so fast remote paging does not catch the
    /// network refill. This mirrors the reference app, which keeps at least
    /// six works ahead and immediately requests again when the queue is thin.
    public static let targetQueueAhead = 12

    public static func eligible(
        _ candidates: [FeedItem],
        excluding ids: Set<String>
    ) -> [FeedItem] {
        FeedSequencer.uniquePlayable(candidates).filter {
            !ids.contains($0.id)
        }
    }

    public static func shouldContinueFetching(
        pagesFetched: Int,
        collectedCount: Int,
        targetCount: Int,
        pageItemCount: Int,
        pageHasMore: Bool,
        consecutivePagesWithoutFreshItems: Int
    ) -> Bool {
        guard collectedCount < targetCount else { return false }
        // `tab/feed` advances through `refresh_index`; a non-empty page can be
        // followed by another request even when `has_more` is false. The
        // reference client explicitly falls back to that contract.
        guard pagesFetched < 8, pageItemCount > 0 else {
            return false
        }
        return consecutivePagesWithoutFreshItems < 3
    }
}

public enum FollowingFeedPolicy {
    /// DouDuo starts a Following refill while six works remain.
    public static let prefetchThreshold = 6

    /// DouDuo proves the account session with `user/profile/self` before the
    /// first Following page. The follow endpoint can otherwise answer HTTP 200
    /// with guest recommendation content when a persisted session has expired.
    public static func requiresSessionValidation(cursor: String) -> Bool {
        cursor == "0"
    }

    /// Mirrors the reference app's paging guard: an empty page or a cursor
    /// that does not advance cannot be treated as more available content.
    public static func hasMore(
        requestedCursor: String,
        nextCursor: String,
        pageItemCount: Int,
        serverHasMore: Bool
    ) -> Bool {
        serverHasMore
            && pageItemCount > 0
            && !nextCursor.isEmpty
            && nextCursor != requestedCursor
    }
}
