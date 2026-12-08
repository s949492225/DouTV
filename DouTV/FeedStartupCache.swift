import DouTVCore
import Foundation

/// Stores an account-scoped recommendation snapshot in Application Support.
/// The snapshot is only a startup hint; signed network data always refreshes it.
final class FeedStartupCache {
    static let maximumAge: TimeInterval = 10 * 60

    private struct PendingSave {
        let scope: String
        let snapshot: FeedStartupSnapshot
    }

    private let directory: URL
    private let queue = DispatchQueue(
        label: "app.doutv.feed-startup-cache",
        qos: .utility
    )
    private let lock = NSLock()
    private var pendingSave: PendingSave?
    private var draining = false

    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let support = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0]
            self.directory = support.appendingPathComponent(
                "DouTV",
                isDirectory: true
            )
        }
    }

    func load(
        scope: String,
        now: Date = Date(),
        maximumAge: TimeInterval = FeedStartupCache.maximumAge
    ) -> FeedStartupSnapshot? {
        queue.sync {
            guard
                let data = try? Data(contentsOf: fileURL(scope: scope)),
                let snapshot = try? JSONDecoder().decode(
                    FeedStartupSnapshot.self,
                    from: data
                ),
                snapshot.isUsable(now: now, maximumAge: maximumAge)
            else {
                return nil
            }
            return snapshot
        }
    }

    func saveInBackground(
        _ snapshot: FeedStartupSnapshot,
        scope: String
    ) {
        lock.lock()
        pendingSave = PendingSave(scope: scope, snapshot: snapshot)
        let shouldStart = !draining
        draining = true
        lock.unlock()

        guard shouldStart else { return }
        queue.async { [weak self] in
            self?.drainPendingSaves()
        }
    }

    func remove(scope: String) {
        lock.lock()
        pendingSave = nil
        lock.unlock()

        let url = fileURL(scope: scope)
        queue.async {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func drainPendingSaves() {
        while true {
            lock.lock()
            guard let save = pendingSave else {
                draining = false
                lock.unlock()
                return
            }
            pendingSave = nil
            lock.unlock()

            write(save.snapshot, scope: save.scope)
        }
    }

    private func write(
        _ snapshot: FeedStartupSnapshot,
        scope: String
    ) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            try data.write(
                to: fileURL(scope: scope),
                options: .atomic
            )
        } catch {
            // Startup caching is an optimization; network loading remains authoritative.
        }
    }

    private func fileURL(scope: String) -> URL {
        let safeScope = scope.unicodeScalars.map {
            CharacterSet.alphanumerics.contains($0) ? String($0) : "_"
        }.joined()
        return directory.appendingPathComponent(
            "feed-session-\(safeScope).json"
        )
    }
}
