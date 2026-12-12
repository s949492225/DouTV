import AVFoundation
import Combine
import DouTVCore
import UIKit
import XCTest
@testable import DouTV

private enum WriteProbeError: LocalizedError {
    case cleanupTargetMissing(String)
    case unexpectedSuccess(String)

    var errorDescription: String? {
        switch self {
        case .cleanupTargetMissing(let message),
             .unexpectedSuccess(let message):
            return message
        }
    }
}

final class FeedViewModelTests: XCTestCase {
    override func setUpWithError() throws {
        let webKitCases = [
            "AuthenticatedClientSearchReturnsResults",
            "WebKitFallbackCoversReadEndpoints",
            "WebKitRelationLists",
            "WebKitCommentsAndDanmaku",
            "LiveChatWebKitPoll"
        ]
        if ProcessInfo.processInfo.environment["DOUTV_WEBKIT_TEST"] == "1",
           !webKitCases.contains(where: name.contains) {
            throw XCTSkip("The private WebKit integration runs in one process")
        }
    }

    func testPhoneContinuationDestinationsUseCurrentContent() {
        XCTAssertEqual(
            TVPhoneContinuationDestination.video(id: "735123456789")?
                .absoluteString,
            "https://www.douyin.com/video/735123456789"
        )
        XCTAssertEqual(
            TVPhoneContinuationDestination.live(webRID: "123456789")?
                .absoluteString,
            "https://live.douyin.com/123456789"
        )
        XCTAssertNil(TVPhoneContinuationDestination.video(id: "   "))
        XCTAssertNil(TVPhoneContinuationDestination.live(webRID: ""))
    }

    func testPhoneContinuationQRCodeRendersForCurrentContent() {
        let value = "https://www.douyin.com/video/735123456789"
        XCTAssertNotNil(TVQRCodeRenderer.image(for: value))
        XCTAssertNil(TVQRCodeRenderer.image(for: ""))
    }

    func testLiveRoomOrdersDistinctHLSFallbacks() {
        let room = DouyinLiveRoom(
            id: "live-fallback",
            webRID: "fallback",
            title: "Fallback",
            owner: "Owner",
            avatar: nil,
            cover: nil,
            viewers: "1",
            likes: nil,
            hls: [
                "SD1": "https://cdn.example/sd1.m3u8",
                "HD1": "https://cdn.example/hd1.m3u8",
                "ORIGION": "https://cdn.example/origin.m3u8",
                "BACKUP": "https://cdn.example/hd1.m3u8"
            ]
        )

        XCTAssertEqual(
            room.orderedHLSURLs.map(\.absoluteString),
            [
                "https://cdn.example/origin.m3u8",
                "https://cdn.example/hd1.m3u8",
                "https://cdn.example/sd1.m3u8"
            ]
        )
        XCTAssertEqual(
            room.qualityOptions.map(\.title),
            ["原画", "超清", "高清"]
        )
        XCTAssertEqual(
            room.orderedQualityOptions(
                preferredKey: "SD1"
            ).map(\.key),
            ["SD1", "ORIGION", "HD1"]
        )
        XCTAssertEqual(
            room.orderedQualityOptions(
                preferredKey: "MISSING"
            ).map(\.key),
            ["ORIGION", "HD1", "SD1"]
        )
    }

    func testLibraryCacheRecordRoundTripsNetworkSnapshot() throws {
        let item = TVDemoData.items[0]
        let record = CachedLibraryRecord(
            version: 1,
            items: [item],
            cursor: "next-page",
            hasMore: true,
            cachedAt: Date(timeIntervalSince1970: 1_765_000_000)
        )

        let decoded = try JSONDecoder().decode(
            CachedLibraryRecord.self,
            from: JSONEncoder().encode(record)
        )

        XCTAssertEqual(decoded, record)
        XCTAssertTrue(decoded.hasMore)
        XCTAssertEqual(decoded.cursor, "next-page")
    }

    @MainActor
    func testRootFollowPagesAndAuthorPlaybackRoutesPreserveInstances() throws {
        let router = TVAppRootRouter()
        let profile = FeedUserProfile(
            name: "我的账号",
            secUid: "self-sec",
            uid: "self-uid"
        )
        XCTAssertEqual(router.focusStack.nodes.count, 1)
        XCTAssertEqual(router.activeRouteID, "route.app.root")
        let followPageToken = try XCTUnwrap(
            router.pushFollowPage(
                kind: .followers,
                profile: profile
            )
        )
        XCTAssertEqual(router.focusStack.nodes.count, 2)
        XCTAssertEqual(
            router.activeRouteID,
            "route.followers.page"
        )
        XCTAssertEqual(
            router.focusStack.activeNode?.instanceID,
            followPageToken.instanceID
        )
        router.updateFocus(
            for: followPageToken,
            controlID: "user.42"
        )
        let authorToken = try XCTUnwrap(
            router.pushAuthorPlaybackPage(authorID: "author-42")
        )
        XCTAssertEqual(router.focusStack.nodes.count, 3)
        XCTAssertTrue(router.hasPageRoutes)
        XCTAssertEqual(
            router.activeRouteID,
            "route.author.playback.page.author-42"
        )
        router.updateFocus(
            for: authorToken,
            controlID: "work.7"
        )

        XCTAssertTrue(router.popAuthorPlaybackPage())
        XCTAssertEqual(router.focusStack.nodes.count, 2)
        XCTAssertEqual(
            router.activeRouteID,
            "route.followers.page"
        )
        XCTAssertEqual(
            router.focusStack.activeNode?.lastFocusedControlID,
            "user.42"
        )
        XCTAssertNil(router.authorPlaybackPageRoute)
        XCTAssertTrue(router.popFollowPage())
        XCTAssertEqual(router.focusStack.nodes.count, 1)
        XCTAssertEqual(router.activeRouteID, "route.app.root")
        XCTAssertNil(router.followPageRoute)
    }

    @MainActor
    func testRootRouterRejectsLayerSkippingPops() {
        let router = TVAppRootRouter()
        let profile = FeedUserProfile(
            name: "我的账号",
            secUid: "self-sec",
            uid: "self-uid"
        )
        _ = router.pushFollowPage(
            kind: .following,
            profile: profile
        )
        _ = router.pushAuthorPlaybackPage(authorID: "author-42")

        XCTAssertFalse(
            router.popFollowPage(),
            "The follow page must not pop while author playback owns the root route"
        )
        XCTAssertEqual(router.focusStack.nodes.count, 3)
        XCTAssertTrue(router.popAuthorPlaybackPage())
        XCTAssertTrue(router.popFollowPage())
        XCTAssertEqual(router.focusStack.nodes.count, 1)
    }

    @MainActor
    func testRootRouterRejectsNestedFollowPagePush() {
        let router = TVAppRootRouter()
        let profile = FeedUserProfile(
            name: "我的账号",
            secUid: "self-sec",
            uid: "self-uid"
        )
        XCTAssertNotNil(
            router.pushFollowPage(
                kind: .following,
                profile: profile
            )
        )
        XCTAssertNil(
            router.pushFollowPage(
                kind: .followers,
                profile: profile
            )
        )
        XCTAssertEqual(router.focusStack.nodes.count, 2)
    }

    @MainActor
    func testRootRouterOnlyTopPageCanOwnFocus() throws {
        let router = TVAppRootRouter()
        let profile = FeedUserProfile(
            name: "我的账号",
            secUid: "self-sec",
            uid: "self-uid"
        )
        let baseToken = router.baseRouteToken
        let baseInstanceID = baseToken.instanceID
        XCTAssertFalse(router.isMenuInteractionGuarded)
        XCTAssertTrue(
            router.updateFocus(
                for: baseToken,
                controlID: "section.profile"
            )
        )
        XCTAssertFalse(
            router.popRootPage(matching: baseToken.instanceID)
        )

        let followPageToken = try XCTUnwrap(
            router.pushFollowPage(
                kind: .following,
                profile: profile
            )
        )
        XCTAssertFalse(
            router.updateFocus(
                for: baseToken,
                controlID: "stale.root"
            )
        )
        XCTAssertTrue(
            router.updateFocus(
                for: followPageToken,
                controlID: "user.42"
            )
        )
        XCTAssertFalse(
            router.popRootPage(matching: followPageToken.instanceID)
        )

        let authorPageToken = try XCTUnwrap(
            router.pushAuthorPlaybackPage(authorID: "author-42")
        )
        XCTAssertFalse(
            router.updateFocus(
                for: followPageToken,
                controlID: "stale.user"
            )
        )
        XCTAssertTrue(
            router.updateFocus(
                for: authorPageToken,
                controlID: "work.7"
            )
        )
        XCTAssertFalse(
            router.popRootPage(matching: authorPageToken.instanceID)
        )

        XCTAssertTrue(router.popAuthorPlaybackPage())
        XCTAssertTrue(router.isMenuInteractionGuarded)
        XCTAssertFalse(
            router.updateFocus(
                for: authorPageToken,
                controlID: "stale.work"
            )
        )
        XCTAssertEqual(
            router.focusStack.activeNode?.lastFocusedControlID,
            "user.42"
        )
        XCTAssertTrue(router.popFollowPage())
        XCTAssertEqual(
            router.baseRouteToken.instanceID,
            baseInstanceID
        )
        XCTAssertTrue(
            router.updateFocus(
                for: router.baseRouteToken,
                controlID: "section.profile"
            )
        )
    }

    @MainActor
    func testRootRouterOwnsStandalonePlaybackOverBasePage() throws {
        let router = TVAppRootRouter()
        XCTAssertEqual(router.focusStack.nodes.count, 1)
        let token = try XCTUnwrap(
            router.pushRootPage(
                routeID: "route.live.playback.page",
                focusScopeID: "live.playback.page.focus",
                initialFocusControlID: "player"
            )
        )
        XCTAssertEqual(router.activeRouteID, "route.live.playback.page")
        XCTAssertEqual(router.focusStack.nodes.count, 2)
        XCTAssertNil(
            router.pushRootPage(
                routeID: "route.library.playback.page.posts",
                focusScopeID: "library.playback.page.focus",
                initialFocusControlID: "video"
            )
        )
        XCTAssertTrue(
            router.popRootPage(matching: token.instanceID)
        )
        XCTAssertEqual(router.focusStack.nodes.count, 1)
    }

    @MainActor
    func testRootRouterRestoresSourcePlaybackAfterDetachedAuthorPage() throws {
        let router = TVAppRootRouter()
        let libraryToken = try XCTUnwrap(
            router.pushRootPage(
                routeID: "route.library.playback.page.posts",
                focusScopeID: "library.playback.page.focus",
                initialFocusControlID: "video"
            )
        )
        let authorToken = try XCTUnwrap(
            router.pushRootPage(
                routeID: "route.author.playback.page.detached",
                focusScopeID: "author.detached.focus",
                initialFocusControlID: "video",
                allowNested: true
            )
        )
        XCTAssertEqual(router.focusStack.nodes.count, 3)
        XCTAssertEqual(router.activeRouteID, "route.author.playback.page.detached")

        XCTAssertTrue(
            router.popRootPage(matching: authorToken.instanceID)
        )
        XCTAssertEqual(
            router.activeRouteID,
            "route.library.playback.page.posts"
        )
        XCTAssertEqual(
            router.focusStack.activeNode?.instanceID,
            libraryToken.instanceID
        )
        XCTAssertTrue(
            router.popRootPage(matching: libraryToken.instanceID)
        )
        XCTAssertEqual(router.focusStack.nodes.count, 1)
    }

    func testAccountProfileCacheRoundTripsNetworkProfile() throws {
        let profile = FeedUserProfile(
            name: "我的账号",
            avatar: "https://cdn.example/self-avatar.jpg",
            signature: "账号简介",
            secUid: "self-sec",
            uid: "12345",
            douyinID: "self_douyin",
            followers: 34,
            following: 12,
            likes: 56,
            works: 7,
            ip: "上海",
            cover: "https://cdn.example/self-cover.jpg"
        )

        let decoded = try JSONDecoder().decode(
            FeedUserProfile.self,
            from: JSONEncoder().encode(profile)
        )

        XCTAssertEqual(decoded, profile)
        XCTAssertEqual(decoded.douyinID, "self_douyin")
    }

    func testExplicitLoginFailureIsDistinctFromTransientProfileErrors() {
        XCTAssertTrue(
            DouyinSessionValidation.isExplicitLoginFailure(
                status: 401,
                code: nil,
                message: nil
            )
        )
        XCTAssertTrue(
            DouyinSessionValidation.isExplicitLoginFailure(
                status: 200,
                code: 8,
                message: nil
            )
        )
        XCTAssertTrue(
            DouyinSessionValidation.isExplicitLoginFailure(
                status: 200,
                code: nil,
                message: "请先登录，再查看关注流"
            )
        )
        XCTAssertFalse(
            DouyinSessionValidation.isExplicitLoginFailure(
                status: 200,
                code: 0,
                message: "服务繁忙"
            )
        )
        XCTAssertFalse(
            DouyinSessionValidation.isExplicitLoginFailure(
                status: 500,
                code: nil,
                message: nil
            )
        )
    }

    @MainActor
    func testRefreshAuthStateDoesNotRepublishUnchangedLoginState() {
        let suite = "FeedViewModelTests.auth.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let cookies = DouyinCookieStore(defaults: defaults)
        let client = DouyinClient(sessionCookies: cookies)
        var values: [Bool] = []
        let cancellable = client.$isLoggedIn
            .dropFirst()
            .sink { values.append($0) }

        cookies.set("sessionid", "auth-state-test")
        client.refreshAuthState()
        client.refreshAuthState()

        XCTAssertEqual(values, [true])
        withExtendedLifetime(cancellable) {}
    }

    func testNoticeGroupsFilterInteractiveTypes() {
        XCTAssertEqual(DouyinNoticeGroup.all.rawValue, 700)
        XCTAssertTrue(DouyinNoticeGroup.comments.includes(31))
        XCTAssertTrue(DouyinNoticeGroup.likes.includes(41))
        XCTAssertTrue(DouyinNoticeGroup.mentions.includes(45))
        XCTAssertTrue(DouyinNoticeGroup.fans.includes(33))
        XCTAssertTrue(DouyinNoticeGroup.fans.includes(98))
        XCTAssertTrue(DouyinNoticeGroup.system.includes(9009))
        XCTAssertFalse(DouyinNoticeGroup.comments.includes(41))
        XCTAssertTrue(DouyinNoticeGroup.all.includes(41))
    }

