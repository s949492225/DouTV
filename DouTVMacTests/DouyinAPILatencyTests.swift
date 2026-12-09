import DouTVCore
import XCTest

@MainActor
final class DouyinAPILatencyTests: XCTestCase {
    private let endpointBudgetMilliseconds: Double = 20_000
    private var report: [String] = []

    func testLiveReadEndpointLatencyGridWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run live API latency checks")
        }
        report = []
        let client = DouyinClient()

        let feed = await measure("feed", required: true) {
            try await client.fetchFeed()
        }
        guard let feed, let item = feed.items.first else {
            finish()
            XCTFail("The latency grid requires a playable feed item")
            return
        }

        let comments = await measure("comments") {
            try await client.fetchComments(item)
        }
        if comments == nil {
            report.append(
                "UNVERIFIED endpoint=comments reason=tvOS-WebKit-required"
            )
        }
        if let comment = comments?.items.first {
            _ = await measure("comment.replies") {
                try await client.fetchCommentReplies(
                    item,
                    commentID: comment.id
                )
            }
            _ = await measure("comment.translate") {
                try await client.translateComment(comment, on: item)
            }
        } else {
            report.append("SKIP endpoint=comment.replies reason=no-comments")
            report.append("SKIP endpoint=comment.translate reason=no-comments")
        }

        _ = await measure("comment.emojis", required: true) {
            try await client.fetchCommentEmojis()
        }
        _ = await measure("danmaku") {
            try await client.fetchDanmaku(
                for: item,
                durationMilliseconds: 30_000
            )
        }
        _ = await measure("search", required: client.isLoggedIn) {
            try await client.search("城市夜景")
        }
        _ = await measure("search.hot", required: true) {
            try await client.fetchHotSearch()
        }
        _ = await measure("search.suggestions", required: true) {
            try await client.fetchSearchSuggestions("城市")
        }
        _ = await measure("video.detail") {
            try await client.fetchVideoDetail(id: item.id)
        }
        _ = await measure("video.related") {
            try await client.fetchRelatedVideos(for: item)
        }

        if let secUid = item.author.secUid {
            _ = await measure("author.profile", required: true) {
                try await client.fetchAuthorProfile(secUid: secUid)
            }
            _ = await measure("author.posts") {
                try await client.fetchAuthorPosts(secUid: secUid)
            }
        } else {
            report.append("SKIP endpoint=author.profile reason=missing-secuid")
            report.append("SKIP endpoint=author.posts reason=missing-secuid")
        }

        let live = await measure("live.browse", required: true) {
            try await client.fetchLive()
        }
        if let room = live?.items.first {
            _ = await measure("live.resolve") {
                guard await DouyinLiveStreamResolver.shared.resolve(room) != nil else {
                    throw LatencyProbeError.emptyResponse
                }
            }
        } else {
            report.append("SKIP endpoint=live.resolve reason=no-rooms")
        }

        if client.isLoggedIn {
            let profile = await measure("account.profile", required: true) {
                try await client.fetchSelfProfile()
            }
            _ = await measure("following.feed", required: true) {
                try await client.fetchFollowing()
            }
            _ = await measure("notices", required: true) {
                try await client.fetchNotices()
            }

            if let profile {
                for kind in FeedRelationKind.allCases {
                    _ = await measure("relation.\(kind.rawValue)", required: true) {
                        try await client.fetchRelationUsers(
                            kind,
                            uid: profile.uid,
                            secUid: profile.secUid,
                            cursor: FeedRelationCursor()
                        )
                    }
                }
            }

            for kind in DouyinLibraryKind.allCases {
                _ = await measure("library.\(kind.rawValue)", required: true) {
                    try await client.fetchLibraryPage(kind)
                }
            }
            for kind in DouyinCollectionKind.allCases {
                let topics = await measure(
                    "collection.\(kind.rawValue).topics",
                    required: true
                ) {
                    try await client.fetchCollectionTopics(kind)
                }
                if let topic = topics?.items.first {
                    _ = await measure("collection.\(kind.rawValue).videos") {
                        try await client.fetchCollectionVideos(
                            kind,
                            topicID: topic.id
                        )
                    }
                }
            }
        } else {
            for endpoint in [
                "account.profile", "following.feed", "notices",
                "relation.following", "relation.followers", "library.likes",
                "library.collections", "library.history", "library.watchLater",
                "collection.music", "collection.mix", "collection.series"
            ] {
                report.append("SKIP endpoint=\(endpoint) reason=not-authenticated")
            }
        }

        let defaultsSuite = "DouyinAPILatencyTests.\(UUID())"
        let defaults = UserDefaults(suiteName: defaultsSuite)!
        defer { defaults.removePersistentDomain(forName: defaultsSuite) }
        let loginClient = DouyinClient(
            sessionCookies: DouyinCookieStore(defaults: defaults)
        )
        let login = DouyinLoginCoordinator(client: loginClient)
        _ = await measure("login.qr") {
            await login.start()
            guard login.qrImageData != nil else {
                throw LatencyProbeError.emptyResponse
            }
        }
        login.cancel()

        for endpoint in [
            "danmaku.publish", "comment.publish", "like.write", "collect.write",
            "watchLater.write", "follow.write", "follower.remove", "live.chat.write",
            "history.write"
        ] {
            report.append(
                "EXCLUDED endpoint=\(endpoint) reason=account-mutating-write"
            )
        }

        appendTransportMetrics(client)
        finish()
    }

    private func measure<T>(
        _ endpoint: String,
        required: Bool = false,
        operation: () async throws -> T
    ) async -> T? {
        let startedAt = Date()
        do {
            let value = try await operation()
            let elapsed = Date().timeIntervalSince(startedAt) * 1_000
            report.append(
                "OK endpoint=\(endpoint) ms=\(String(format: "%.1f", elapsed))"
            )
            if required {
                XCTAssertLessThan(
                    elapsed,
                    endpointBudgetMilliseconds,
                    "\(endpoint) exceeded its 20 second read budget"
                )
            }
            return value
        } catch {
            let elapsed = Date().timeIntervalSince(startedAt) * 1_000
            report.append(
                "FAIL endpoint=\(endpoint) ms=\(String(format: "%.1f", elapsed)) " +
                "reason=\(error.localizedDescription)"
            )
            if required {
                XCTFail("\(endpoint) failed: \(error.localizedDescription)")
            }
            return nil
        }
    }

    private func appendTransportMetrics(_ client: DouyinClient) {
        for metric in client.requestLatencies {
            let status = metric.statusCode.map(String.init) ?? "error"
            report.append(
                "TRANSPORT transport=\(metric.transport) method=\(metric.method) " +
                "path=\(metric.path) status=\(status) " +
                "ms=\(String(format: "%.1f", metric.milliseconds))"
            )
        }
    }

    private func finish() {
        let body = report.joined(separator: "\n")
        print("API_LATENCY_REPORT_BEGIN\n\(body)\nAPI_LATENCY_REPORT_END")
        let attachment = XCTAttachment(string: body)
        attachment.name = "Douyin API latency report"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

}

private enum LatencyProbeError: LocalizedError {
    case emptyResponse

    var errorDescription: String? {
        "empty response"
    }
}