    @MainActor
    func testFixtureSearchScopesPopulateReferenceTabs() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        await model.searchGeneral("夜色")
        XCTAssertEqual(model.searchScope, .general)
        XCTAssertFalse(model.searchResults.isEmpty)
        XCTAssertFalse(model.generalSearchUsers.isEmpty)

        await model.search("夜色")
        XCTAssertEqual(model.searchScope, .videos)
        XCTAssertFalse(model.searchVideoResults.isEmpty)
        XCTAssertFalse(model.searchResults.isEmpty)

        await model.searchUsers("夜色")
        XCTAssertEqual(model.searchScope, .users)
        XCTAssertFalse(model.searchUsers.isEmpty)

        await model.searchLive("夜色")
        XCTAssertEqual(model.searchScope, .live)
        XCTAssertFalse(model.searchLiveRooms.isEmpty)
    }

    @MainActor
    func testSearchValidationTreats2483AsLoginRequired() {
        let client = DouyinClient()
        XCTAssertThrowsError(
            try client.validateSearchPage(
                status: 200,
                code: 2483,
                message: "请先登录，再继续搜索吧",
                verify: false
            )
        ) { error in
            XCTAssertEqual(
                error.localizedDescription,
                "请先登录抖音再搜索"
            )
        }
    }

    @MainActor
    func testSearchValidationDistinguishesSecurityVerification() {
        let client = DouyinClient()
        XCTAssertThrowsError(
            try client.validateSearchPage(
                status: 200,
                code: 0,
                message: nil,
                verify: true
            )
        ) { error in
            XCTAssertEqual(
                error.localizedDescription,
                "抖音要求完成安全验证，请稍后重试"
            )
        }
        XCTAssertNoThrow(
            try client.validateSearchPage(
                status: 200,
                code: 0,
                message: nil,
                verify: false
            )
        )
    }

    @MainActor
    func testSignedOutSearchStopsLoadingAndShowsLoginError() async {
        let client = DouyinClient(
            sessionCookies: DouyinCookieStore.volatile(),
            cookieStorage: nil,
            usesIsolatedSession: true
        )
        client.refreshAuthState()
        let model = FeedViewModel(
            usesFixture: false,
            sharedClient: client,
            lifecycle: .detachedAuthorPlayback
        )

        await model.searchGeneral("城市")

        XCTAssertFalse(model.searchLoading)
        XCTAssertEqual(model.searchError, "请先登录抖音再搜索")
        XCTAssertTrue(model.searchResults.isEmpty)
    }

    @MainActor
    func testAuthenticatedClientSearchReturnsResultsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment[
            "DOUTV_WEBKIT_TEST"
        ] == "1" else {
            throw XCTSkip(
                "Set DOUTV_WEBKIT_TEST=1 to run the tvOS search integration"
            )
        }
        let client = DouyinClient()

        let startedAt = Date()
        let page = try await client.search("城市")
        let elapsed = Date().timeIntervalSince(startedAt)

        XCTAssertEqual(page.status, 200)
        XCTAssertFalse(
            page.items.isEmpty && (page.users?.isEmpty ?? true),
            "Search should return at least one video or user"
        )
        XCTAssertLessThan(elapsed, 24)
        print(
            "DOUTV_SEARCH_PIPELINE items=\(page.items.count) " +
            "users=\(page.users?.count ?? 0) " +
            "loggedIn=\(client.sessionCookies.isLoggedIn) " +
            "elapsed=\(String(format: "%.2f", elapsed))"
        )
    }

    func testLibraryKindsIncludeOwnAndPrivateWorks() {
        XCTAssertTrue(DouyinLibraryKind.allCases.contains(.posts))
        XCTAssertTrue(DouyinLibraryKind.allCases.contains(.privatePosts))
        XCTAssertEqual(DouyinLibraryKind.posts.title, "作品")
        XCTAssertEqual(DouyinLibraryKind.privatePosts.title, "私密作品")
    }

    func testAccountCacheScopeIsStableAcrossSessionRotationAndScopedByAccount() {
        let suite = "FeedViewModelTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = DouyinCookieStore(defaults: defaults)
        store.set("sessionid", "secret-session-value")
        store.set("uid_tt", "account-123")

        let first = store.accountCacheScope

        XCTAssertEqual(first, store.accountCacheScope)
        XCTAssertFalse(first.contains("secret-session-value"))
        XCTAssertFalse(first.contains("account-123"))
        XCTAssertEqual(first.count, 24)

        store.set("sessionid", "another-account")
        XCTAssertEqual(first, store.accountCacheScope)
        store.set("uid_tt", "another-account-identity")
        XCTAssertNotEqual(first, store.accountCacheScope)
    }

    @MainActor
    func testAccountIdentityEnrichmentDoesNotInvalidateMountedPlayback()
        async {
        let suite = "FeedViewModelTests.identity-enrichment.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let cookies = DouyinCookieStore(defaults: defaults)
        cookies.set("sessionid", "stable-session")
        let client = DouyinClient(
            sessionCookies: cookies,
            cookieStorage: nil,
            usesIsolatedSession: true
        )
        let model = FeedViewModel(
            usesFixture: true,
            sharedClient: client
        )
        await model.start()
        let originalID = model.current?.id
        XCTAssertNotNil(originalID)

        cookies.set("uid_tt", "stable-account")
        client.refreshAuthState()
        try? await Task.sleep(for: .milliseconds(150))

        XCTAssertFalse(
            model.accountScopeChangeInvalidatesPresentation
        )
        XCTAssertEqual(model.current?.id, originalID)

        cookies.set("uid_tt", "different-account")
        client.refreshAuthState()
        try? await Task.sleep(for: .milliseconds(150))

        XCTAssertTrue(
            model.accountScopeChangeInvalidatesPresentation
        )
    }

    func testSessionCookiesPersistAcrossStoreInstancesAndClear() {
        let suite = "FeedViewModelTests.persisted-session.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = DouyinCookieStore(defaults: defaults)
        first.set("sessionid", "persisted-session")
        first.set("uid_tt", "persisted-account")

        let restored = DouyinCookieStore(defaults: defaults)
        XCTAssertTrue(restored.isLoggedIn)
        XCTAssertEqual(restored.value("sessionid"), "persisted-session")
        XCTAssertEqual(restored.accountCacheScope, first.accountCacheScope)

        restored.clear()
        XCTAssertFalse(DouyinCookieStore(defaults: defaults).isLoggedIn)
    }

    func testSessionCookiesMigrateFromLegacyDefaultsStorage() {
        let suite = "FeedViewModelTests.legacy-session.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(
            [
                "sessionid": "legacy-session",
                "uid_tt": "legacy-account"
            ],
            forKey: "doutv.session.cookies.v1"
        )

        let migrated = DouyinCookieStore(defaults: defaults)

        XCTAssertTrue(migrated.isLoggedIn)
        XCTAssertEqual(migrated.value("sessionid"), "legacy-session")
        XCTAssertNil(
            defaults.dictionary(forKey: "doutv.session.cookies.v1")
        )
        XCTAssertEqual(
            DouyinCookieStore(defaults: defaults).value("uid_tt"),
            "legacy-account"
        )
    }

    func testKeychainCredentialStoragePersistsAndDeletesIsolatedData()
        throws {
        let service = "app.doutv.client.tests.\(UUID().uuidString)"
        let account = "session-cookies"
        let payload = Data("isolated-keychain-payload".utf8)
        let first = DouyinKeychainCredentialStorage(service: service)
        let second = DouyinKeychainCredentialStorage(service: service)
        defer { first.remove(account) }

        guard first.set(payload, for: account) else {
            throw XCTSkip(
                "Keychain is unavailable in a CODE_SIGNING_ALLOWED=NO host"
            )
        }
        XCTAssertEqual(second.data(for: account), payload)

        first.remove(account)
        XCTAssertNil(second.data(for: account))
    }

    func testSessionCookiesPersistAcrossKeychainStoreInstances()
        throws {
        let service = "app.doutv.client.tests.\(UUID().uuidString)"
        let storage = DouyinKeychainCredentialStorage(service: service)
        defer {
            DouyinCookieStore(
                storage: storage,
                legacyDefaults: nil
            ).clear()
        }
        let availabilityAccount = "availability"
        guard storage.set(Data([1]), for: availabilityAccount) else {
            throw XCTSkip(
                "Keychain is unavailable in a CODE_SIGNING_ALLOWED=NO host"
            )
        }
        storage.remove(availabilityAccount)

        let first = DouyinCookieStore(
            storage: storage,
            legacyDefaults: nil
        )
        first.set("sessionid", "keychain-session")
        first.set("uid_tt", "keychain-account")

        let restored = DouyinCookieStore(
            storage: DouyinKeychainCredentialStorage(service: service),
            legacyDefaults: nil
        )

        XCTAssertTrue(restored.isLoggedIn)
        XCTAssertEqual(restored.value("sessionid"), "keychain-session")
        XCTAssertEqual(restored.value("uid_tt"), "keychain-account")
    }

    func testVolatileCookieStoresDoNotShareSessionState() {
        let first = DouyinCookieStore.volatile()
        first.set("sessionid", "ephemeral-session")

        XCTAssertTrue(first.isLoggedIn)
        XCTAssertFalse(DouyinCookieStore.volatile().isLoggedIn)
    }

    @MainActor
    func testLoginStartReusesPersistedSessionWithoutClearingCredentials()
        async {
        let suite = "FeedViewModelTests.login-reuse.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let cookies = DouyinCookieStore(defaults: defaults)
        cookies.set("sessionid", "restored-session")
        cookies.set("uid_tt", "restored-account")
        let client = DouyinClient(sessionCookies: cookies)
        let login = DouyinLoginCoordinator(client: client)

        await login.start()

        XCTAssertEqual(login.phase, .done)
        XCTAssertTrue(cookies.isLoggedIn)
        XCTAssertEqual(cookies.value("sessionid"), "restored-session")
        XCTAssertEqual(cookies.value("uid_tt"), "restored-account")
    }

    @MainActor
    func testFixtureModelUsesIsolatedGuestSession() {
        let model = FeedViewModel(usesFixture: true)

        XCTAssertFalse(model.client.sessionCookies.isLoggedIn)
    }

    func testFeedStartupCacheIsScopedAndRejectsExpiredSnapshots() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FeedStartupCacheTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = FeedStartupCache(directory: directory)
        let now = Date()
        let item = TVDemoData.items[0]
        let snapshot = FeedStartupSnapshot(
            items: [item],
            currentID: item.id,
            cachedAt: now
        )

        cache.saveInBackground(snapshot, scope: "account-a")

        var restored: FeedStartupSnapshot?
        for _ in 0..<20 where restored == nil {
            try await Task.sleep(for: .milliseconds(25))
            restored = cache.load(scope: "account-a", now: now)
        }
        XCTAssertEqual(restored, snapshot)
        XCTAssertNil(cache.load(scope: "account-b", now: now))
        XCTAssertNil(
            cache.load(
                scope: "account-a",
                now: now.addingTimeInterval(FeedStartupCache.maximumAge + 1)
            )
        )
    }

    @MainActor
    func testStartupSnapshotSeedsPlaybackBeforeNetworkFinishes() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FeedStartupRestoreTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = FeedStartupCache(directory: directory)
        let item = TVDemoData.items[0]
        let unseen = TVDemoData.items[1]
        let snapshot = FeedStartupSnapshot(
            items: [item, unseen],
            currentID: item.id,
            cachedAt: Date()
        )
        cache.saveInBackground(snapshot, scope: "guest")

        var restored: FeedStartupSnapshot?
        for _ in 0..<20 where restored == nil {
            try await Task.sleep(for: .milliseconds(25))
            restored = cache.load(scope: "guest")
        }
        XCTAssertEqual(restored, snapshot)

        let model = FeedViewModel(
            usesFixture: true,
            startupCache: cache
        )
        model.restoreStartupSnapshotIfAvailable()

        XCTAssertEqual(model.current?.id, unseen.id)
        XCTAssertFalse(model.initialLoadFinished)
        XCTAssertFalse(model.isWaitingForInitialFeed)
        XCTAssertFalse(model.progressVisible)
    }

    @MainActor
    func testStartupSnapshotRestoresOnlyUnseenRecommendations() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "SeenStartupRestoreTests.\(UUID().uuidString)"
            )
        let seenDirectory = root.appendingPathComponent("seen")
        let cacheDirectory = root.appendingPathComponent("cache")
        defer { try? FileManager.default.removeItem(at: root) }

        let history = RecommendationSeenHistory(directory: seenDirectory)
        history.activate(scope: "guest")
        history.mark("seen-a")
        history.mark("seen-b")

        let items = ["seen-a", "seen-b", "fresh-c", "fresh-d"].map {
            FeedItem(
                id: $0,
                desc: $0,
                width: 1_080,
                height: 1_920,
                duration: 20,
                play: "https://example.invalid/\($0).mp4",
                author: FeedAuthor(name: "作者")
            )
        }
        let cache = FeedStartupCache(directory: cacheDirectory)
        cache.saveInBackground(
            FeedStartupSnapshot(
                items: items,
                currentID: "seen-b",
                cachedAt: Date()
            ),
            scope: "guest"
        )

        var snapshot: FeedStartupSnapshot?
        for _ in 0..<20 where snapshot == nil {
            try await Task.sleep(for: .milliseconds(25))
            snapshot = cache.load(scope: "guest")
        }
        XCTAssertNotNil(snapshot)

        let model = FeedViewModel(
            usesFixture: true,
            recommendationSeenHistory: history,
            startupCache: cache
        )
        model.restoreStartupSnapshotIfAvailable()

        XCTAssertEqual(model.current?.id, "fresh-c")
        XCTAssertEqual(
            model.sequence.items.map(\.id),
            ["fresh-c", "fresh-d"]
        )

        model.advance(.next)
        XCTAssertEqual(model.current?.id, "fresh-d")
        model.advance(.next)
        XCTAssertEqual(model.current?.id, "fresh-d")
        XCTAssertEqual(
            Set(model.sequence.items.map(\.id)).count,
            model.sequence.items.count
        )
    }

    @MainActor
    func testFullyWatchedStartupSnapshotWaitsForFreshNetworkItems() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "FullySeenStartupRestoreTests.\(UUID().uuidString)"
            )
        let seenDirectory = root.appendingPathComponent("seen")
        let cacheDirectory = root.appendingPathComponent("cache")
        defer { try? FileManager.default.removeItem(at: root) }

        let items = ["seen-a", "seen-b"].map {
            FeedItem(
                id: $0,
                desc: $0,
                width: 1_080,
                height: 1_920,
                duration: 20,
                play: "https://example.invalid/\($0).mp4",
                author: FeedAuthor(name: "作者")
            )
        }
        let history = RecommendationSeenHistory(directory: seenDirectory)
        history.activate(scope: "guest")
        for item in items {
            history.mark(item.id)
        }

        let cache = FeedStartupCache(directory: cacheDirectory)
        cache.saveInBackground(
            FeedStartupSnapshot(
                items: items,
                currentID: items[0].id,
                cachedAt: Date()
            ),
            scope: "guest"
        )

        var snapshot: FeedStartupSnapshot?
        for _ in 0..<20 where snapshot == nil {
            try await Task.sleep(for: .milliseconds(25))
            snapshot = cache.load(scope: "guest")
        }
        XCTAssertNotNil(snapshot)

        let model = FeedViewModel(
            usesFixture: true,
            recommendationSeenHistory: history,
            startupCache: cache
        )
        model.restoreStartupSnapshotIfAvailable()

        XCTAssertNil(model.current)
        XCTAssertTrue(model.sequence.items.isEmpty)
    }

    @MainActor
    func testWebKitRelationListsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_WEBKIT_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_WEBKIT_TEST=1 to run the tvOS WebKit test")
        }
        DouyinWebKitCrawler.shared.resetForTesting()
        let client = DouyinClient()
        let cookies = client.sessionCookies
        let authorSecUid = "MS4wLjABAAAAv2Jr7Ngl7lQMjp4fw0AxtXkaHOgI_UL8aBJGGDSaU1g"
        let works = try await client.fetchAuthorPosts(secUid: authorSecUid)
        let author = try XCTUnwrap(works.items.first?.author)
        let secUid = author.secUid ?? authorSecUid
        let uid = author.uid ?? ""

        for kind in FeedRelationKind.allCases {
            let data = try await DouyinWebKitCrawler.shared.runRead(
                pageURL: DouyinQueryBuilder.host + "/user/" + secUid,
                cookies: cookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.followList,
                arguments: [
                    "kind": kind.rawValue,
                    "uid": uid,
                    "secUid": secUid,
                    "offset": "0",
                    "maxTime": "0",
                    "minTime": "0",
                    "dtrait": DouTVDeviceTrait.session
                ],
                reuseCurrentPage: true
            )
            let page = try JSONDecoder().decode(FeedRelationPage.self, from: data)
            XCTAssertEqual(page.status, 200)
            print(
                "WEBKIT_RELATION \(kind.rawValue) items=\(page.items.count) " +
                "total=\(page.total)"
            )
        }

        DouyinWebKitCrawler.shared.releaseCachedPage()
        try await Task.sleep(for: .milliseconds(800))
    }

    @MainActor
    func testLiveAuthenticatedReadEndpointsWhenEnabled() async throws {
        guard
            ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1",
            ProcessInfo.processInfo.environment["DOUTV_AUTHENTICATED_TEST"] == "1"
        else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 and DOUTV_AUTHENTICATED_TEST=1")
        }
        let client = DouyinClient()
        guard client.isLoggedIn else {
            throw XCTSkip("A real persisted Douyin session is required")
        }

        try await verifyAuthenticatedReads(client)
    }

    @MainActor
    func testLivePublicAuthorProfileCoverWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 for the real author profile request")
        }
        let client = DouyinClient()
        let feed = try await client.fetchFeed()
        print("REAL_AUTHOR_FEED count=\(feed.items.count)")

        var cover: URL?
        var sampledAuthors: Set<String> = []
        for item in feed.items.prefix(12) {
            let author = item.author
            let key = author.secUid ?? author.uid ?? author.name
            guard sampledAuthors.insert(key).inserted else { continue }
            print(
                "REAL_AUTHOR_FEED_ITEM name=\(author.name) " +
                    "secUid=\(author.secUid ?? "nil") " +
                    "douyinID=\(author.douyinID ?? "nil") " +
                    "cover=\(author.cover ?? "nil")"
            )
            if cover == nil {
                cover = author.cover.flatMap(URL.init(string:))
            }
            guard let secUid = author.secUid else { continue }
            do {
                let profile = try await client.fetchAuthorProfile(secUid: secUid)
                print(
                    "REAL_AUTHOR_PROFILE name=\(profile.name) " +
                        "douyinID=\(profile.douyinID ?? "nil") " +
                        "cover=\(profile.cover ?? "nil")"
                )
                if cover == nil {
                    cover = profile.cover.flatMap(URL.init(string:))
                }
            } catch {
                print(
                    "REAL_AUTHOR_PROFILE_FAILED name=\(author.name) " +
                        "reason=\(error.localizedDescription)"
                )
            }
            if cover != nil { break }
        }

        let resolvedCover = try XCTUnwrap(
            cover,
            "Real feed and author profiles returned no cover URL"
        )
        let (data, response) = try await URLSession.shared.data(from: resolvedCover)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let image = try XCTUnwrap(UIImage(data: data))
        XCTAssertGreaterThan(image.size.width, 0)
        XCTAssertGreaterThan(image.size.height, 0)
        let pixelWidth = Int(
            image.size.width * image.scale
        )
        let pixelHeight = Int(
            image.size.height * image.scale
        )
        let ratio = Double(pixelWidth) / Double(pixelHeight)
        print(
            "REAL_AUTHOR_COVER url=\(resolvedCover.absoluteString) " +
                "pixel=\(pixelWidth)x\(pixelHeight) ratio=\(ratio)"
        )
    }

    @MainActor
    func testLiveAuthenticatedReadsAfterInteractiveLoginWhenEnabled() async throws {
        guard
            ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1",
            ProcessInfo.processInfo.environment[
                "DOUTV_INTERACTIVE_LOGIN_TEST"
            ] == "1"
        else {
            throw XCTSkip(
                "Set DOUTV_LIVE_TEST=1 and DOUTV_INTERACTIVE_LOGIN_TEST=1"
            )
        }

        let client = DouyinClient()
        try await completeInteractiveLogin(client)
        try await verifyAuthenticatedReads(client)
    }

    @MainActor
    func testLiveAuthenticatedWritesAfterInteractiveLoginWhenEnabled() async throws {
        guard
            ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1",
            ProcessInfo.processInfo.environment["DOUTV_WRITE_TEST"] == "1"
        else {
            throw XCTSkip(
                "Set DOUTV_LIVE_TEST=1 and DOUTV_WRITE_TEST=1 in the write-test scheme"
            )
        }

        let client = DouyinClient()
        if client.isLoggedIn,
           ProcessInfo.processInfo.environment[
               "DOUTV_WRITE_FORCE_LOGIN"
           ] != "1" {
            print("INTERACTIVE_LOGIN_REUSED")
        } else {
            try await completeInteractiveLogin(client)
        }
        try await verifyAuthenticatedWrites(client)
    }

    @MainActor
    func testLiveAuthenticatedCommentWritesWhenEnabled() async throws {
        guard
            ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1",
            ProcessInfo.processInfo.environment["DOUTV_WRITE_TEST"] == "1"
        else {
            throw XCTSkip(
                "Set DOUTV_LIVE_TEST=1 and DOUTV_WRITE_TEST=1"
            )
        }
        let client = DouyinClient()
        guard client.isLoggedIn else {
            throw XCTSkip("A real persisted Douyin session is required")
        }
        let feed = try await client.fetchFeed()
        let results = await verifyCommentWrites(client, feed: feed)
        let failed = results.filter { !$0.1 }.map { $0.0 }
        XCTAssertTrue(
            failed.isEmpty,
            "Comment write probes failed: \(failed.joined(separator: ", "))"
        )
    }

    @MainActor
    func testLiveAuthenticatedLikeWriteWhenEnabled() async throws {
        guard
            ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1",
            ProcessInfo.processInfo.environment["DOUTV_WRITE_TEST"] == "1"
        else {
            throw XCTSkip(
                "Set DOUTV_LIVE_TEST=1 and DOUTV_WRITE_TEST=1"
            )
        }
        let client = DouyinClient()
        guard client.isLoggedIn else {
            throw XCTSkip("A real persisted Douyin session is required")
        }
        let feed = try await client.fetchFeed()
        let item = try XCTUnwrap(writeProbeItem(from: feed))
        let detail = try await client.fetchVideoDetail(id: item.id)
        let originallyLiked = (detail.userDigged ?? 0) == 1

        let passed = await reversibleWrite(
            "like",
            apply: {
                try await client.setLiked(item, liked: !originallyLiked)
                return
                    "initial=\(originallyLiked) " +
                    "applied=\(!originallyLiked)"
            },
            restore: {
                try await client.setLiked(item, liked: originallyLiked)
            },
            allowUnverifiedApply: true,
            restoreMustSucceed: false
        )
        XCTAssertTrue(passed)
    }

    @MainActor
    private func completeInteractiveLogin(
        _ client: DouyinClient
    ) async throws {
        let login = DouyinLoginCoordinator(client: client)
        await login.start()

        if case .failed(let message) = login.phase {
            XCTFail("Interactive login failed: \(message)")
            return
        }

        let documents = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]
        let qrURL = documents.appendingPathComponent("doutv-login-qr.png")
        let qr = try XCTUnwrap(login.qrImageData)
        try qr.write(to: qrURL, options: .atomic)
        print("INTERACTIVE_LOGIN_QR_READY path=\(qrURL.path)")

        let mfaURL = documents.appendingPathComponent("doutv-login-mfa.txt")
        try? FileManager.default.removeItem(at: mfaURL)
        let deadline = Date().addingTimeInterval(300)
        var announcedMFA = false
        var lastQR = qr
        while Date() < deadline {
            if let latestQR = login.qrImageData, latestQR != lastQR {
                try latestQR.write(to: qrURL, options: .atomic)
                lastQR = latestQR
                print("INTERACTIVE_LOGIN_QR_REFRESHED path=\(qrURL.path)")
            }
            if login.phase == .done {
                break
            }
            if case .failed(let message) = login.phase {
                XCTFail("Interactive login failed: \(message)")
                return
            }
            if login.phase == .requiresMFA {
                if !announcedMFA {
                    announcedMFA = true
                    print("INTERACTIVE_LOGIN_MFA_REQUIRED path=\(mfaURL.path)")
                }
                if let data = try? Data(contentsOf: mfaURL),
                   let code = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !code.isEmpty {
                    try? FileManager.default.removeItem(at: mfaURL)
                    await login.submitMFACode(code)
                }
            }
            try await Task.sleep(for: .seconds(1))
        }

        guard login.phase == .done, client.isLoggedIn else {
            XCTFail("Interactive login did not complete before the timeout")
            return
        }
        print("INTERACTIVE_LOGIN_DONE")
    }

    @MainActor
    private func verifyAuthenticatedReads(
        _ client: DouyinClient
    ) async throws {
        let feed = try await timedLiveRead("feed") {
            try await client.fetchFeed()
        }
        let item = try XCTUnwrap(feed.items.first)
        let profile = try await timedLiveRead("account.profile") {
            try await client.fetchSelfProfile()
        }
        let following = try await timedLiveRead("following.feed") {
            try await client.fetchFollowing()
        }
        XCTAssertEqual(following.status, 200)
        _ = try await timedLiveRead("notices") {
            try await client.fetchNotices()
        }

        for kind in FeedRelationKind.allCases {
            do {
                _ = try await timedLiveRead("relation.\(kind.rawValue)") {
                    try await client.fetchRelationUsers(
                        kind,
                        uid: profile.uid,
                        secUid: profile.secUid,
                        cursor: FeedRelationCursor()
                    )
                }
            } catch {
                print(
                    "TV_API_FAIL operation=relation.\(kind.rawValue) " +
                    "reason=\(error.localizedDescription)"
                )
            }
        }
        for kind in DouyinLibraryKind.allCases {
            do {
                _ = try await timedLiveRead("library.\(kind.rawValue)") {
                    try await client.fetchLibraryPage(kind)
                }
            } catch {
                print(
                    "TV_API_FAIL operation=library.\(kind.rawValue) " +
                    "reason=\(error.localizedDescription)"
                )
            }
        }
        for kind in DouyinCollectionKind.allCases {
            do {
                let page = try await timedLiveRead("collection.\(kind.rawValue)") {
                    try await client.fetchCollectionTopics(kind)
                }
                if let topic = page.items.first {
                    _ = try await timedLiveRead("collection.\(kind.rawValue).videos") {
                        try await client.fetchCollectionVideos(
                            kind,
                            topicID: topic.id
                        )
                    }
                }
            } catch {
                print(
                    "TV_API_FAIL operation=collection.\(kind.rawValue) " +
                    "reason=\(error.localizedDescription)"
                )
            }
        }

        _ = try await timedLiveRead("comments") {
            try await client.fetchComments(item)
        }
        _ = try await timedLiveRead("search") {
            try await client.search("城市夜景")
        }
        do {
            let detail = try await timedLiveRead("video.detail") {
                try await client.fetchVideoDetail(id: item.id)
            }
            XCTAssertEqual(detail.id, item.id)
        } catch {
            print("TV_API_FAIL operation=video.detail reason=\(error.localizedDescription)")
        }
        do {
            _ = try await timedLiveRead("video.related") {
                try await client.fetchRelatedVideos(for: item)
            }
        } catch {
            print("TV_API_FAIL operation=video.related reason=\(error.localizedDescription)")
        }
        if let secUid = item.author.secUid {
            do {
                _ = try await timedLiveRead("author.profile") {
                    try await client.fetchAuthorProfile(secUid: secUid)
                }
            } catch {
                print("TV_API_FAIL operation=author.profile reason=\(error.localizedDescription)")
            }
            do {
                _ = try await timedLiveRead("author.posts") {
                    try await client.fetchAuthorPosts(secUid: secUid)
                }
            } catch {
                print("TV_API_FAIL operation=author.posts reason=\(error.localizedDescription)")
            }
        }

        for metric in client.requestLatencies {
            print(
                "TV_API_METRIC path=\(metric.path) status=\(metric.statusCode ?? -1) " +
                "ms=\(String(format: "%.1f", metric.milliseconds))"
            )
        }
    }

    @MainActor
    private func verifyAuthenticatedWrites(
        _ client: DouyinClient
    ) async throws {
        let feed = try await timedLiveRead("write.feed") {
            try await client.fetchFeed()
        }
        let item = try XCTUnwrap(writeProbeItem(from: feed))
        let selfProfile = try await timedLiveRead("write.account.profile") {
            try await client.fetchSelfProfile()
        }

        var results: [(String, Bool)] = []

        let detail = try await timedLiveRead("write.video.detail") {
            try await client.fetchVideoDetail(id: item.id)
        }
        let originallyLiked = (detail.userDigged ?? item.userDigged ?? 0) == 1
        results.append((
            "like",
            await reversibleWrite(
                "like",
                apply: {
                    try await client.setLiked(item, liked: !originallyLiked)
                    return "initial=\(originallyLiked) applied=\(!originallyLiked)"
                },
                restore: {
                    try await client.setLiked(item, liked: originallyLiked)
                },
                allowUnverifiedApply: true,
                restoreMustSucceed: false
            )
        ))

        let originallyCollected = (detail.isCollect ?? item.isCollect ?? 0) == 1
        results.append((
            "collect",
            await reversibleWrite(
                "collect",
                apply: {
                    try await client.setCollected(
                        item,
                        collected: !originallyCollected
                    )
                    return
                        "initial=\(originallyCollected) " +
                        "applied=\(!originallyCollected)"
                },
                restore: {
                    try await client.setCollected(
                        item,
                        collected: originallyCollected
                    )
                }
            )
        ))

        let watchLater = try await timedLiveRead("write.watchlater.read") {
            try await client.fetchLibraryPage(.watchLater)
        }
        let originallyInWatchLater = watchLater.items.contains {
            $0.id == item.id
        }
        results.append((
            "watchLater",
            await reversibleWrite(
                "watchLater",
                apply: {
                    try await client.setWatchLater(
                        item,
                        included: !originallyInWatchLater
                    )
                    return
                        "initial=\(originallyInWatchLater) " +
                        "applied=\(!originallyInWatchLater)"
                },
                restore: {
                    try await client.setWatchLater(
                        item,
                        included: originallyInWatchLater
                    )
                }
            )
        ))

        if let secUid = item.author.secUid, !secUid.isEmpty {
            let author = try await timedLiveRead("write.author.profile") {
                try await client.fetchAuthorProfile(secUid: secUid)
            }
            let uid = item.author.uid ?? author.uid
            if !uid.isEmpty, uid != selfProfile.uid {
                let originallyFollowed = author.isFollowing
                results.append((
                    "follow",
                    await reversibleWrite(
                        "follow",
                        apply: {
                            try await client.setFollowed(
                                uid: uid,
                                secUid: secUid,
                                followed: !originallyFollowed
                            )
                            return
                                "initial=\(originallyFollowed) " +
                                "applied=\(!originallyFollowed)"
                        },
                        restore: {
                            try await client.setFollowed(
                                uid: uid,
                                secUid: secUid,
                                followed: originallyFollowed
                            )
                        }
                    )
                ))
            } else {
                print(
                    "TV_API_WRITE_SKIP operation=follow reason=self-or-missing-uid"
                )
                results.append(("follow", false))
            }
        } else {
            print(
                "TV_API_WRITE_SKIP operation=follow reason=missing-secuid"
            )
            results.append(("follow", false))
        }

        results.append(
            contentsOf: await verifyCommentWrites(client, feed: feed)
        )

        let danmakuMarker = "接口自检\(UUID().uuidString.prefix(6))"
        results.append((
            "danmaku.publish",
            await writeCheck("danmaku.publish") {
                let posted = try await client.publishDanmaku(
                    danmakuMarker,
                    on: item,
                    offset: min(max(item.duration * 0.25, 1), 15)
                )
                return
                    "id=\(posted.id) marker=\(danmakuMarker) " +
                    "cleanup=unavailable"
            }
        ))

        if let authorID = item.author.uid, !authorID.isEmpty {
            results.append((
                "history.write",
                await writeCheck("history.write") {
                    try await client.writeWatchHistory(item)
                    return
                        "aweme=\(item.id) author=\(authorID) " +
                        "cleanup=unavailable"
                }
            ))
        } else {
            print(
                "TV_API_WRITE_SKIP operation=history.write " +
                "reason=missing-author-uid"
            )
            results.append(("history.write", false))
        }

        let live = try await timedLiveRead("write.live.browse") {
            try await client.fetchLive()
        }
        if let room = live.items.first {
            let chatMarker = "接口自检\(UUID().uuidString.prefix(6))"
            results.append((
                "live.chat",
                await writeCheck("live.chat") {
                    try await client.publishLiveChat(
                        chatMarker,
                        in: room
                    )
                    return
                        "room=\(room.id) marker=\(chatMarker) " +
                        "cleanup=unavailable"
                }
            ))
        } else {
            print(
                "TV_API_WRITE_SKIP operation=live.chat reason=no-live-rooms"
            )
            results.append(("live.chat", false))
        }

        results.append((
            "remove.follower",
            await negativeWriteCheck(
                "remove.follower",
                client: client,
                expectedPath: "/aweme/v1/web/remove/follower"
            ) {
                try await client.removeFollower(
                    secUid: "doutv-invalid-follower-\(UUID().uuidString)"
                )
                throw WriteProbeError.unexpectedSuccess(
                    "remove.follower unexpectedly accepted an invalid target"
                )
            }
        ))

        results.append((
            "dislike.item",
            await writeCheck("dislike.item") {
                try await client.markNotInterested(item)
                return
                    "aweme=\(item.id) cleanup=recommendation-reset-required"
            }
        ))

        for metric in client.requestLatencies {
            print(
                "TV_API_WRITE_METRIC path=\(metric.path) " +
                "status=\(metric.statusCode ?? -1) " +
                "ms=\(String(format: "%.1f", metric.milliseconds))"
            )
        }

        let failed = results.filter { !$0.1 }.map { $0.0 }
        print(
            "TV_API_WRITE_SUMMARY passed=\(results.count - failed.count) " +
            "failed=\(failed.count) " +
            "operations=\(results.map { $0.0 }.joined(separator: ","))"
        )
        XCTAssertTrue(
            failed.isEmpty,
            "Write probes failed or were unavailable: \(failed.joined(separator: ", "))"
        )
    }

    @MainActor
    private func verifyCommentWrites(
        _ client: DouyinClient,
        feed: FeedPage
    ) async -> [(String, Bool)] {
        var commentItem: FeedItem?
        var targetComment: CommentItem?
        for candidate in feed.items.prefix(8) {
            guard
                let page = try? await client.fetchComments(candidate),
                let comment = page.items.first(where: {
                    !$0.id.isEmpty && !$0.text.isEmpty
                })
            else {
                continue
            }
            commentItem = candidate
            targetComment = comment
            break
        }

        guard let commentItem, let targetComment else {
            print(
                "TV_API_WRITE_SKIP operation=comment.like reason=no-comments"
            )
            print(
                "TV_API_WRITE_SKIP operation=comment.publish+delete " +
                "reason=no-comments"
            )
            return [
                ("comment.like", false),
                ("comment.publish+delete", false)
            ]
        }

        var results: [(String, Bool)] = []
        let originallyLikedComment = targetComment.likedByViewer
        results.append((
            "comment.like",
            await reversibleWrite(
                "comment.like",
                apply: {
                    try await client.setCommentLiked(
                        targetComment,
                        on: commentItem,
                        liked: !originallyLikedComment
                    )
                    return
                        "cid=\(targetComment.id) " +
                        "initial=\(originallyLikedComment)"
                },
                restore: {
                    try await client.setCommentLiked(
                        targetComment,
                        on: commentItem,
                        liked: originallyLikedComment
                    )
                }
            )
        ))

        let marker = "DouTV接口自检-\(UUID().uuidString.prefix(8))"
        results.append((
            "comment.publish+delete",
            await writeCheck("comment.publish+delete") {
                let posted = try await client.publishComment(
                    marker,
                    on: commentItem
                )
                var cleanable = posted
                if cleanable == nil {
                    for _ in 0..<3 where cleanable == nil {
                        try await Task.sleep(for: .seconds(1))
                        let page = try await client.fetchComments(commentItem)
                        cleanable = page.items.first {
                            $0.text.contains(marker)
                        }
                    }
                }
                guard let cleanable else {
                    throw WriteProbeError.cleanupTargetMissing(
                        "评论已提交但无法定位，待清理标记：\(marker)"
                    )
                }
                try await client.deleteComment(
                    cleanable,
                    on: commentItem
                )
                return
                    "published_and_deleted cid=\(cleanable.id) " +
                    "marker=\(marker)"
            }
        ))
        return results
    }

    private func writeProbeItem(from feed: FeedPage) -> FeedItem? {
        let candidates = Array(
            feed.items
                .filter { $0.isPlayable }
                .prefix(10)
        )
        guard !candidates.isEmpty else { return nil }
        let index = Int(Date().timeIntervalSince1970 / 60)
            % candidates.count
        return candidates[index]
    }

    @MainActor
    private func reversibleWrite(
        _ operation: String,
        apply: () async throws -> String,
        restore: () async throws -> Void,
        allowUnverifiedApply: Bool = false,
        restoreMustSucceed: Bool = true
    ) async -> Bool {
        let applyResult = await writeCheck(
            operation,
            { try await apply() },
            allowMalformedAsUnverified: allowUnverifiedApply
        )
        do {
            try await Task.sleep(for: .milliseconds(1_500))
            try await restore()
            print("TV_API_WRITE_RESTORE_OK operation=\(operation)")
        } catch {
            print(
                "TV_API_WRITE_RESTORE_FAIL operation=\(operation) " +
                "reason=\(error.localizedDescription)"
            )
            if restoreMustSucceed {
                XCTFail(
                    "\(operation) restoration failed: \(error.localizedDescription)"
                )
                return false
            }
            print(
                "TV_API_WRITE_CLEANUP_PENDING operation=\(operation) " +
                "reason=douyin-empty-receipt-or-rate-limit"
            )
            return applyResult
        }
        return applyResult
    }

    @MainActor
    private func writeCheck(
        _ operation: String,
        _ body: () async throws -> String,
        allowMalformedAsUnverified: Bool = false
    ) async -> Bool {
        let startedAt = Date()
        do {
            let detail = try await body()
            print(
                "TV_API_WRITE_OK operation=\(operation) " +
                "ms=\(String(format: "%.1f", Date().timeIntervalSince(startedAt) * 1_000)) " +
                detail
            )
            try await Task.sleep(for: .milliseconds(1_000))
            return true
        } catch DouyinClientError.malformedResponse
            where allowMalformedAsUnverified {
            print(
                "TV_API_WRITE_UNVERIFIED operation=\(operation) " +
                "reason=douyin-empty-receipt-and-library-rate-limit"
            )
            try? await Task.sleep(for: .milliseconds(1_000))
            return true
        } catch {
            print(
                "TV_API_WRITE_FAIL operation=\(operation) " +
                "ms=\(String(format: "%.1f", Date().timeIntervalSince(startedAt) * 1_000)) " +
                "reason=\(error.localizedDescription)"
            )
            XCTFail("\(operation) failed: \(error.localizedDescription)")
            return false
        }
    }

    @MainActor
    private func negativeWriteCheck(
        _ operation: String,
        client: DouyinClient,
        expectedPath: String,
        _ body: () async throws -> Void
    ) async -> Bool {
        let firstMetricIndex = client.requestLatencies.count
        do {
            try await body()
        } catch WriteProbeError.unexpectedSuccess(let message) {
            XCTFail(message)
            return false
        } catch {
            let metric = client.requestLatencies
                .dropFirst(firstMetricIndex)
                .last(where: { $0.path == expectedPath })
            guard metric?.statusCode == 200 else {
                XCTFail(
                    "\(operation) did not reach \(expectedPath) with HTTP 200: " +
                    "\(error.localizedDescription)"
                )
                return false
            }
            print(
                "TV_API_WRITE_NEGATIVE_OK operation=\(operation) " +
                "path=\(expectedPath) reason=\(error.localizedDescription)"
            )
            try? await Task.sleep(for: .milliseconds(650))
            return true
        }
        XCTFail("\(operation) accepted an invalid target")
        return false
    }

    @MainActor
    func testWebKitFallbackCoversReadEndpointsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_WEBKIT_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_WEBKIT_TEST=1 to run the tvOS WebKit test")
        }
        DouyinWebKitCrawler.shared.resetForTesting()

        let client = DouyinClient()
        let secUid = "MS4wLjABAAAAv2Jr7Ngl7lQMjp4fw0AxtXkaHOgI_UL8aBJGGDSaU1g"
        let authorPosts = try await timedRead("author.posts") {
            try await client.fetchAuthorPosts(secUid: secUid)
        }
        XCTAssertEqual(authorPosts.status, 200)
        XCTAssertFalse(authorPosts.items.isEmpty)
        print(
            "WEBKIT_AUTHOR_PAGE_1 items=\(authorPosts.items.count) " +
            "cursor=\(authorPosts.cursor ?? "nil") hasMore=\(authorPosts.hasMore)"
        )

        if client.sessionCookies.isLoggedIn,
           let cursor = authorPosts.cursor,
           authorPosts.hasMore {
            do {
                let second = try await client.fetchAuthorPosts(
                    secUid: secUid,
                    cursor: cursor
                )
                XCTAssertEqual(second.status, 200)
                if second.items.isEmpty {
                    XCTAssertEqual(second.cursor, cursor)
                    XCTAssertFalse(second.hasMore)
                } else {
                    XCTAssertNotEqual(second.cursor, cursor)
                    XCTAssertTrue(
                        Set(authorPosts.items.map(\.id))
                            .isDisjoint(with: Set(second.items.map { $0.id }))
                    )
                }
                print(
                    "WEBKIT_AUTHOR_PAGE_2 items=\(second.items.count) " +
                    "cursor=\(second.cursor ?? "nil") hasMore=\(second.hasMore)"
                )
            } catch DouyinClientError.blocked(let status)
                where status == 200 || status == 403 {
                print("WEBKIT_AUTHOR_PAGE_2 blocked=\(status) session-limited")
            }
        }

        let cookies = client.sessionCookies
        let feedData = try await timedRead("feed.webkit") {
            try await DouyinWebKitCrawler.shared.runRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: cookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.feed,
                arguments: ["refresh": "1", "pull": "0"]
            )
        }
        let feed = try JSONDecoder().decode(FeedPage.self, from: feedData)
        XCTAssertEqual(feed.status, 200)
        XCTAssertFalse(feed.items.isEmpty)

        let item = try XCTUnwrap(feed.items.first)
        let commentsData = try await timedRead("comments.webkit") {
            try await DouyinWebKitCrawler.shared.runRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: cookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.comments,
                arguments: ["id": item.id, "cursor": "0"]
            )
        }
        let comments = try JSONDecoder().decode(CommentPage.self, from: commentsData)
        XCTAssertEqual(comments.status, 200)

        let searchData = try await timedRead("search.webkit") {
            try await DouyinWebKitCrawler.shared.runRead(
                pageURL: DouyinQueryBuilder.host + "/jingxuan",
                cookies: cookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.search,
                arguments: ["keyword": "城市", "cursor": "0"]
            )
        }
        let search = try JSONDecoder().decode(DouyinSearchPage.self, from: searchData)
        XCTAssertEqual(search.status, 200)

        if client.isLoggedIn {
            let videoDetail = try await timedRead("video.detail.webkit-fallback") {
                try await client.fetchVideoDetail(id: item.id)
            }
            XCTAssertEqual(videoDetail.id, item.id)
        } else {
            print(
                "WEBKIT_LATENCY operation=video.detail.webkit-fallback " +
                "status=skipped reason=signed-out-session"
            )
        }

        let related = try await timedRead("video.related.webkit-fallback") {
            try await client.fetchRelatedVideos(for: item)
        }
        XCTAssertEqual(related.status, 200)

        if cookies.isLoggedIn {
            DouyinWebKitCrawler.shared.releaseCachedPage()
            try await Task.sleep(for: .milliseconds(800))
            let selfProfile = try await timedRead("account.profile") {
                try await client.fetchSelfProfile()
            }
            for kind in FeedRelationKind.allCases {
                let relationData = try await timedRead("relation.\(kind.rawValue)") {
                    try await DouyinWebKitCrawler.shared.runRead(
                    pageURL: DouyinQueryBuilder.host + "/jingxuan",
                        cookies: cookies,
                        prelude: DouyinScripts.prelude,
                        body: DouyinScripts.followList,
                        arguments: [
                            "kind": kind.rawValue,
                            "uid": selfProfile.uid,
                            "secUid": selfProfile.secUid,
                            "offset": "0",
                            "maxTime": "0",
                            "minTime": "0",
                            "dtrait": DouTVDeviceTrait.session
                        ]
                    )
                }
                let relation = try JSONDecoder().decode(
                    FeedRelationPage.self,
                    from: relationData
                )
                XCTAssertEqual(
                    relation.status,
                    200,
                    "\(kind.title) list should not be blocked"
                )
                print(
                    "WEBKIT_RELATION \(kind.rawValue) items=\(relation.items.count) " +
                    "total=\(relation.total)"
                )
            }
        }

        DouyinWebKitCrawler.shared.releaseCachedPage()
        try await Task.sleep(for: .milliseconds(800))

        let liveData = try await timedRead("live.webkit") {
            try await DouyinWebKitCrawler.shared.runRead(
                pageURL: "https://live.douyin.com/",
                cookies: cookies,
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.live,
                arguments: ["maxtime": "0"]
            )
        }
        let live = try JSONDecoder().decode(DouyinLivePage.self, from: liveData)
        XCTAssertEqual(live.status, 200)
        XCTAssertFalse(live.items.isEmpty)
        print(
            "WEBKIT_READS feed=\(feed.items.count) comments=\(comments.items.count) " +
            "search=\(search.items.count) live=\(live.items.count) " +
            "loggedIn=\(cookies.isLoggedIn)"
        )

        let probeBeforeRelease = await DouyinWebKitCrawler.shared.probePage()
        XCTAssertFalse(probeBeforeRelease.isEmpty)
        DouyinWebKitCrawler.shared.releaseCachedPage()
        try await Task.sleep(for: .milliseconds(650))
        let probeAfterRelease = await DouyinWebKitCrawler.shared.probePage()
        XCTAssertTrue(probeAfterRelease.isEmpty)
    }

    @MainActor
    func testLiveChatWebKitPollWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_WEBKIT_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_WEBKIT_TEST=1 to run the tvOS WebKit test")
        }
        DouyinWebKitCrawler.shared.resetForTesting()
        defer { DouyinWebKitCrawler.shared.resetForTesting() }

        let client = DouyinClient()
        let page = try await client.fetchLive()
        let room = try XCTUnwrap(
            page.items.first(where: { !$0.webRID.isEmpty })
        )

        for attempt in 0..<10 {
            let batch = try await client.fetchLiveChatMessages(in: room)
            if !batch.isEmpty {
                XCTAssertFalse(batch.first?.text.isEmpty ?? true)
                print(
                    "WEBKIT_LIVE_CHAT attempt=\(attempt) " +
                    "messages=\(batch.count)"
                )
                return
            }
            try await Task.sleep(for: .seconds(1))
        }
        XCTFail("The live-room page did not expose rendered chat messages")
    }

    @MainActor
    func testWebKitCommentsAndDanmakuWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_WEBKIT_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_WEBKIT_TEST=1 to run the tvOS WebKit test")
        }
        DouyinWebKitCrawler.shared.resetForTesting()
        defer { DouyinWebKitCrawler.shared.resetForTesting() }

        let client = DouyinClient()
        let feed = try await client.fetchFeed()
        let item = try XCTUnwrap(feed.items.first)
        let cookies = client.sessionCookies

        let commentsData = try await DouyinWebKitCrawler.shared.runRead(
            pageURL: DouyinQueryBuilder.host + "/jingxuan",
            cookies: cookies,
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.comments,
            arguments: ["id": item.id, "cursor": "0"]
        )
        let comments = try JSONDecoder().decode(
            CommentPage.self,
            from: commentsData
        )
        XCTAssertEqual(comments.status, 200)

        let duration = Int(max(item.duration, 15) * 1_000)
        let danmakuData = try await DouyinWebKitCrawler.shared.runRead(
            pageURL: DouyinQueryBuilder.host + "/jingxuan",
            cookies: cookies,
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.danmaku,
            arguments: [
                "id": item.id,
                "duration": String(duration),
                "startTime": "0",
                "endTime": String(min(duration, 30_000))
            ]
        )
        let danmaku = try XCTUnwrap(
            JSONSerialization.jsonObject(with: danmakuData)
                as? [String: Any]
        )
        XCTAssertEqual(danmaku["status"] as? Int, 200)
        let danmakuItems = try XCTUnwrap(
            danmaku["items"] as? [[String: Any]]
        )
        XCTAssertFalse(danmakuItems.isEmpty)
        print(
            "WEBKIT_COMMENTS items=\(comments.items.count) " +
            "danmaku=\(danmakuItems.count)"
        )
    }

    @MainActor
    private func timedRead<T>(
        _ operation: String,
        _ body: () async throws -> T
    ) async rethrows -> T {
        let startedAt = Date()
        defer {
            print(
                "WEBKIT_LATENCY operation=\(operation) " +
                "ms=\(String(format: "%.1f", Date().timeIntervalSince(startedAt) * 1_000))"
            )
        }
        return try await body()
    }

    @MainActor
    private func timedLiveRead<T>(
        _ operation: String,
        _ body: () async throws -> T
    ) async rethrows -> T {
        let startedAt = Date()
        defer {
            print(
                "TV_API_LATENCY operation=\(operation) " +
                "ms=\(String(format: "%.1f", Date().timeIntervalSince(startedAt) * 1_000))"
            )
        }
        return try await body()
    }

    @MainActor
    func testFixtureProvidesPlayableDefaultFeed() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        XCTAssertEqual(model.sequence.items.count, TVDemoData.items.count)
        XCTAssertEqual(model.current?.id, TVDemoData.items.first?.id)
        XCTAssertFalse(model.progressVisible)
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.isLoggedIn)
    }

    @MainActor
    func testAdvanceDoesNotRevealHiddenPlaybackChrome() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let firstID = model.current?.id
        model.dismissControls()

        model.advance(.next)

        XCTAssertNotEqual(model.current?.id, firstID)
        XCTAssertFalse(model.progressVisible)
    }

    @MainActor
    func testSeekDoesNotRevealHiddenPlaybackChrome() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        model.dismissControls()

        model.seek(by: model.progressSeekStep)

        XCTAssertFalse(model.progressVisible)
    }

    @MainActor
    func testPlayPausePreservesShortsProgressVisibility() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        XCTAssertFalse(model.progressVisible)

        model.togglePlayback()
        XCTAssertFalse(model.progressVisible)

        model.showPlayerProgress(autoHide: false)
        XCTAssertTrue(model.progressVisible)
        model.togglePlayback()
        XCTAssertTrue(model.progressVisible)
        model.togglePlayback()
        XCTAssertTrue(model.progressVisible)
    }

    @MainActor
    func testVideoProgressSelectionPausesPlayback() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        XCTAssertTrue(model.playback.isPlaying)

        model.showPlayerProgress(pausingPlayback: true)

        XCTAssertFalse(model.playback.isPlaying)
        XCTAssertTrue(model.progressVisible)
        XCTAssertFalse(model.playerState.isPlaying)
    }

    @MainActor
    func testProgressSelectionTogglesPlaybackWithoutHidingTimeline() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        model.showPlayerProgress(pausingPlayback: true)

        model.togglePlayback()

        XCTAssertTrue(model.playback.isPlaying)
        XCTAssertTrue(model.progressVisible)

        model.togglePlayback()

        XCTAssertFalse(model.playback.isPlaying)
        XCTAssertTrue(model.progressVisible)
    }

    @MainActor
    func testDanmakuLoadsAutomaticallyAndCanBeDisabled() async {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: "doutv.danmaku_enabled")
        defer {
            if let previous {
                defaults.set(previous, forKey: "doutv.danmaku_enabled")
            } else {
                defaults.removeObject(forKey: "doutv.danmaku_enabled")
            }
        }

        let model = FeedViewModel(usesFixture: true)
        await model.start()
        for _ in 0..<20 where model.danmakuItems.isEmpty {
            try? await Task.sleep(for: .milliseconds(25))
        }

        XCTAssertTrue(model.danmakuEnabled)
        XCTAssertFalse(model.danmakuItems.isEmpty)

        model.toggleDanmaku()
        XCTAssertFalse(model.danmakuEnabled)
        model.toggleDanmaku()
        XCTAssertTrue(model.danmakuEnabled)
    }

    @MainActor
    func testDanmakuIsGatedOffBeforeLiveRootSwap() async {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: "doutv.danmaku_enabled")
        defaults.set(true, forKey: "doutv.danmaku_enabled")
        defer {
            if let previous {
                defaults.set(previous, forKey: "doutv.danmaku_enabled")
            } else {
                defaults.removeObject(forKey: "doutv.danmaku_enabled")
            }
        }

        let model = FeedViewModel(usesFixture: true)
        await model.start()
        for _ in 0..<20 where model.danmakuItems.isEmpty {
            try? await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertTrue(model.shouldRenderDanmakuOverlay)
        XCTAssertFalse(model.danmakuItems.isEmpty)

        model.selectChannel(.live)

        XCTAssertFalse(model.shouldRenderDanmakuOverlay)
        XCTAssertTrue(model.danmakuItems.isEmpty)
        XCTAssertTrue(model.danmakuEnabled)
    }

    @MainActor
    func testDanmakuTypographySettingsPersistAndReset() {
        let keys = [
            "doutv.danmaku_font_size",
            "doutv.danmaku_weight",
            "doutv.danmaku_top_margin"
        ]
        let defaults = UserDefaults.standard
        let previous = keys.reduce(into: [String: Any?]()) {
            $0[$1] = defaults.object(forKey: $1)
        }
        defer {
            for key in keys {
                if let value = previous[key] ?? nil {
                    defaults.set(value, forKey: key)
                } else {
                    defaults.removeObject(forKey: key)
                }
            }
        }

        let model = FeedViewModel(usesFixture: true)
        model.setDanmakuFontSize(.extraLarge)
        model.setDanmakuWeight(.bold)
        model.setDanmakuTopMargin(.lower)

        XCTAssertEqual(model.danmakuFontSize, .extraLarge)
        XCTAssertEqual(model.danmakuWeight, .bold)
        XCTAssertEqual(model.danmakuTopMargin, .lower)
        XCTAssertEqual(
            defaults.string(forKey: "doutv.danmaku_font_size"),
            FeedDanmakuFontSize.extraLarge.rawValue
        )
        XCTAssertEqual(
            defaults.string(forKey: "doutv.danmaku_weight"),
            FeedDanmakuWeight.bold.rawValue
        )
        XCTAssertEqual(
            defaults.string(forKey: "doutv.danmaku_top_margin"),
            FeedDanmakuTopMargin.lower.rawValue
        )

        let restored = FeedViewModel(usesFixture: true)
        XCTAssertEqual(restored.danmakuFontSize, .extraLarge)
        XCTAssertEqual(restored.danmakuWeight, .bold)
        XCTAssertEqual(restored.danmakuTopMargin, .lower)

        restored.resetPlaybackSettings()
        XCTAssertEqual(restored.danmakuFontSize, .standard)
        XCTAssertEqual(restored.danmakuWeight, .semibold)
        XCTAssertEqual(restored.danmakuTopMargin, .standard)
    }

    func testDanmakuUsesDefaultRegionLaneAndTravelMetrics() {
        let region = TVFeedDanmakuLayout.region(
            height: 1_080,
            topInset: 60
        )

        XCTAssertEqual(TVFeedDanmakuLayout.topSpacing, 28)
        XCTAssertEqual(region.top, 88)
        XCTAssertEqual(region.bottom, 360)
        XCTAssertEqual(TVFeedDanmakuLayout.laneHeight, 48)
        XCTAssertEqual(TVFeedDanmakuLayout.fontSize, 26)
        XCTAssertEqual(
            TVFeedDanmakuLayout.travelSeconds(
                width: 0,
                screen: 1_920
            ),
            8.5,
            accuracy: 0.001
        )
        XCTAssertEqual(
            TVFeedDanmakuLayout.travelSeconds(
                width: 1_152,
                screen: 1_920
            ),
            6,
            accuracy: 0.001
        )
    }

    @MainActor
    func testBlockedKeywordImmediatelyRemovesMatchingCurrentVideo() async {
        let defaults = UserDefaults.standard
        let previous = defaults.stringArray(
            forKey: "doutv.blocked_keywords"
        )
        defaults.removeObject(forKey: "doutv.blocked_keywords")
        defer {
            if let previous {
                defaults.set(previous, forKey: "doutv.blocked_keywords")
            } else {
                defaults.removeObject(forKey: "doutv.blocked_keywords")
            }
        }

        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let blockedID = try! XCTUnwrap(model.current?.id)
        let blockedTitle = try! XCTUnwrap(model.current?.desc)
        let keyword = String(blockedTitle.prefix(4))

        model.addBlockedKeyword(keyword)

        XCTAssertNotEqual(model.current?.id, blockedID)
        XCTAssertFalse(model.current?.desc.contains(keyword) == true)
    }

    @MainActor
    func testProgressAutoHideRestartsWhenPlaybackResumes() async {
        let model = FeedViewModel(
            usesFixture: true,
            progressAutoHideDelay: .milliseconds(80)
        )
        await model.start()
        var cancellables = Set<AnyCancellable>()
        let autoHide = expectation(description: "progress auto-hide")
        model.$progressAutoHideRequest
            .dropFirst()
            .filter { $0 > 0 }
            .prefix(1)
            .sink { _ in autoHide.fulfill() }
            .store(in: &cancellables)

        model.playback.setRate(1)
        model.showPlayerProgress()
        XCTAssertTrue(model.progressVisible)

        model.playback.setRate(0)
        try? await Task.sleep(for: .milliseconds(160))
        XCTAssertEqual(model.progressAutoHideRequest, 0)
        XCTAssertTrue(model.progressVisible)

        model.playback.setRate(1)
        await fulfillment(of: [autoHide], timeout: 2)
        XCTAssertEqual(model.progressAutoHideRequest, 1)
        XCTAssertTrue(model.progressVisible)
    }

    @MainActor
    func testPlayerSurfaceAppliesFitGravityWithoutImplicitAnimation() {
        let view = PlayerLayerView()
        view.frame = CGRect(x: 0, y: 0, width: 640, height: 360)
        let player = AVPlayer()

        view.update(player: player, videoGravity: .resizeAspect)

        XCTAssertTrue(view.playerLayer.player === player)
        XCTAssertEqual(view.playerLayer.videoGravity, .resizeAspect)
        XCTAssertEqual(view.playerLayer.frame, view.bounds)
        XCTAssertNil(view.playerLayer.animation(forKey: "contents"))
        XCTAssertNil(view.playerLayer.animation(forKey: "videoGravity"))

        let previousLayer = view.playerLayer
        let nextPlayer = AVPlayer()
        view.update(player: nextPlayer, videoGravity: .resizeAspect)

        XCTAssertFalse(view.playerLayer === previousLayer)
        XCTAssertNil(previousLayer.player)
        XCTAssertNil(previousLayer.superlayer)
        XCTAssertTrue(view.playerLayer.player === nextPlayer)
        XCTAssertEqual(view.playerLayer.videoGravity, .resizeAspect)
        XCTAssertEqual(view.playerLayer.frame, view.bounds)
        XCTAssertEqual(view.playerLayer.animationKeys() ?? [], [])
    }

    @MainActor
    func testPagingAndPlaybackReloadDoNotRevealProgress() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        model.showPlayerProgress(autoHide: false)
        model.advance(.next)
        XCTAssertFalse(model.progressVisible)
        model.togglePlayback()
        XCTAssertFalse(model.progressVisible)
    }

    @MainActor
    func testCoverLoginRoundTripDoesNotRevealProgress() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        model.showPlayerProgress(autoHide: false)

        model.beginCover()
        XCTAssertFalse(model.progressVisible)

        model.endCover()
        XCTAssertFalse(model.progressVisible)
        XCTAssertFalse(model.isPlaying)
    }

    @MainActor
    func testAdjacentPlaybackIsPreparedAndReused() {
        let playback = PlaybackController()
        let firstURL = URL(fileURLWithPath: "/tmp/doutv-preload-first.mp4")
        let secondURL = URL(fileURLWithPath: "/tmp/doutv-preload-second.mp4")
        let thirdURL = URL(fileURLWithPath: "/tmp/doutv-preload-third.mp4")
        let first = FeedItem(
            id: "preload-first",
            desc: "First",
            width: 1_080,
            height: 1_920,
            duration: 10,
            author: FeedAuthor(name: "Fixture")
        )
        let second = FeedItem(
            id: "preload-second",
            desc: "Second",
            width: 1_080,
            height: 1_920,
            duration: 10,
            author: FeedAuthor(name: "Fixture")
        )
        let third = FeedItem(
            id: "preload-third",
            desc: "Third",
            width: 1_080,
            height: 1_920,
            duration: 10,
            author: FeedAuthor(name: "Fixture")
        )

        playback.load(
            first,
            playbackURL: firstURL,
            autoplay: false,
            upcoming: PlaybackSource(
                itemID: second.id,
                url: secondURL
            )
        )
        XCTAssertEqual(
            playback.preparedPlaybackItemIDs,
            Set([second.id])
        )

        playback.load(
            second,
            playbackURL: secondURL,
            autoplay: false,
            upcoming: PlaybackSource(
                itemID: third.id,
                url: thirdURL
            ),
            reusePreparedItem: true
        )
        XCTAssertEqual(
            playback.preparedPlaybackItemIDs,
            Set([first.id, third.id])
        )
        let thirdIdentity = playback
            .preparedPlayerObjectIdentifiersForTesting[third.id]
        XCTAssertNotNil(thirdIdentity)

        playback.load(
            first,
            playbackURL: firstURL,
            autoplay: false,
            upcoming: PlaybackSource(
                itemID: second.id,
                url: secondURL
            ),
            reusePreparedItem: true,
            restartPreparedItem: true
        )
        XCTAssertEqual(
            playback.preparedPlaybackItemIDs,
            Set([second.id, third.id])
        )
        XCTAssertEqual(
            playback.preparedPlayerObjectIdentifiersForTesting[third.id],
            thirdIdentity
        )

        playback.load(
            second,
            playbackURL: secondURL,
            autoplay: false,
            upcoming: PlaybackSource(
                itemID: third.id,
                url: thirdURL
            ),
            reusePreparedItem: true
        )
        XCTAssertEqual(
            playback.preparedPlaybackItemIDs,
            Set([first.id, third.id])
        )
        XCTAssertEqual(
            playback.preparedPlayerObjectIdentifiersForTesting[third.id],
            thirdIdentity
        )
        XCTAssertLessThanOrEqual(playback.preparedPlaybackItemIDs.count, 3)
        playback.cancelPreloading()
        XCTAssertTrue(playback.preparedPlaybackItemIDs.isEmpty)
        playback.pause()
    }

    @MainActor
    func testPreloaderPrefillsThreeUpcomingVideosAndPrerollsOnlyNext() async {
        let playback = PlaybackController(
            observesPreparedPlaybackFailures: false
        )
        let current = FeedItem(
            id: "preload-current",
            desc: "Current",
            width: 1_080,
            height: 1_920,
            duration: 10,
            author: FeedAuthor(name: "Fixture")
        )
        let sources = (1...4).map { index in
            PlaybackSource(
                itemID: "preload-window-\(index)",
                url: URL(
                    fileURLWithPath:
                        "/tmp/doutv-preload-window-\(index).mp4"
                )
            )
        }

        playback.load(
            current,
            playbackURL: URL(
                fileURLWithPath: "/tmp/doutv-preload-current.mp4"
            ),
            autoplay: false,
            upcomingSources: sources
        )
        try? await Task.sleep(for: .milliseconds(80))

        XCTAssertEqual(
            playback.preparedPlaybackItemIDs,
            Set(sources.prefix(3).map(\.itemID))
        )
        XCTAssertEqual(
            playback.preparedForwardBufferDurationsForTesting,
            [
                sources[0].itemID: 0,
                sources[1].itemID: 15,
                sources[2].itemID: 15
            ]
        )
        XCTAssertEqual(
            playback.preparedPrerollEligibilityForTesting,
            [
                sources[0].itemID: true,
                sources[1].itemID: false,
                sources[2].itemID: false
            ]
        )

        playback.cancelPreloading()
        playback.pause()
    }

    @MainActor
    func testMemoryWarningCancelsPreloadedPlayers() async {
        let playback = PlaybackController()
        let firstURL = URL(fileURLWithPath: "/tmp/doutv-memory-first.mp4")
        let secondURL = URL(fileURLWithPath: "/tmp/doutv-memory-second.mp4")
        let first = FeedItem(
            id: "memory-first",
            desc: "First",
            width: 1_080,
            height: 1_920,
            duration: 10,
            author: FeedAuthor(name: "Fixture")
        )
        let second = FeedItem(
            id: "memory-second",
            desc: "Second",
            width: 1_080,
            height: 1_920,
            duration: 10,
            author: FeedAuthor(name: "Fixture")
        )

        playback.load(
            first,
            playbackURL: firstURL,
            autoplay: false,
            upcoming: PlaybackSource(
                itemID: second.id,
                url: secondURL
            )
        )
        XCTAssertEqual(
            playback.preparedPlaybackItemIDs,
            Set([second.id])
        )

        NotificationCenter.default.post(
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
        try? await Task.sleep(for: .milliseconds(100))

        XCTAssertTrue(playback.preparedPlaybackItemIDs.isEmpty)
        playback.pause()
    }

    @MainActor
    func testFixtureRefreshPublishesInProgressState() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        let refresh = Task { await model.refresh() }
        try? await Task.sleep(for: .milliseconds(100))

        XCTAssertTrue(model.refreshing)
        await refresh.value
        XCTAssertFalse(model.refreshing)
        XCTAssertEqual(model.current?.id, TVDemoData.items.first?.id)
    }

    @MainActor
    func testFixtureCommentsExposePaginationCompletion() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        await model.loadComments()

        XCTAssertFalse(model.comments.isEmpty)
        XCTAssertFalse(model.commentHasMore)
        XCTAssertNil(model.commentLoadError)
        let initialIDs = model.comments.map(\.id)

        await model.loadComments(reset: false)
        XCTAssertEqual(model.comments.map(\.id), initialIDs)
    }

    @MainActor
    func testPlaybackSettingsResetToTVDefaults() async {
        let defaults = UserDefaults.standard
        let keys = [
            "doutv.playback_rate",
            "doutv.muted",
            "doutv.auto_next",
            "doutv.auto_next.default_on_v1"
        ]
        for key in keys {
            defaults.removeObject(forKey: key)
        }
        defer {
            for key in keys {
                defaults.removeObject(forKey: key)
            }
        }
        defaults.set(false, forKey: "doutv.auto_next")

        let model = FeedViewModel(usesFixture: true)
        XCTAssertTrue(model.autoNext)
        await model.start()
        model.setPlaybackRate(1.5)
        if !model.isMuted {
            model.toggleMuted()
        }

        model.resetPlaybackSettings()

        XCTAssertEqual(model.playbackRate, 1)
        XCTAssertFalse(model.isMuted)
        XCTAssertTrue(model.autoNext)
        XCTAssertEqual(defaults.float(forKey: "doutv.playback_rate"), 1)
        XCTAssertFalse(defaults.bool(forKey: "doutv.muted"))
        XCTAssertTrue(defaults.bool(forKey: "doutv.auto_next"))
    }

    @MainActor
    func testCompletedPlaybackAdvancesToNextByDefault() async {
        let defaults = UserDefaults.standard
        let keys = [
            "doutv.auto_next",
            "doutv.auto_next.default_on_v1"
        ]
        for key in keys {
            defaults.removeObject(forKey: key)
        }
        defer {
            for key in keys {
                defaults.removeObject(forKey: key)
            }
        }
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let firstID = try! XCTUnwrap(model.current?.id)
        let nextID = try! XCTUnwrap(
            model.sequence.items.first(where: { $0.id != firstID })?.id
        )

        XCTAssertTrue(model.autoNext)
        model.playback.onEnded?()

        XCTAssertEqual(model.current?.id, nextID)
    }

    @MainActor
    func testLikeIsOptimisticInFixtureMode() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let id = try! XCTUnwrap(model.current?.id)

        model.toggleLike()

        XCTAssertTrue(model.liked.contains(id))
    }

    @MainActor
    func testWatchLaterToggleUsesFixtureNetworkState() async {
        let model = FeedViewModel(usesFixture: true)
        model.client.sessionCookies.set("sessionid", "watchlater-test")
        model.client.refreshAuthState()
        defer {
            model.client.sessionCookies.clear()
            model.client.refreshAuthState()
        }
        await model.start()
        let id = try! XCTUnwrap(model.current?.id)

        await model.toggleCurrentWatchLater()

        XCTAssertTrue(model.currentIsInWatchLater)
        XCTAssertEqual(model.libraryItems(for: .watchLater).first?.id, id)

        await model.toggleCurrentWatchLater()

        XCTAssertFalse(model.currentIsInWatchLater)
    }

    @MainActor
    func testProfileLibrariesLoadAllKindsConcurrentlyInFixtureMode() async {
        let model = FeedViewModel(usesFixture: true)
        model.client.sessionCookies.set("sessionid", "library-test")
        model.client.refreshAuthState()
        defer {
            model.client.sessionCookies.clear()
            model.client.refreshAuthState()
        }

        await model.loadProfileLibraries(force: true)

        for kind in DouyinLibraryKind.allCases {
            XCTAssertFalse(
                model.libraryItems(for: kind).isEmpty,
                "\(kind.title) should be populated"
            )
            XCTAssertFalse(model.isLibraryLoading(kind))
            XCTAssertNil(model.libraryError(for: kind))
        }
    }

    @MainActor
    func testNonRecommendationChannelExplainsTVLimitation() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let recommendationID = model.current?.id
        model.seek(by: 4)
        let recommendationTime = model.playback.currentTime

        model.selectChannel(.following)

        XCTAssertEqual(model.selectedChannel, .following)
        XCTAssertNotNil(model.channelMessage)
        XCTAssertEqual(model.current?.id, recommendationID)
        XCTAssertFalse(model.isFeedContentVisible)
        XCTAssertTrue(model.requiresFollowingLogin)

        model.selectChannel(.recommended)

        XCTAssertTrue(model.isFeedContentVisible)
        XCTAssertFalse(model.requiresFollowingLogin)
        XCTAssertEqual(model.current?.id, recommendationID)
        XCTAssertEqual(
            model.playback.currentTime,
            recommendationTime,
            accuracy: 0.1
        )
    }

    @MainActor
    func testSelectingAnotherItemLoadsIt() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let target = try! XCTUnwrap(model.sequence.items.dropFirst().first?.id)

        model.select(id: target)

        XCTAssertEqual(model.current?.id, target)
    }

    @MainActor
    func testReturningToFeedRestoresTheSameWorkPausedAtItsStoredTime() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let itemID = try! XCTUnwrap(model.current?.id)
        model.seek(by: 4)
        let storedTime = model.playback.currentTime
        XCTAssertGreaterThan(storedTime, 0)

        model.setFeedPresentationActive(false)
        model.pauseForInactivity()
        XCTAssertFalse(model.playback.isPlaying)

        model.selectChannel(.recommended)
        model.setFeedPresentationActive(true)
        model.showPlayerProgress(autoHide: false)

        XCTAssertEqual(model.current?.id, itemID)
        XCTAssertEqual(model.playback.currentTime, storedTime, accuracy: 0.1)
        XCTAssertEqual(
            model.playback.displayTime,
            storedTime,
            accuracy: 0.1
        )
        XCTAssertFalse(model.playback.isPlaying)
        XCTAssertFalse(model.playerState.isPlaying)
        XCTAssertTrue(model.progressVisible)
    }

    @MainActor
    func testFixtureSearchKeepsInputFlowAvailable() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        await model.search("城市")

        XCTAssertEqual(model.searchKeyword, "城市")
        XCTAssertFalse(model.searchVideoResults.isEmpty)
        XCTAssertEqual(model.searchHistory.first, "城市")
        XCTAssertNil(model.searchError)
    }

    @MainActor
    func testSearchResultSurvivesReturnToRecommendationSidebar() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        await model.search("城市")
        let result = try! XCTUnwrap(model.searchVideoResults.first)

        model.playSearchResult(result)
        model.selectChannel(.recommended)

        XCTAssertEqual(model.current?.id, result.id)
    }

    @MainActor
    func testFixtureLoginProducesScannableQRCodeState() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        await model.login.start()

        XCTAssertEqual(model.login.phase, .waiting)
        XCTAssertNotNil(model.login.qrImageData)
        model.login.cancel()
    }

    @MainActor
    func testLiveBrowserLoadsRoomsWithoutAutoplayingAChannel() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        await model.loadLiveRooms()

        XCTAssertEqual(model.liveRooms.count, 2)
        XCTAssertNil(model.currentLiveRoom)
        XCTAssertNil(model.currentLiveIndex)
    }

    @MainActor
    func testSelectingLiveSidebarDoesNotEnterAPlayer() async {
        let model = FeedViewModel(usesFixture: true)
        await model.start()

        model.selectChannel(.live)

        XCTAssertEqual(model.selectedChannel, .live)
        XCTAssertTrue(model.liveRooms.isEmpty)
        XCTAssertNil(model.currentLiveRoom)
    }

    @MainActor
    func testFixtureLiveChatHasMessagesAvailableToTheSidePanel() async {
        let model = FeedViewModel(usesFixture: true)
        await model.loadLiveRooms()
        let room = try! XCTUnwrap(model.liveRooms.first)

        model.playLive(room)
        model.prepareLiveChat(for: room)

        XCTAssertEqual(model.currentLiveRoom?.id, room.id)
        XCTAssertFalse(model.liveChatMessages.isEmpty)
        XCTAssertNil(model.liveChatError)
    }

    @MainActor
    func testLivePlaybackStartsWithPlayerFocusAndHiddenControls() async {
        let model = FeedViewModel(usesFixture: true)
        await model.loadLiveRooms()
        let room = try! XCTUnwrap(model.liveRooms.first)

        model.playLive(room)

        XCTAssertEqual(model.currentLiveRoom?.id, room.id)
        XCTAssertTrue(model.playback.isPlaying)
        XCTAssertTrue(model.playback.hasReadyMedia)
        XCTAssertFalse(model.controlsVisible)

        model.toggleLivePlayback()

        XCTAssertFalse(model.playback.isPlaying)
        XCTAssertFalse(model.controlsVisible)
    }

    @MainActor
    func testLivePlaybackOwnsASeparateRouteUntilClosed() async {
        let model = FeedViewModel(usesFixture: true)
        await model.loadLiveRooms()
        let room = try! XCTUnwrap(model.liveRooms.first)
        model.resetFocusRoute(
            to: "route.root.live",
            focusScopeID: "root.live.focus"
        )

        model.playLive(room)

        let context = try! XCTUnwrap(model.livePlaybackContext)
        XCTAssertEqual(context.initialRoom.id, room.id)
        XCTAssertEqual(model.activeRouteID, "route.live.playback.page")
        XCTAssertTrue(model.isFocusRouteActive(context.routeToken))
        XCTAssertTrue(model.playback.isPlaying)

        model.endLivePlayback()

        XCTAssertNil(model.livePlaybackContext)
        XCTAssertEqual(model.activeRouteID, "route.root.live")
        XCTAssertFalse(model.playback.isPlaying)
    }

    @MainActor
    func testFixtureAuthorWorksArePlayableAndUnique() async throws {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let item = try XCTUnwrap(model.current)

        let page = try await model.fetchAuthorWorks(for: item)

        XCTAssertEqual(page.status, 200)
        XCTAssertGreaterThan(page.items.count, 1)
        XCTAssertEqual(Set(page.items.map(\.id)).count, page.items.count)
        XCTAssertTrue(page.items.allSatisfy { $0.isPlayable })
        XCTAssertTrue(page.items.allSatisfy { $0.author == item.author })
    }

    @MainActor
    func testAuthorPlaybackRestoresUnderlyingFeed() async throws {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let original = try XCTUnwrap(model.current)
        let page = try await model.fetchAuthorWorks(for: original)
        let firstWorkID = try XCTUnwrap(page.items.first?.id)
        let authorWorkIDs = Set(page.items.map(\.id))
        let start = try XCTUnwrap(page.items.dropFirst().first)
        let otherAuthor = FeedItem(
            id: "other-author-work",
            desc: "other",
            width: 1080,
            height: 1920,
            duration: 15,
            play: "https://cdn.example/other.mp4",
            author: FeedAuthor(name: "Other Author")
        )

        XCTAssertTrue(
            model.presentDetachedAuthorPlayback(
                works: page.items + [otherAuthor],
                startID: start.id,
                authorName: original.author.name,
                sourceItem: original,
                profile: original.author.profile(),
                cursor: "10",
                hasMore: false
            )
        )
        let session = try XCTUnwrap(
            model.detachedAuthorPlaybackSession
        )

        XCTAssertEqual(model.current?.id, original.id)
        XCTAssertEqual(session.current?.id, start.id)
        XCTAssertNotNil(session.authorPlaybackContext)
        XCTAssertFalse(session.progressVisible)
        XCTAssertEqual(session.authorPlaybackContext?.isAuthorScoped, true)
        XCTAssertTrue(
            session.sequence.items.allSatisfy {
                $0.author.name == original.author.name
            }
        )
        XCTAssertFalse(
            session.sequence.items.contains(where: { $0.id == otherAuthor.id })
        )
        XCTAssertEqual(
            session.authorPlaybackPanelSeed?.items.map(\.id),
            session.sequence.items.map(\.id)
        )
        XCTAssertEqual(session.authorPlaybackPanelSeed?.cursor, "10")
        XCTAssertEqual(session.authorPlaybackPanelSeed?.hasMore, false)

        session.advance(.next)
        let firstNextID = try XCTUnwrap(session.current?.id)
        XCTAssertNotEqual(firstNextID, start.id)
        XCTAssertTrue(authorWorkIDs.contains(firstNextID))

        session.advance(.next)
        let secondNextID = try XCTUnwrap(session.current?.id)
        if secondNextID != firstNextID {
            XCTAssertTrue(authorWorkIDs.contains(secondNextID))
        }

        session.advance(.previous)
        if secondNextID != firstNextID {
            XCTAssertEqual(session.current?.id, firstNextID)
            session.advance(.previous)
        }
        XCTAssertEqual(session.current?.id, start.id)

        // Start is the second fixture work. One additional Up reaches the first
        // author work; another Up remains there instead of escaping the queue.
        session.advance(.previous)
        XCTAssertEqual(session.current?.id, firstWorkID)
        XCTAssertTrue(authorWorkIDs.contains(try XCTUnwrap(session.current?.id)))
        session.advance(.previous)
        XCTAssertEqual(session.current?.id, firstWorkID)
        XCTAssertTrue(authorWorkIDs.contains(try XCTUnwrap(session.current?.id)))

        model.endDetachedAuthorPlayback()

        XCTAssertNil(model.detachedAuthorPlaybackSession)
        XCTAssertEqual(model.current?.id, original.id)
        XCTAssertFalse(model.progressVisible)
    }

    @MainActor
    func testDetachedAuthorPlaybackOwnsIndependentStateAndSeed()
        async throws {
        let source = FeedViewModel(usesFixture: true)
        await source.start()
        let sourceItem = try XCTUnwrap(source.current)
        let sourceSequenceIDs = source.sequence.items.map(\.id)
        let sourcePlayback = ObjectIdentifier(source.playback)
        let page = try await source.fetchAuthorWorks(for: sourceItem)
        let selected = try XCTUnwrap(page.items.dropFirst().first)

        let presented = source.presentDetachedAuthorPlayback(
            works: page.items,
            startID: selected.id,
            authorName: sourceItem.author.name,
            sourceItem: sourceItem,
            profile: sourceItem.author.profile(),
            cursor: "20",
            hasMore: true
        )

        XCTAssertTrue(presented)
        XCTAssertEqual(source.current?.id, sourceItem.id)
        XCTAssertEqual(source.sequence.items.map(\.id), sourceSequenceIDs)
        XCTAssertNil(source.authorPlaybackContext)
        XCTAssertFalse(source.playback.isPlaying)

        let session = try XCTUnwrap(
            source.detachedAuthorPlaybackSession
        )
        XCTAssertNotEqual(ObjectIdentifier(session.playback), sourcePlayback)
        XCTAssertEqual(session.current?.id, selected.id)
        XCTAssertEqual(
            session.sequence.items.map(\.id),
            page.items.map(\.id)
        )
        XCTAssertEqual(
            session.authorPlaybackContext?.authorName,
            sourceItem.author.name
        )
        XCTAssertEqual(
            session.authorPlaybackPanelSeed?.cursor,
            "20"
        )
        XCTAssertEqual(
            session.authorPlaybackPanelSeed?.hasMore,
            true
        )

        let cache = try XCTUnwrap(
            session.authorPlaybackUIState.authorPanelCache
        )
        XCTAssertEqual(cache.pager.items.map(\.id), page.items.map(\.id))
        XCTAssertEqual(cache.pager.cursor, "20")
        XCTAssertTrue(cache.pager.hasMore)
        XCTAssertTrue(cache.worksLoaded)
        XCTAssertEqual(cache.worksLoadCount, 0)
        XCTAssertEqual(cache.profileLoadCount, 0)

        source.endDetachedAuthorPlayback()

        XCTAssertNil(source.detachedAuthorPlaybackSession)
        XCTAssertEqual(source.current?.id, sourceItem.id)
        XCTAssertEqual(source.sequence.items.map(\.id), sourceSequenceIDs)
        XCTAssertEqual(
            ObjectIdentifier(source.playback),
            sourcePlayback
        )
        XCTAssertTrue(source.playback.isPlaying)
    }

    @MainActor
    func testNestedAuthorPlaybackPushesIndependentSessions()
        async throws {
        let source = FeedViewModel(usesFixture: true)
        await source.start()
        let sourceItem = try XCTUnwrap(source.current)
        let sourceSequenceIDs = source.sequence.items.map(\.id)
        let firstPage = try await source.fetchAuthorWorks(for: sourceItem)
        let firstWorks = FeedSequencer.uniquePlayable(firstPage.items)
        XCTAssertGreaterThanOrEqual(firstWorks.count, 2)

        let pageAWork = firstWorks[0]
        let pageBWork = firstWorks[1]
        XCTAssertTrue(
            source.presentDetachedAuthorPlayback(
                works: firstWorks,
                startID: pageAWork.id,
                authorName: sourceItem.author.name,
                sourceItem: sourceItem,
                profile: sourceItem.author.profile(),
                cursor: firstPage.cursor ?? "0",
                hasMore: firstPage.hasMore
            )
        )
        let pageA = try XCTUnwrap(
            source.detachedAuthorPlaybackSession
        )
        let pageAInstanceID = pageA.playbackPageInstanceID
        let pageASequenceIDs = pageA.sequence.items.map(\.id)

        let secondPage = try await pageA.fetchAuthorWorks(
            for: try XCTUnwrap(pageA.current)
        )
        XCTAssertTrue(
            pageA.presentDetachedAuthorPlayback(
                works: secondPage.items,
                startID: pageBWork.id,
                authorName: sourceItem.author.name,
                sourceItem: sourceItem,
                profile: sourceItem.author.profile(),
                cursor: secondPage.cursor ?? "0",
                hasMore: secondPage.hasMore
            )
        )
        let pageB = try XCTUnwrap(
            pageA.detachedAuthorPlaybackSession
        )

        XCTAssertNotEqual(
            pageA.playbackPageInstanceID,
            pageB.playbackPageInstanceID
        )
        XCTAssertEqual(
            pageA.playbackPageParentInstanceID,
            source.playbackPageInstanceID
        )
        XCTAssertEqual(
            pageB.playbackPageParentInstanceID,
            pageA.playbackPageInstanceID
        )
        XCTAssertTrue(source.detachedAuthorPlaybackSession === pageA)
        XCTAssertEqual(pageA.current?.id, pageAWork.id)
        XCTAssertEqual(pageA.sequence.items.map(\.id), pageASequenceIDs)
        XCTAssertEqual(pageB.current?.id, pageBWork.id)
        XCTAssertNotEqual(ObjectIdentifier(pageA), ObjectIdentifier(pageB))
        XCTAssertFalse(pageA.playback.isPlaying)

        pageA.endDetachedAuthorPlayback()

        XCTAssertNil(pageA.detachedAuthorPlaybackSession)
        XCTAssertEqual(pageA.current?.id, pageAWork.id)
        XCTAssertEqual(pageA.playbackPageInstanceID, pageAInstanceID)
        XCTAssertEqual(pageA.playbackPageParentInstanceID, source.playbackPageInstanceID)
        XCTAssertTrue(pageA.playback.isPlaying)
        XCTAssertTrue(source.detachedAuthorPlaybackSession === pageA)

        source.endDetachedAuthorPlayback()

        XCTAssertNil(source.detachedAuthorPlaybackSession)
        XCTAssertEqual(source.current?.id, sourceItem.id)
        XCTAssertEqual(source.sequence.items.map(\.id), sourceSequenceIDs)
    }

    @MainActor
    func testLibraryPlaybackUsesRootQueueAndRestoresRecommendationSnapshot()
        async throws {
        let model = FeedViewModel(usesFixture: true)
        model.client.sessionCookies.set("sessionid", "library-test-session")
        model.client.sessionCookies.set("uid_tt", "library-test-account")
        model.client.refreshAuthState()
        await model.start()
        let original = try XCTUnwrap(model.current)
        model.pauseForInactivity()
        await model.loadLibrary(.posts)
        let libraryItem = try XCTUnwrap(
            model.libraryItems(for: .posts).first
        )

        XCTAssertTrue(
            model.beginLibraryPlayback(libraryItem, kind: .posts)
        )

        let context = try XCTUnwrap(model.queuePlaybackContext)
        XCTAssertEqual(context.source, .library(.posts))
        XCTAssertEqual(context.sourceItemID, libraryItem.id)
        XCTAssertEqual(model.current?.id, libraryItem.id)
        XCTAssertTrue(model.sequence.items.allSatisfy(\.isPlayable))
        XCTAssertNotNil(model.queuePlaybackContext?.routeToken)
        XCTAssertFalse(model.progressVisible)
        XCTAssertNotNil(model.authorPanelSeed(for: libraryItem))

        model.endQueuePlayback()

        XCTAssertNil(model.queuePlaybackContext)
        XCTAssertEqual(model.current?.id, original.id)
        XCTAssertEqual(model.selectedChannel, .recommended)
        XCTAssertFalse(model.progressVisible)
        XCTAssertFalse(model.isPlaying)
    }

    @MainActor
    func testCollectionPlaybackUsesNestedRootPageAndRestoresSnapshot()
        async throws {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let original = try XCTUnwrap(model.current)
        let originalSequence = model.sequence.items.map(\.id)
        model.pauseForInactivity()

        let router = TVAppRootRouter()
        let collectionsToken = try XCTUnwrap(
            router.pushRootPage(
                routeID: "route.collections.page",
                focusScopeID: "collections.focus",
                initialFocusControlID: "tab"
            )
        )
        let source = QueuePlaybackSource.collection(
            kind: .mix,
            topicID: "topic-42"
        )
        let playbackToken = try XCTUnwrap(
            router.pushRootPage(
                routeID: source.routeID,
                focusScopeID: source.focusScopeID,
                initialFocusControlID: "video",
                allowNested: true
            )
        )
        let items = FeedSequencer.uniquePlayable(TVDemoData.items)
        let selected = try XCTUnwrap(items.first)

        XCTAssertTrue(
            model.beginCollectionPlayback(
                items,
                startID: selected.id,
                kind: .mix,
                topicID: "topic-42",
                externalRouteToken: playbackToken
            )
        )

        let context = try XCTUnwrap(model.queuePlaybackContext)
        XCTAssertEqual(context.source, source)
        XCTAssertEqual(context.sourceItemID, selected.id)
        XCTAssertFalse(context.ownsModelRoute)
        XCTAssertTrue(
            router.isActive(instanceID: playbackToken.instanceID)
        )
        XCTAssertEqual(router.focusStack.nodes.count, 3)
        XCTAssertTrue(
            router.containsRootPage(routeID: "route.collections.page")
        )
        XCTAssertEqual(model.current?.id, selected.id)

        model.endQueuePlayback()
        XCTAssertTrue(
            router.popRootPage(matching: playbackToken.instanceID)
        )

        XCTAssertNil(model.queuePlaybackContext)
        XCTAssertEqual(model.current?.id, original.id)
        XCTAssertEqual(model.sequence.items.map(\.id), originalSequence)
        XCTAssertTrue(
            router.isActive(instanceID: collectionsToken.instanceID)
        )
        XCTAssertEqual(router.focusStack.nodes.count, 2)
        XCTAssertFalse(model.progressVisible)
        XCTAssertFalse(model.isPlaying)
    }

    @MainActor
    func testFollowAuthorOpensScopedPlaybackWithExpandedSeed() async throws {
        let model = FeedViewModel(usesFixture: true)
        await model.start()
        let original = try XCTUnwrap(model.current)
        let user = FeedRelationUser(
            uid: original.author.uid ?? "relation-author-uid",
            secUid: original.author.secUid ?? "relation-author-sec",
            name: original.author.name,
            avatar: original.author.avatar,
            signature: original.author.signature
        )
        var pager = FeedRelationsPager()
        pager.accept(
            FeedRelationPage(
                status: 200,
                items: [
                    user,
                    FeedRelationUser(
                        uid: "remaining-user",
                        secUid: "remaining-user-sec",
                        name: "下一位用户"
                    )
                ],
                cursor: FeedRelationCursor(
                    offset: 2,
                    maxTime: 3,
                    minTime: 1
                ),
                hasMore: true,
                total: 20
            )
        )
        let returnState = FeedRelationListReturnState(
            kind: .following,
            pager: pager,
            focusedUserID: user.id
        )

        await model.openAuthorPlaybackFromFollowPage(
            user,
            returnState: returnState
        )

        let context = try XCTUnwrap(model.authorPlaybackContext)
        let launch = try XCTUnwrap(context.launchContext)
        let cache = try XCTUnwrap(
            model.authorPlaybackUIState.authorPanelCache
        )
        let current = try XCTUnwrap(model.current)

        XCTAssertTrue(context.isAuthorScoped)
        XCTAssertTrue(model.authorPlaybackUIState.showAuthor)
        XCTAssertFalse(model.isPlaying)
        XCTAssertEqual(
            model.authorPlaybackUIState.authorPanelItem?.id,
            current.id
        )
        XCTAssertEqual(launch.relationKind, .following)
        XCTAssertEqual(launch.relationUserID, user.id)
        XCTAssertTrue(launch.opensAuthorPanel)
        XCTAssertEqual(
            launch.relationReturnState.focusedUserID,
            user.id
        )
        XCTAssertFalse(model.authorPlaybackInitialLoading)
        XCTAssertFalse(cache.initialPlaybackLoading)
        XCTAssertFalse(cache.pager.items.isEmpty)
        XCTAssertEqual(cache.pager.items.first?.id, current.id)
        XCTAssertTrue(
            cache.pager.items.allSatisfy {
                $0.isPlayable && launch.author.matchesAuthor(of: $0)
            }
        )
        XCTAssertEqual(
            Set(cache.pager.items.map(\.id)).count,
            cache.pager.items.count
        )

        model.endAuthorPlayback()

        XCTAssertNil(model.authorPlaybackContext)
        XCTAssertEqual(model.current?.id, original.id)
        XCTAssertFalse(model.progressVisible)
        XCTAssertFalse(model.isPlaying)
    }

    @MainActor
    func testAuthorPanelCacheSeedsCurrentQueueAndPagination() {
        let author = FeedAuthor(
            name: "cached-author",
            secUid: "cached-author-sec"
        )
        let works = ["a", "b", "c"].map { id in
            FeedItem(
                id: id,
                desc: id,
                width: 1080,
                height: 1920,
                duration: 15,
                play: "https://cdn.example/\(id).mp4",
                author: author
            )
        }
        let cache = TVAuthorPanelCache(
            item: works[1],
            initialWorks: works,
            initialCursor: "20",
            initialHasMore: true,
            accountScope: "account-a"
        )

        XCTAssertTrue(cache.matches(works[2]))
        let otherAccount = TVAuthorPanelCache(
            item: works[2],
            accountScope: "account-b"
        )
        XCTAssertFalse(
            otherAccount.matches(
                works[2],
                accountScope: "account-a"
            )
        )
        XCTAssertEqual(cache.pager.items.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(cache.pager.cursor, "20")
        XCTAssertTrue(cache.pager.hasMore)
        XCTAssertTrue(cache.worksLoaded)
        XCTAssertFalse(cache.profileLoaded)

        let prefetchSeed = TVAuthorPanelCache(
            item: works[1],
            initialWorks: works,
            initialWorksComplete: false
        )
        XCTAssertFalse(prefetchSeed.worksLoaded)
    }

    func testLiveEnterStreamsSelectsHLSURLs() {
        let data = Data(
            #"""
            {
              "status_code": 0,
              "data": {
                "data": [{
                  "status": 2,
                  "stream_url": {
                    "hls_pull_url_map": {
                      "HD1": "https://cdn.example/hevc.m3u8"
                    },
                    "live_core_sdk_data": {
                      "pull_data": {
                        "stream_data": {
                          "data": {
                            "origin": {
                              "hd": {
                                "hls": "https://cdn.example/avc.m3u8",
                                "sdk_params": "{\"VCodec\":\"h264\",\"vbitrate\":4000000}"
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }]
              }
            }
            """#.utf8
        )

        let streams = DouyinLiveEnterStreams.parse(data)

        XCTAssertEqual(
            streams?.hls["HD1"],
            "https://cdn.example/avc.m3u8"
        )
        XCTAssertFalse(streams?.hls.values.contains("https://cdn.example/hevc.m3u8") == true)
    }

    func testQueryEncodingMatchesDouyinSignerContract() {
        let query = DouyinQueryBuilder.query([
            ("browser_language", "zh-CN"),
            ("screen_width", "1920"),
            ("empty", "")
        ])

        XCTAssertEqual(
            query,
            "browser_language=zh-CN&screen_width=1920&empty="
        )
        XCTAssertEqual(DouyinQueryBuilder.enc("a b+c/d"), "a%20b%2Bc%2Fd")
    }

    func testFlexIDPreservesLargeNativeCommentIdentifiers() throws {
        let numeric = try JSONDecoder().decode(
            FlexID.self,
            from: Data("7687602515492602630".utf8)
        )
        let text = try JSONDecoder().decode(
            FlexID.self,
            from: Data(#""7687602515492602630""#.utf8)
        )

        XCTAssertEqual(numeric.value, "7687602515492602630")
        XCTAssertEqual(text.value, "7687602515492602630")
    }

    func testPublishedCommentIDUsesNestedLargeNumericCID() {
        let data = Data(
            #"{"status_code":0,"data":{"comment":{"cid":7687602515492602630}}}"#.utf8
        )

        XCTAssertEqual(
            DouyinClient.parsePublishedCommentID(data),
            "7687602515492602630"
        )
    }

    func testSM3MatchesPublishedVector() {
        let digest = DouTVSM3.hash(Array("abc".utf8))
            .map { String(format: "%02x", $0) }
            .joined()

        XCTAssertEqual(
            digest,
            "66c7f0f462eeedd9d1f2d46bdc10e4e24167c4875cf2f7a2297da02b8f4ba8e0"
        )
    }

    func testChallengeSignatureMatchesLiveCompatibleVector() {
        let signature = DouyinChallengeSigner.sign(
            site: "www.douyin.com",
            nonce: "06b164275008f1d8e4789",
            userAgent:
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) " +
                "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            timestamp: 1_700_000_000
        )

        XCTAssertEqual(
            signature,
            "_02B4Z6wo00f01JS.JgAAAIDAHniUY.tua2CUnyKAAECA55"
        )
    }

    func testRenderedSessionExtractsBrowserWebID() throws {
        let html = #"""
        <script id="RENDER_DATA" type="application/json">
        %7B%22app%22%3A%7B%22odin%22%3A%7B%22user_id%22%3A%223779439756842088%22%2C%22user_unique_id%22%3A%227716428295622084159%22%7D%7D%7D
        </script>
        """#

        XCTAssertEqual(
            DouyinRenderedSession.webID(from: Data(html.utf8)),
            "7716428295622084159"
        )
    }

    @MainActor
    func testJavaScriptCoreBridgeRunsBundledFeedMapping() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": 1,
          "aweme_list": [{
            "aweme_id": "7123456789012345678",
            "desc": "JavaScriptCore bridge fixture",
            "create_time": 1765000000,
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 32000,
              "play_addr": {"url_list": ["https://cdn.example/video.mp4"]},
              "origin_cover": {"url_list": ["https://cdn.example/cover.jpg"]},
              "bit_rate": [{
                "gear_name": "normal_720_0",
                "bit_rate": 800000,
                "play_addr": {
                  "width": 720,
                  "height": 1280,
                  "url_list": ["https://cdn.example/video-720.mp4"]
                }
              }]
            },
            "author": {
              "nickname": "bridge-author",
              "sec_uid": "sec-fixture",
              "avatar_thumb": {"url_list": ["https://cdn.example/avatar.jpg"]}
            },
            "statistics": {
              "digg_count": 42,
              "comment_count": 7,
              "collect_count": 3,
              "share_count": 1
            },
            "music": {"title": "fixture music"}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.feed,
            arguments: ["refresh": "3", "pull": "2"],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/tab/feed/?"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.status, 200)
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.items.first?.id, "7123456789012345678")
        XCTAssertEqual(page.items.first?.duration, 32)
        XCTAssertEqual(page.items.first?.author.name, "bridge-author")
        XCTAssertEqual(
            page.items.first?.play,
            "https://cdn.example/video-720.mp4"
        )
        XCTAssertEqual(page.items.first?.gears?.first?.resolution, 720)
        XCTAssertEqual(
            page.items.first?.gears?.first?.url,
            "https://cdn.example/video-720.mp4"
        )
    }

    @MainActor
    func testJavaScriptCoreBridgeReturnsScriptErrors() async {
        let engine = DouyinJavaScriptEngine()

        do {
            _ = try await engine.run(
                prelude: "",
                body: "throw new Error('intentional');",
                arguments: [:],
                requestHandler: { _ in
                    DouyinJSResponse(status: 200, body: "", url: "", headers: "")
                }
            )
            XCTFail("Expected the JavaScript exception to be surfaced")
        } catch {
            XCTAssertNotNil(error.localizedDescription)
        }
    }
}
