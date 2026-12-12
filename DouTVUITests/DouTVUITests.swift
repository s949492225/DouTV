import XCTest
import UIKit

final class DouTVUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        if name.contains("testProgressConsumesVerticalInput")
            || name.contains("testRepeatedHorizontalPress")
            || name.contains("testProgressHoldScrubs") {
            app.launchEnvironment["DOUTV_UI_PROGRESS_AUTO_HIDE_MS"] = "15000"
        }
        if name.contains("testSearch")
            || name.contains("testMenuOpensSidebarFromSearch") {
            app.launchEnvironment["DOUTV_UI_START_SECTION"] = "search"
        }
        app.launch()
    }

    @MainActor
    func testLiveAuthenticatedJourneyWithRealNetworkWhenEnabled() throws {
        guard ProcessInfo.processInfo.environment["DOUTV_UI_LIVE_E2E"] == "1" else {
            throw XCTSkip("Run with TEST_RUNNER_DOUTV_UI_LIVE_E2E=1")
        }
        let requiresPersistedSession = ProcessInfo.processInfo.environment[
            "DOUTV_UI_LIVE_E2E_REQUIRE_PERSISTED_SESSION"
        ] == "1"

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_FIXTURE")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_AUTHENTICATED")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_START_SECTION")
        app.launch()

        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 8))
        attach("live-e2e-recommendation")

        selectLiveSidebarItem("doutv.navigation.关注")
        let channelLogin = app.buttons["doutv.channel.login"]
        if channelLogin.waitForExistence(timeout: 3) {
            XCTAssertFalse(
                requiresPersistedSession,
                "The saved Douyin session was not restored after relaunch"
            )
            guard !requiresPersistedSession else { return }
            XCTAssertTrue(waitUntilFocused(channelLogin, timeout: 3))
            press(.select)
            let qr = app.images["doutv.login.qr"]
            XCTAssertTrue(qr.waitForExistence(timeout: 30))
            attach("live-e2e-login-qr")
            XCTAssertTrue(qr.waitForNonExistence(timeout: 300))
        }
        XCTAssertTrue(playback.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["doutv.channel.login"].exists)
        attach("live-e2e-following")

        selectLiveSidebarItem("doutv.navigation.直播")
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.title"]
                .waitForExistence(timeout: 30)
        )
        XCTAssertFalse(app.buttons["doutv.live.browser.retry"].exists)
        attach("live-e2e-live-browser")

        selectLiveSidebarItem("doutv.navigation.搜索")
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.search.bar"]
                .waitForExistence(timeout: 20)
        )
        attach("live-e2e-search")

        selectLiveSidebarItem("doutv.navigation.消息")
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.messages.page"]
                .waitForExistence(timeout: 30)
        )
        XCTAssertFalse(app.buttons["doutv.messages.retry"].exists)
        attach("live-e2e-messages")

        selectLiveSidebarItem("doutv.sidebar.profile")
        XCTAssertTrue(
            app.staticTexts["profile.header.title"]
                .waitForExistence(timeout: 30)
        )
        XCTAssertFalse(app.buttons["profile.login"].exists)
        attach("live-e2e-profile")
    }

    @MainActor
    func testSystemPlaybackReferenceControlsWhenEnabled() throws {
        guard
            ProcessInfo.processInfo.environment[
                "DOUTV_UI_SYSTEM_REFERENCE"
            ] == "1"
        else {
            throw XCTSkip("Run with TEST_RUNNER_DOUTV_UI_SYSTEM_REFERENCE=1")
        }

        app.terminate()
        app.launchEnvironment.removeAll()
        app.launchEnvironment["DOUTV_SYSTEM_PLAYER_REFERENCE"] = "1"
        app.launchEnvironment["DOUTV_SYSTEM_PLAYER_REFERENCE_URL"] =
            "https://devstreaming-cdn.apple.com/videos/streaming/examples/" +
            "bipbop_4x3/bipbop_4x3_variant.m3u8"
        app.launch()

        let reference = app.descendants(matching: .any)[
            "doutv.system-playback-reference"
        ]
        XCTAssertTrue(reference.waitForExistence(timeout: 20))
        pause(3)
        press(.select)
        pause(1)
        attach("system-player-reference-controls")
    }

    @MainActor
    func testLiveNeighborPreloadUsesDecodedPlayerWhenEnabled() throws {
        guard ProcessInfo.processInfo.environment[
            "DOUTV_UI_LIVE_WARM_E2E"
        ] == "1" else {
            throw XCTSkip("Run with TEST_RUNNER_DOUTV_UI_LIVE_WARM_E2E=1")
        }

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_FIXTURE")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_AUTHENTICATED")
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "live"
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.title"]
                .waitForExistence(timeout: 30)
        )
        let roomQuery = app.buttons.matching(
            NSPredicate(
                format:
                    "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                "doutv.live.featured.",
                "doutv.live.followed.",
                "doutv.live.room."
            )
        )
        XCTAssertTrue(roomQuery.firstMatch.waitForExistence(timeout: 30))
        let rooms = roomQuery.allElementsBoundByIndex
        XCTAssertTrue(waitUntilAnyFocused(rooms, timeout: 10))
        press(.select)

        let surface = app.buttons["doutv.live.player.surface"]
        let title = app.staticTexts["doutv.live.player.title"]
        XCTAssertTrue(surface.waitForExistence(timeout: 20))
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilFocused(surface, timeout: 10))
        let firstTitle = title.label
        attach("live-warm-first-room")

        let warmStatus = app.descendants(matching: .any)[
            "doutv.live.warm.status"
        ]
        XCTAssertTrue(warmStatus.waitForExistence(timeout: 3))
        let warmReady = XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "value == %@",
                "已预热出画"
            ),
            object: warmStatus
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [warmReady], timeout: 20),
            .completed
        )
        press(.up)
        let footerRooms = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "doutv.live.footer.room."
            )
        )
        XCTAssertTrue(footerRooms.firstMatch.waitForExistence(timeout: 8))
        let footerItems = footerRooms.allElementsBoundByIndex
        XCTAssertTrue(waitUntilAnyFocused(footerItems, timeout: 8))
        press(.right)
        pause(0.6)
        press(.select)

        let switched = XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "label != %@",
                firstTitle
            ),
            object: title
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [switched], timeout: 12),
            .completed
        )
        pause(1.5)
        let value = title.value as? String
        XCTAssertTrue(
            value?.contains("已预热出画") == true,
            "Expected the second live room to adopt the decoded warm player, got \(value ?? "nil")"
        )
        attach("live-warm-second-room")
    }

    @MainActor
    func testMessagesPreloadUsesPreparedDataWhenEnabled() throws {
        guard ProcessInfo.processInfo.environment[
            "DOUTV_UI_MESSAGE_PREWARM_E2E"
        ] == "1" else {
            throw XCTSkip("Run with TEST_RUNNER_DOUTV_UI_MESSAGE_PREWARM_E2E=1")
        }

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_FIXTURE")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_AUTHENTICATED")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_START_SECTION")
        app.launch()

        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 10))
        pause(8)
        selectLiveSidebarItem("doutv.navigation.消息")

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.messages.page"]
                .waitForExistence(timeout: 20)
        )
        if app.staticTexts["请先登录抖音再查看消息"].exists {
            throw XCTSkip(
                "Messages prewarm verification requires a signed-in simulator session"
            )
        }
        let status = app.descendants(matching: .any)[
            "doutv.messages.prewarm.status"
        ]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let prepared = XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "value == %@",
                "已预热"
            ),
            object: status
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [prepared], timeout: 5),
            .completed
        )
        XCTAssertFalse(app.buttons["doutv.messages.retry"].exists)
        attach("messages-prewarmed")
    }

    @MainActor
    func testAuthorPanelAndScopedPlaybackWithRealNetworkWhenEnabled() throws {
        guard ProcessInfo.processInfo.environment[
            "DOUTV_UI_AUTHOR_E2E"
        ] == "1" else {
            throw XCTSkip("Run with TEST_RUNNER_DOUTV_UI_AUTHOR_E2E=1")
        }

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_FIXTURE")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_AUTHENTICATED")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_START_SECTION")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_OPEN_AUTHOR")
        app.launch()

        let homePlayback = app.buttons["doutv.playback"]
        XCTAssertTrue(homePlayback.waitForExistence(timeout: 30))
        XCTAssertTrue(waitUntilFocused(homePlayback, timeout: 10))

        var works: XCUIElementQuery!
        var authorPanel: XCUIElement!
        for attempt in 0..<3 {
            pause(3)
            press(.select)
            focusAuthorFromPlaybackControls()
            press(.select)

            authorPanel = app.descendants(matching: .any)[
                "doutv.author.panel"
            ]
            XCTAssertTrue(authorPanel.waitForExistence(timeout: 20))
            works = app.buttons.matching(identifier: "doutv.author.work")
            XCTAssertTrue(works.firstMatch.waitForExistence(timeout: 15))
            let feedScopeState = app.descendants(matching: .any)[
                "doutv.feed.scope.state"
            ]
            XCTAssertTrue(
                waitUntilFocused(works.firstMatch, timeout: 8),
                "Feed state: \(feedScopeState.value as? String ?? "nil")"
            )
            if works.count >= 2 {
                break
            }
            if attempt == 2 {
                break
            }
            press(.menu)
            pause(0.8)
            XCTAssertTrue(waitUntilFocused(homePlayback, timeout: 5))
            let oldValue = homePlayback.value as? String
            press(.down)
            let changed = XCTNSPredicateExpectation(
                predicate: NSPredicate(
                    format: "value != %@",
                    oldValue ?? ""
                ),
                object: homePlayback
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [changed], timeout: 15),
                .completed
            )
        }

        XCTAssertTrue(authorPanel.exists)
        XCTAssertGreaterThanOrEqual(works.count, 2)
        let counts = app.descendants(matching: .any)[
            "doutv.author.load-counts"
        ]
        XCTAssertTrue(counts.waitForExistence(timeout: 3))
        XCTAssertEqual(counts.value as? String, "works:0,profile:0")
        attach("author-real-prefetched")

        let firstWork = works.element(boundBy: 0)
        let selectedDescription =
            firstWork.label.components(separatedBy: "，").first
                ?? firstWork.label
        press(.select)
        pause(1)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 15))
        let parentPageState = app.descendants(matching: .any)[
            "doutv.playback.page.state.1"
        ]
        XCTAssertTrue(parentPageState.waitForExistence(timeout: 5))
        let parentPageSessionID = routeField(
            parentPageState.value as? String,
            "session"
        )
        let playback = authorPlayer.buttons["doutv.playback"].firstMatch
        XCTAssertTrue(playback.waitForExistence(timeout: 8))
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                selectedDescription,
                timeout: 15
            )
        )
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)
        attach("author-real-player")

        let progress = authorPlayer.descendants(matching: .any)[
            "doutv.progress"
        ]
        press(.select)
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        press(.menu)
        XCTAssertTrue(progress.waitForNonExistence(timeout: 3))

        let selectedValue = playback.value as? String ?? ""
        press(.down)
        let switchedOnce = XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "value != %@",
                selectedValue
            ),
            object: playback
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [switchedOnce], timeout: 15),
            .completed
        )
        XCTAssertTrue(authorPlayer.exists)
        let firstMovedValue = playback.value as? String ?? ""
        let firstMovedDescription =
            firstMovedValue.components(separatedBy: "，").first
                ?? firstMovedValue

        press(.down)
        let switchedTwice = XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "NOT (value CONTAINS[c] %@)",
                firstMovedDescription
            ),
            object: playback
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [switchedTwice], timeout: 15),
            .completed
        )
        XCTAssertTrue(authorPlayer.exists)
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)

        press(.up)
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                firstMovedDescription,
                timeout: 15
            )
        )
        press(.up)
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                selectedDescription,
                timeout: 15
            )
        )

        press(.select)
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        press(.up)
        press(.up)
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        press(.menu)
        XCTAssertTrue(progress.waitForNonExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(playback, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )

        press(.left)
        let secondaryAuthorPanel =
            authorPlayer.descendants(matching: .any)["doutv.author.panel"]
        XCTAssertTrue(secondaryAuthorPanel.waitForExistence(timeout: 8))
        let secondaryWorks = secondaryAuthorPanel.buttons.matching(
            identifier: "doutv.author.work"
        )
        XCTAssertTrue(secondaryWorks.firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(
            waitUntilAnyFocused(
                secondaryWorks.allElementsBoundByIndex,
                timeout: 8
            )
        )

        var secondarySelection: XCUIElement?
        for _ in 0..<3 {
            press(.down)
            pause(0.4)
            let focused = secondaryWorks
                .allElementsBoundByIndex
                .first(where: \.hasFocus)
            if let focused,
               !accessibilityText(focused).contains("正在播放") {
                secondarySelection = focused
                break
            }
        }
        let selectedSecondaryWork = try XCTUnwrap(secondarySelection)
        let selectedSecondaryDescription =
            selectedSecondaryWork.label.components(separatedBy: "，").first
                ?? selectedSecondaryWork.label
        let parentPlaybackValue = playback.value as? String
        let secondaryPanelInstance = secondaryAuthorPanel.descendants(
            matching: .any
        )["doutv.author.panel.instance"]
        let secondaryPanelInstanceID = secondaryPanelInstance.value as? String
        press(.select)
        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(secondaryAuthorPanel.waitForNonExistence(timeout: 5))
        XCTAssertFalse(
            app.descendants(matching: .any)[
                "doutv.playback.page.state.2"
            ].exists
        )
        XCTAssertEqual(
            routeField(parentPageState.value as? String, "session"),
            parentPageSessionID
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 8))
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                selectedSecondaryDescription,
                timeout: 15
            )
        )
        XCTAssertNotEqual(playback.value as? String, parentPlaybackValue)

        pause(0.8)
        press(.left)
        XCTAssertTrue(secondaryAuthorPanel.waitForExistence(timeout: 5))
        XCTAssertEqual(
            secondaryPanelInstance.value as? String,
            secondaryPanelInstanceID
        )
        XCTAssertTrue(
            waitUntilFocused(selectedSecondaryWork, timeout: 8)
        )
        press(.menu)
        XCTAssertTrue(secondaryAuthorPanel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 5))

        let comments = authorPlayer.buttons["doutv.action.comments"]
        press(.right)
        for _ in 0..<3 where !comments.hasFocus {
            press(.down)
        }
        XCTAssertTrue(waitUntilFocused(comments, timeout: 5))
        press(.select)
        let commentsPanel = authorPlayer.descendants(matching: .any)[
            "doutv.comments.panel"
        ]
        XCTAssertTrue(commentsPanel.waitForExistence(timeout: 20))
        attach("author-real-comments")
        press(.menu)
        pause(0.6)
        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(
            waitUntilFocused(playback, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )

        let more = authorPlayer.buttons["doutv.action.more"]
        press(.right)
        for _ in 0..<4 where !more.hasFocus {
            press(.down)
        }
        XCTAssertTrue(waitUntilFocused(more, timeout: 5))
        press(.select)
        let morePanel = authorPlayer.descendants(matching: .any)[
            "doutv.playback.more.panel"
        ]
        XCTAssertTrue(morePanel.waitForExistence(timeout: 10))
        press(.menu)
        pause(0.6)
        XCTAssertTrue(authorPlayer.exists)

        press(.menu)
        pause(0.8)
        XCTAssertFalse(authorPlayer.exists)
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 8))
        var focusedWorks: [XCUIElement] = []
        for _ in 0..<40 {
            focusedWorks = works.allElementsBoundByIndex.filter(\.hasFocus)
            if focusedWorks.count == 1,
               focusedWorks[0].label.contains(selectedDescription) {
                break
            }
            pause(0.1)
        }
        XCTAssertEqual(focusedWorks.count, 1)
        XCTAssertTrue(
            focusedWorks[0].label.contains(selectedDescription),
            accessibilityText(focusedWorks[0])
        )
        let returnState = authorPanel.descendants(matching: .any)[
            "doutv.author.return.state"
        ]
        XCTAssertTrue(
            (returnState.value as? String ?? "")
                .contains("cacheRecent:none")
        )
        attach("author-real-return")

        press(.menu)
        pause(0.8)
        XCTAssertFalse(authorPanel.exists)
        XCTAssertTrue(waitUntilFocused(homePlayback, timeout: 8))
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testDefaultFeedExposesSidebarContentAndActions() {
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)
        let navigationIndicator = app.descendants(matching: .any)[
            "doutv.navigation.indicator"
        ]
        XCTAssertTrue(navigationIndicator.exists)
        XCTAssertEqual(navigationIndicator.frame.width, 60, accuracy: 2)
        XCTAssertEqual(navigationIndicator.frame.height, 60, accuracy: 2)
        XCTAssertEqual(navigationIndicator.label, "导航菜单")
        XCTAssertFalse(navigationIndicator.hasFocus)
        XCTAssertFalse(app.staticTexts["菜单"].exists)
        XCTAssertTrue(app.buttons["doutv.action.like"].exists)
        XCTAssertTrue(app.buttons["doutv.action.comments"].exists)
        XCTAssertTrue(app.buttons["doutv.action.collect"].exists)
        XCTAssertTrue(app.buttons["doutv.action.more"].exists)
        XCTAssertTrue(app.staticTexts["doutv.title"].exists)
        XCTAssertTrue(app.staticTexts["doutv.music"].exists)
        XCTAssertFalse(app.buttons["doutv.video.options"].exists)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertFalse(app.buttons["doutv.channel.0"].exists)
        openSidebar()
        XCTAssertTrue(app.buttons["doutv.sidebar.profile"].exists)
        XCTAssertTrue(app.buttons["doutv.sidebar.settings"].exists)
        XCTAssertTrue(app.buttons["doutv.sidebar.about"].exists)
        XCTAssertTrue(app.staticTexts["doutv.sidebar.tools"].exists)
        XCTAssertTrue(app.buttons["doutv.navigation.搜索"].exists)
        XCTAssertTrue(app.buttons["doutv.navigation.消息"].exists)
        XCTAssertFalse(app.buttons["doutv.navigation.历史观看"].exists)
        XCTAssertFalse(app.buttons["doutv.navigation.喜欢"].exists)
        XCTAssertFalse(app.staticTexts["按 Menu 返回视频"].exists)
        let sidebar = app.descendants(matching: .any)["doutv.sidebar.panel"]
        XCTAssertTrue(sidebar.exists)
        XCTAssertEqual(sidebar.frame.minX, 40, accuracy: 2)
        XCTAssertEqual(sidebar.frame.minY, 40, accuracy: 2)
        XCTAssertEqual(sidebar.frame.maxX, 360, accuracy: 2)
        XCTAssertEqual(sidebar.frame.maxY, app.frame.height - 40, accuracy: 2)
        let profile = app.buttons["doutv.sidebar.profile"]
        let following = app.buttons["doutv.navigation.关注"]
        let sidebarItem = app.buttons["doutv.navigation.推荐"]
        let live = app.buttons["doutv.navigation.直播"]
        let search = app.buttons["doutv.navigation.搜索"]
        let settings = app.buttons["doutv.sidebar.settings"]
        XCTAssertGreaterThanOrEqual(following.frame.minY - profile.frame.maxY, 24)
        XCTAssertLessThanOrEqual(following.frame.minY - profile.frame.maxY, 44)
        XCTAssertGreaterThanOrEqual(sidebarItem.frame.minY - following.frame.maxY, 9)
        XCTAssertGreaterThanOrEqual(live.frame.minY - sidebarItem.frame.maxY, 9)
        XCTAssertGreaterThanOrEqual(search.frame.minY - live.frame.maxY, 9)
        XCTAssertGreaterThanOrEqual(settings.frame.minY - search.frame.maxY, 70)
        XCTAssertLessThanOrEqual(sidebarItem.frame.width, 300)
        XCTAssertGreaterThanOrEqual(sidebarItem.frame.width, 256)
        attach("sidebar-expanded")
    }

    @MainActor
    func testInitialPlaybackFocusOwnsVerticalPaging() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launch()

        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 5))

        press(.up)
        pause()
        XCTAssertTrue(
            waitUntilValueContains(playback, "海岸线", timeout: 4)
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        press(.down)
        pause()
        XCTAssertTrue(
            waitUntilValueContains(playback, "城市的夜色", timeout: 4)
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
    }

    @MainActor
    func testStartupLoadingShowsSinglePrompt() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_STARTUP_DELAY_MS"] = "6000"
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.loading"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.startup.page"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.startup.icon"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.navigation.indicator"]
                .exists
        )
        XCTAssertFalse(app.staticTexts["正在连接抖音"].exists)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.refresh.status"].exists
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.playback.buffering"].exists
        )
        attach("startup-single-loading")

        let startupPage = app.buttons["doutv.startup.page"]
        XCTAssertTrue(startupPage.waitForExistence(timeout: 3))
        press(.menu)
        pause()
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )

        XCTAssertTrue(
            app.buttons["doutv.playback"].waitForExistence(timeout: 8)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.loading"]
                .waitForNonExistence(timeout: 3)
        )
    }

    @MainActor
    func testGuestProfileDownFocusesSelectedLibraryTab() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_AUTHENTICATED")
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "profile"
        app.launch()

        let login = app.buttons["profile.login"]
        let postsTab = app.buttons["profile.library.tab.posts"]
        XCTAssertTrue(login.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(login, timeout: 5))
        press(.down)
        XCTAssertTrue(waitUntilFocused(postsTab, timeout: 3))
        XCTAssertEqual(postsTab.value as? String, "已选择")
        XCTAssertFalse(
            app.buttons["profile.library.tab.watchLater"].hasFocus
        )
        press(.menu)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar.panel"]
                .waitForExistence(timeout: 3)
        )
    }

    @MainActor
    func testNavigationRootsExposePassiveMenuIndicator() {
        let titleIdentifiers = [
            "live": "doutv.live.browser.title",
            "search": "doutv.search.title",
            "messages": "doutv.messages.title",
            "profile": "doutv.profile.title",
            "settings": "doutv.settings.title",
            "about": "doutv.about.page.title"
        ]
        for section in titleIdentifiers.keys.sorted() {
            app.terminate()
            app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
            app.launchEnvironment["DOUTV_UI_START_SECTION"] = section
            app.launch()

            let indicator = app.descendants(matching: .any)[
                "doutv.page.menu.indicator"
            ]
            XCTAssertTrue(
                indicator.waitForExistence(timeout: 8),
                "Missing passive menu indicator on \(section)"
            )
            XCTAssertEqual(indicator.frame.minX, 60, accuracy: 2)
            XCTAssertEqual(indicator.frame.minY, 60, accuracy: 2)
            XCTAssertEqual(indicator.frame.width, 60, accuracy: 2)
            XCTAssertEqual(indicator.frame.height, 60, accuracy: 2)
            XCTAssertFalse(indicator.hasFocus)

            let title = app.staticTexts[
                titleIdentifiers[section] ?? ""
            ]
            XCTAssertTrue(
                title.waitForExistence(timeout: 3),
                "Missing page title on \(section)"
            )
            XCTAssertEqual(
                title.frame.minX - indicator.frame.maxX,
                36,
                accuracy: 2
            )
            XCTAssertEqual(
                title.frame.midY,
                indicator.frame.midY,
                accuracy: 4
            )
            attach("root-menu-title-\(section)")
        }
    }

    @MainActor
    func testAboutPageClosesWithMenuAndRestoresSidebarFocus() {
        enterVideo()
        openSidebar()

        let about = app.buttons["doutv.sidebar.about"]
        XCTAssertTrue(about.waitForExistence(timeout: 5))
        for _ in 0..<10 where !about.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(about, timeout: 3))
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.about.page"]
                .waitForExistence(timeout: 5)
        )
        let aboutPage = app.descendants(matching: .any)["doutv.about.page"]
        XCTAssertTrue(aboutPage.exists)
        XCTAssertEqual(aboutPage.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(aboutPage.frame.minY, 60, accuracy: 2)
        XCTAssertEqual(aboutPage.frame.maxX, app.frame.width - 60, accuracy: 2)
        XCTAssertEqual(aboutPage.frame.maxY, app.frame.height - 60, accuracy: 2)
        XCTAssertTrue(
            app.staticTexts["doutv.about.page.title"].exists
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.about.version"].exists
        )
        XCTAssertTrue(app.buttons["doutv.about.repository"].exists)
        XCTAssertTrue(app.buttons["doutv.about.feedback"].exists)
        XCTAssertTrue(app.staticTexts["doutv.about.attribution"].exists)
        XCTAssertFalse(app.buttons["doutv.about.close"].exists)
        let release = app.descendants(matching: .any)["doutv.about.release"]
        XCTAssertTrue(release.waitForExistence(timeout: 3))
        for _ in 0..<5 where !release.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(release, timeout: 3))
        XCTAssertLessThanOrEqual(
            release.frame.maxY,
            aboutPage.frame.maxY - 60
        )
        attach("about-release-bottom")

        press(.menu)
        pause(0.6)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar.panel"]
                .waitForExistence(timeout: 3)
        )

        openSidebar(expectedFocus: about)
    }

    @MainActor
    func testProfilePageUsesSymmetricPageMargins() {
        relaunchAuthenticated()
        enterVideo()
        openSidebar()

        let profile = app.buttons["doutv.sidebar.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        for _ in 0..<3 where !profile.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profile, timeout: 3))
        press(.select)

        XCTAssertTrue(
            app.staticTexts["profile.header.title"]
                .waitForExistence(timeout: 5)
        )
        let page = app.descendants(matching: .any)[
            "doutv.profile.page.surface"
        ]
        XCTAssertTrue(page.waitForExistence(timeout: 3))
        XCTAssertEqual(page.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(page.frame.minY, 60, accuracy: 2)
        XCTAssertEqual(page.frame.maxX, app.frame.width - 60, accuracy: 2)
        XCTAssertEqual(page.frame.maxY, app.frame.height - 60, accuracy: 2)
    }

    @MainActor
    func testActiveFeedIsImmersiveFullScreen() {
        enterVideo()

        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.hasFocus)
        XCTAssertFalse(app.buttons["doutv.video.position"].exists)
        XCTAssertFalse(app.buttons["doutv.navigation.搜索"].exists)
        XCTAssertGreaterThanOrEqual(playback.frame.width, app.frame.width - 2)
        XCTAssertGreaterThanOrEqual(playback.frame.height, app.frame.height - 2)
        attach("immersive-feed")
    }

    @MainActor
    func testRemotePlayTogglesPlaybackAndShowsState() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.hasFocus)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )

        press(.playPause)

        let state = app.descendants(matching: .any)["doutv.playback.state"]
        XCTAssertTrue(state.waitForExistence(timeout: 2))
        XCTAssertEqual(state.label, "已暂停")
        XCTAssertTrue(playback.hasFocus)
        XCTAssertEqual(app.state, .runningForeground)

        pause(0.5)
        press(.playPause)
        XCTAssertTrue(waitUntilLabel(state, "正在播放", timeout: 2))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
    }

    @MainActor
    func testRemotePlayDoublePressRefreshesCurrentFeed() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.hasFocus)

        press(.playPause)
        press(.playPause)

        let refresh = app.descendants(matching: .any)[
            "doutv.refresh.status"
        ]
        XCTAssertTrue(refresh.waitForExistence(timeout: 2))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.playback.state"].exists
        )
        XCTAssertTrue(playback.hasFocus)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testMenuClosesSidebarBeforeLeavingApp() {
        enterVideo()
        openSidebar()
        XCTAssertTrue(app.buttons["doutv.navigation.搜索"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar"]
                .waitForExistence(timeout: 3)
        )
        attach("navigation-sidebar")

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar"]
                .waitForNonExistence(timeout: 1)
        )
    }

    @MainActor
    func testMenuDismissesPlaybackControlsBeforeOpeningSidebar() {
        enterVideo()
        press(.select)
        pause()

        let playback = app.buttons["doutv.playback"]
        let progress = app.descendants(matching: .any)["doutv.progress"]
        let author = app.buttons["doutv.action.author"]
        XCTAssertTrue(author.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))

        focusAuthorFromPlaybackControls()

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(author.exists)
        XCTAssertTrue(progress.waitForNonExistence(timeout: 2))
        XCTAssertTrue(playback.hasFocus)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )

        press(.menu)
        pause(0.6)

        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"].waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
    }

    @MainActor
    func testSidebarRestoresCancelledFocus() {
        enterVideo()
        openSidebar()
        for _ in 0..<2 {
            press(.down)
            pause()
        }
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.navigation.搜索"],
                timeout: 3
            )
        )

        press(.menu)
        pause(0.6)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar"].exists
        )

        press(.menu)
        pause(0.6)
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.navigation.搜索"],
                timeout: 3
            )
        )
    }

    @MainActor
    func testFollowingLoginStateHidesRecommendationAndOwnsFocus() {
        enterVideo()
        openSidebar()
        press(.up)
        pause()
        press(.select)

        let login = app.buttons["doutv.channel.login"]
        XCTAssertTrue(login.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(login, timeout: 3))
        XCTAssertFalse(app.buttons["doutv.playback"].exists)
        XCTAssertFalse(app.buttons["doutv.action.like"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["doutv.progress"].exists)
        XCTAssertTrue(app.buttons["doutv.channel.recommended"].exists)

        press(.select)
        XCTAssertTrue(app.images["doutv.login.qr"].waitForExistence(timeout: 5))
        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(waitUntilFocused(login, timeout: 3))
    }

    @MainActor
    func testMenuOpensSidebarFromSearchWithoutLeavingApp() {
        openSearchForTest()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.search.field"]
                .waitForExistence(timeout: 5)
        )
        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"]
                .waitForExistence(timeout: 3)
        )
    }

    @MainActor
    func testCommentsUseFocusableTVPanel() {
        let comments = app.buttons["doutv.action.comments"]
        XCTAssertTrue(comments.waitForExistence(timeout: 8))
        enterVideo()
        press(.select)
        pause()
        focusCommentsFromPlaybackControls()
        press(.select)
        pause()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.compose"]
                .waitForExistence(timeout: 5)
        )
        let panel = app.descendants(matching: .any)["doutv.comments.panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 3))
        let panelFrame = app.descendants(matching: .any)["doutv.comments.panel.frame"]
        XCTAssertTrue(panelFrame.waitForExistence(timeout: 3))
        XCTAssertEqual(panelFrame.frame.minX, app.frame.width - 640, accuracy: 2)
        XCTAssertEqual(panelFrame.frame.minY, 40, accuracy: 2)
        XCTAssertEqual(panelFrame.frame.maxX, app.frame.width - 40, accuracy: 2)
        XCTAssertEqual(panelFrame.frame.maxY, app.frame.height - 40, accuracy: 2)
        XCTAssertEqual(panelFrame.frame.width, 600, accuracy: 2)
        XCTAssertEqual(panelFrame.frame.height, app.frame.height - 80, accuracy: 2)
        let commentsTab = app.buttons["doutv.comments.tab.评论"]
        let danmakuTab = app.buttons["doutv.comments.tab.弹幕"]
        XCTAssertTrue(commentsTab.waitForExistence(timeout: 3))
        XCTAssertTrue(danmakuTab.exists)
        XCTAssertGreaterThanOrEqual(
            commentsTab.frame.minX,
            panelFrame.frame.minX + 12
        )
        XCTAssertLessThanOrEqual(
            danmakuTab.frame.maxX,
            panelFrame.frame.maxX - 12
        )
        let compose = app.descendants(matching: .any)["doutv.comments.compose"]
        XCTAssertTrue(compose.exists)
        XCTAssertTrue(waitUntilFocused(compose, timeout: 3))
        press(.left)
        pause()
        XCTAssertFalse(app.descendants(matching: .any)["doutv.seek.feedback"].exists)
        XCTAssertFalse(app.buttons["doutv.playback"].hasFocus)
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comment"].firstMatch.exists)
        XCTAssertFalse(app.buttons["doutv.comments.close"].exists)
        XCTAssertTrue(
            app.buttons.matching(identifier: "doutv.comment.replies").count > 0
        )
        XCTAssertTrue(
            app.buttons.matching(identifier: "doutv.comment.translate").count > 0
        )
        press(.select)
        pause()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comment.input"]
                .waitForExistence(timeout: 5)
        )
        let commentInput = app.descendants(matching: .any)[
            "doutv.comment.input"
        ]
        XCTAssertTrue(waitUntilFocused(commentInput, timeout: 3))
        let commentSurface = app.descendants(matching: .any)[
            "doutv.comment.input.surface"
        ]
        XCTAssertTrue(commentSurface.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(commentSurface.frame.height, 68)
        XCTAssertLessThanOrEqual(commentSurface.frame.height, 76)
        XCTAssertEqual(
            commentSurface.frame.width,
            836,
            accuracy: 2
        )
        XCTAssertEqual(
            commentSurface.frame.midX,
            app.frame.midX,
            accuracy: 2
        )
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comment.send"].exists)
        let firstCommentEmoji =
            app.buttons.matching(identifier: "doutv.comment.emoji").firstMatch
        XCTAssertTrue(firstCommentEmoji.waitForExistence(timeout: 3))
        let commentEmojiGap =
            firstCommentEmoji.frame.minY - commentSurface.frame.maxY
        XCTAssertGreaterThanOrEqual(commentEmojiGap, 44)
        XCTAssertLessThanOrEqual(commentEmojiGap, 53)
        XCTAssertGreaterThanOrEqual(
            firstCommentEmoji.frame.minX,
            commentSurface.frame.minX + 12
        )
        XCTAssertFalse(app.buttons["doutv.comment.close"].exists)
        attach("comment-composer-focused")
        press(.down)
        pause()
        let visibleEmojiButtons =
            app.buttons.matching(identifier: "doutv.comment.emoji")
                .allElementsBoundByIndex
        XCTAssertTrue(
            waitUntilAnyFocused(visibleEmojiButtons, timeout: 3)
        )
        attach("comment-emoji-steals-input-focus")
        press(.menu)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comment.input"]
                .waitForNonExistence(timeout: 3)
        )
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comments.panel"].exists)
        pause(0.5)

        press(.menu)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.panel"]
                .waitForNonExistence(timeout: 3)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testMessagesRetryOwnsFocusWhenGuest() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_NOTICES_ERROR"] = "1"
        app.launch()

        enterVideo()
        openSidebar()
        for _ in 0..<3 {
            press(.down)
            pause()
        }
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.messages.page"]
                .waitForExistence(timeout: 5)
        )
        let retry = app.buttons["doutv.messages.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(retry, timeout: 3))

        press(.menu)
        pause(0.6)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.buttons["doutv.navigation.消息"]
                .waitForExistence(timeout: 3)
        )
    }

    @MainActor
    func testCommentPhoneContinuationClosesOnlyQRCodeLayer() {
        let comments = app.buttons["doutv.action.comments"]
        XCTAssertTrue(comments.waitForExistence(timeout: 8))
        enterVideo()
        press(.select)
        pause()
        focusCommentsFromPlaybackControls()
        press(.select)
        pause()

        let compose = app.descendants(matching: .any)["doutv.comments.compose"]
        XCTAssertTrue(compose.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(compose, timeout: 3))
        press(.select)
        pause()

        let input = app.descendants(matching: .any)["doutv.comment.input"]
        let phone = app.buttons["doutv.comment.phone"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(phone.waitForExistence(timeout: 3))

        for _ in 0..<8 where !phone.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(phone, timeout: 3))
        press(.select)

        let sheet = app.descendants(matching: .any)[
            "doutv.comment.phone.dialog"
        ]
        let qr = app.images["doutv.comment.phone.qr"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(qr.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["doutv.comment.phone.close"].exists)
        attach("comment-phone-continuation")

        press(.menu)
        pause(0.6)
        XCTAssertTrue(qr.waitForNonExistence(timeout: 2))
        XCTAssertTrue(input.exists)
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comments.panel"].exists)
    }

    @MainActor
    func testCommentRepliesUseNestedMenuLayerWithoutVisibleBackButton() {
        enterVideo()
        press(.select)
        pause()
        focusCommentsFromPlaybackControls()
        press(.select)
        pause()

        let replies = app.buttons.matching(identifier: "doutv.comment.replies").firstMatch
        XCTAssertTrue(replies.waitForExistence(timeout: 5))
        for _ in 0..<12 where !replies.hasFocus {
            press(.down)
            pause()
        }
        if !replies.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(replies, timeout: 3))
        press(.select)

        XCTAssertTrue(
            app.buttons.matching(identifier: "doutv.comment.reply")
                .firstMatch
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.buttons.matching(identifier: "doutv.comment.like")
                .firstMatch
                .exists
        )
        XCTAssertTrue(app.buttons["doutv.comment.reply.root"].exists)
        XCTAssertFalse(app.buttons["doutv.comments.close"].exists)
        XCTAssertFalse(app.buttons["doutv.comment.replies.back"].exists)

        press(.menu)
        pause(0.5)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.panel"].exists
        )
        XCTAssertTrue(
            app.buttons.matching(identifier: "doutv.comment.reply").firstMatch
                .waitForNonExistence(timeout: 2)
        )

        press(.menu)
        pause(0.5)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.panel"]
                .waitForNonExistence(timeout: 2)
        )
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testOwnedCommentExposesDeleteAction() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launch()

        enterVideo()
        press(.select)
        pause()
        focusCommentsFromPlaybackControls()
        press(.select)
        pause()

        let like = app.buttons
            .matching(identifier: "doutv.comment.like")
            .firstMatch
        let delete = app.buttons
            .matching(identifier: "doutv.comment.delete")
            .firstMatch
        XCTAssertTrue(like.waitForExistence(timeout: 5))
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        attach("comment-like-delete-actions")
    }

    @MainActor
    func testDanmakuTabShowsFocusableTimedItems() {
        enterVideo()
        press(.select)
        pause()
        focusCommentsFromPlaybackControls()
        press(.select)
        pause()

        let commentsTab = app.buttons["doutv.comments.tab.评论"]
        let danmakuTab = app.buttons["doutv.comments.tab.弹幕"]
        XCTAssertTrue(commentsTab.waitForExistence(timeout: 5))
        for _ in 0..<3 where !commentsTab.hasFocus {
            press(.up)
            pause()
        }
        if !danmakuTab.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(danmakuTab, timeout: 3))
        press(.select)

        XCTAssertTrue(
            app.buttons["doutv.danmaku.compose"].waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.buttons["doutv.danmaku"].waitForExistence(timeout: 5)
        )

        press(.menu)
        pause(0.6)
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 3))
        pause(1.2)
        attach("danmaku-overlay-position")
    }

    @MainActor
    func testSearchOpensNativeInputFlow() {
        openSearchForTest()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.search.field"]
                .waitForExistence(timeout: 5)
        )
        let hotPanel = app.descendants(matching: .any)[
            "doutv.search.hot.panel"
        ]
        XCTAssertTrue(hotPanel.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(identifier: "doutv.search.hot").count > 0)
        XCTAssertTrue(app.buttons["doutv.search.scope.general"].exists)
        XCTAssertTrue(app.buttons["doutv.search.scope.videos"].exists)
        XCTAssertTrue(app.buttons["doutv.search.scope.users"].exists)
        XCTAssertTrue(app.buttons["doutv.search.scope.live"].exists)
        let field = app.descendants(matching: .any)["doutv.search.field"]
        let submit = app.descendants(matching: .any)["doutv.search.submit"]
        let bar = app.descendants(matching: .any)["doutv.search.bar"]
        let page = app.descendants(matching: .any)[
            "doutv.search.page.surface"
        ]
        XCTAssertFalse(app.buttons["doutv.search.close"].exists)
        XCTAssertTrue(page.waitForExistence(timeout: 3))
        XCTAssertEqual(page.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(page.frame.maxX, app.frame.width - 60, accuracy: 2)
        XCTAssertTrue(bar.exists)
        XCTAssertTrue(submit.exists)
        XCTAssertGreaterThanOrEqual(bar.frame.height, 68)
        XCTAssertLessThanOrEqual(bar.frame.height, 76)
        XCTAssertGreaterThanOrEqual(bar.frame.width, app.frame.width - 200)
        XCTAssertEqual(bar.frame.minX, page.frame.minX, accuracy: 2)
        XCTAssertGreaterThanOrEqual(bar.frame.maxX, app.frame.width - 100)
        XCTAssertLessThan(field.frame.maxX, submit.frame.minX)
        XCTAssertGreaterThanOrEqual(field.frame.height, 62)
        XCTAssertGreaterThanOrEqual(submit.frame.height, 62)
        XCTAssertLessThanOrEqual(abs(field.frame.height - submit.frame.height), 8)
        XCTAssertGreaterThanOrEqual(
            hotPanel.frame.minY - bar.frame.maxY,
            20
        )
        attach("search-panel")
    }

    @MainActor
    func testSearchScopesSelectOnFocusWithoutConfirmation() {
        openSearchForTest()

        let general = app.buttons["doutv.search.scope.general"]
        let videos = app.buttons["doutv.search.scope.videos"]
        let users = app.buttons["doutv.search.scope.users"]
        let live = app.buttons["doutv.search.scope.live"]
        let scopes = [general, videos, users, live]

        press(.down)
        XCTAssertTrue(waitUntilAnyFocused(scopes, timeout: 3))
        for _ in 0..<3 where !general.hasFocus {
            press(.left)
        }
        XCTAssertTrue(waitUntilFocused(general, timeout: 3))
        XCTAssertTrue(waitUntilValueContains(general, "已选择", timeout: 3))

        press(.right)
        XCTAssertTrue(waitUntilValueContains(videos, "已选择", timeout: 3))

        press(.right)
        XCTAssertTrue(waitUntilValueContains(users, "已选择", timeout: 3))

        press(.right)
        XCTAssertTrue(waitUntilValueContains(live, "已选择", timeout: 3))
        XCTAssertTrue(live.hasFocus)

        let page = app.descendants(matching: .any)[
            "doutv.search.page.surface"
        ]
        let bar = app.descendants(matching: .any)["doutv.search.bar"]
        XCTAssertEqual(page.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(page.frame.maxX, app.frame.width - 60, accuracy: 2)
        XCTAssertEqual(
            bar.frame.minX - page.frame.minX,
            page.frame.maxX - bar.frame.maxX,
            accuracy: 2
        )
        XCTAssertGreaterThanOrEqual(bar.frame.height, 70)
        XCTAssertLessThanOrEqual(bar.frame.height, 74)
        XCTAssertGreaterThanOrEqual(
            videos.frame.minX - general.frame.maxX,
            20
        )
        XCTAssertGreaterThanOrEqual(general.frame.minX, page.frame.minX + 12)
        XCTAssertLessThanOrEqual(live.frame.maxX, page.frame.maxX - 12)
        let hotPanel = app.descendants(matching: .any)[
            "doutv.search.hot.panel"
        ]
        XCTAssertTrue(hotPanel.exists)
        XCTAssertEqual(
            general.frame.minX,
            hotPanel.frame.minX + 36,
            accuracy: 2
        )
        attach("search-scope-focused-by-navigation")
    }

    @MainActor
    func testSearchHotTopicSubmissionShowsResults() {
        openSearchForTest()

        let general = app.buttons["doutv.search.scope.general"]
        let firstHot = app.buttons.matching(
            identifier: "doutv.search.hot"
        ).firstMatch

        press(.down)
        for _ in 0..<3 where !general.hasFocus {
            press(.left)
        }
        XCTAssertTrue(waitUntilValueContains(general, "已选择", timeout: 3))

        for _ in 0..<6 where !firstHot.hasFocus {
            press(.down)
        }
        XCTAssertTrue(waitUntilFocused(firstHot, timeout: 3))
        press(.select)

        XCTAssertTrue(
            waitUntilAnyExisting(
                [
                    app.buttons["doutv.search.general.user"],
                    app.buttons["doutv.search.general.video"]
                ],
                timeout: 5
            )
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.search.hot.panel"].exists
        )
        let generalUser = app.buttons["doutv.search.general.user"]
        XCTAssertTrue(generalUser.exists)
        XCTAssertTrue(waitUntilFocused(generalUser, timeout: 3))
        XCTAssertEqual(
            generalUser.frame.minX,
            app.frame.minX + 59,
            accuracy: 2
        )
        XCTAssertEqual(
            generalUser.frame.maxX,
            app.frame.maxX - 59,
            accuracy: 2
        )
        let videoResults = app.buttons.matching(
            identifier: "doutv.search.general.video"
        ).allElementsBoundByIndex
        XCTAssertFalse(videoResults.isEmpty)
        for card in videoResults {
            XCTAssertLessThanOrEqual(card.frame.width, 300)
            XCTAssertGreaterThanOrEqual(
                card.frame.minX,
                app.frame.minX + 59
            )
            XCTAssertLessThanOrEqual(
                card.frame.maxX,
                app.frame.maxX - 59
            )
        }
        press(.down)
        let firstVideo = app.buttons.matching(
            identifier: "doutv.search.general.video"
        ).firstMatch
        XCTAssertTrue(waitUntilFocused(firstVideo, timeout: 3))
        press(.up)
        XCTAssertTrue(waitUntilFocused(general, timeout: 3))
        XCTAssertTrue(waitUntilValueContains(general, "已选择", timeout: 3))
        attach("search-hot-topic-results")

        press(.down)
        XCTAssertTrue(waitUntilFocused(generalUser, timeout: 3))
        press(.select)
        let authorPanel = app.descendants(matching: .any)[
            "doutv.author.panel"
        ]
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.search.page.surface"]
                .isHittable
        )
        press(.menu)
        pause(0.5)
        XCTAssertTrue(authorPanel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(generalUser, timeout: 3))
        XCTAssertEqual(app.state, .runningForeground)

        let liveScope = app.buttons["doutv.search.scope.live"]
        press(.up)
        XCTAssertTrue(
            waitUntilFocused(general, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        for _ in 0..<3 where !liveScope.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(liveScope, timeout: 3))
        XCTAssertTrue(waitUntilValueContains(liveScope, "已选择", timeout: 3))
        let liveResult = app.buttons.matching(
            identifier: "doutv.search.live"
        ).firstMatch
        for _ in 0..<4 where !liveResult.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(
            waitUntilFocused(liveResult, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        press(.select)
        let livePlayer = app.descendants(matching: .any)[
            "doutv.live.player.page"
        ]
        XCTAssertTrue(livePlayer.waitForExistence(timeout: 5))
        let routeState = app.descendants(matching: .any)[
            "doutv.route.focus.state"
        ]
        XCTAssertTrue(
            (routeState.value as? String)?
                .contains("active:route.live.playback.page") == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("depth:1") == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("scope:app") == true
        )
        press(.menu)
        pause(0.6)
        XCTAssertTrue(livePlayer.waitForNonExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(liveResult, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("scope:section") == true
        )
    }

    @MainActor
    func testSearchFieldOpensKeyboardDialog() {
        openSearchForTest()

        press(.select)

        let input = app.descendants(matching: .any)[
            "doutv.search.keyboard.field"
        ]
        let submit = app.descendants(matching: .any)[
            "doutv.search.keyboard.submit"
        ]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(submit.exists)
        XCTAssertTrue(waitUntilFocused(input, timeout: 3))
        XCTAssertGreaterThanOrEqual(input.frame.minX, 120)
        XCTAssertLessThanOrEqual(input.frame.maxX, app.frame.maxX - 120)
        let inputSurface = app.descendants(matching: .any)[
            "doutv.search.keyboard.surface"
        ]
        XCTAssertTrue(inputSurface.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(inputSurface.frame.height, 68)
        XCTAssertLessThanOrEqual(inputSurface.frame.height, 76)
        XCTAssertEqual(
            inputSurface.frame.width,
            836,
            accuracy: 2
        )
        XCTAssertEqual(
            inputSurface.frame.midX,
            app.frame.midX,
            accuracy: 2
        )
        let suggestions = app.buttons.matching(
            identifier: "doutv.search.keyboard.suggestion"
        )
        let nextTargetMinY =
            suggestions.firstMatch.exists
                ? suggestions.firstMatch.frame.minY
                : submit.frame.minY
        let inputNextTargetGap = nextTargetMinY - inputSurface.frame.maxY
        XCTAssertGreaterThanOrEqual(inputNextTargetGap, 44)
        XCTAssertLessThanOrEqual(inputNextTargetGap, 52)
        XCTAssertFalse(app.buttons["doutv.search.keyboard.cancel"].exists)
        XCTAssertFalse(app.buttons["doutv.search.keyboard.close"].exists)
        attach("search-keyboard-composer-focused")

        press(.select)
        pause(0.6)
        input.typeText("城市")
        XCTAssertTrue(submit.isEnabled)
        press(.menu)
        pause(0.6)
        for _ in 0..<5 where !submit.hasFocus {
            press(.down)
        }
        XCTAssertTrue(waitUntilFocused(submit, timeout: 3))
        press(.select)

        XCTAssertTrue(
            input.waitForNonExistence(timeout: 3)
        )
        XCTAssertTrue(
            waitUntilAnyExisting(
                [
                    app.buttons["doutv.search.general.user"],
                    app.buttons["doutv.search.general.video"]
                ],
                timeout: 5
            )
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.search.hot.panel"]
                .waitForNonExistence(timeout: 2)
        )
    }

    @MainActor
    func testSearchLongHotListKeepsHeaderAndNavigationOnScreen() {
        openSearchForTest()

        let bar = app.descendants(matching: .any)["doutv.search.bar"]
        let more = app.buttons["doutv.search.hot.more"]

        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(bar.frame.minY, 52)
        XCTAssertLessThanOrEqual(bar.frame.maxY, app.frame.maxY - 60)
        XCTAssertTrue(bar.isHittable)
        XCTAssertTrue(more.exists)
        attach("search-long-hot-list")

        let hotButtons = app.buttons.matching(identifier: "doutv.search.hot")
        let initialHotCount = hotButtons.count
        XCTAssertGreaterThan(initialHotCount, 0)
        for _ in 0..<12 where !more.hasFocus {
            press(.down)
        }
        XCTAssertTrue(waitUntilFocused(more, timeout: 3))
        press(.select)
        XCTAssertTrue(more.waitForNonExistence(timeout: 3))
        XCTAssertGreaterThan(hotButtons.count, initialHotCount)
        attach("search-full-hot-list")

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"]
                .waitForExistence(timeout: 3)
        )
        let sidebar = app.descendants(matching: .any)["doutv.sidebar.panel"]
        XCTAssertTrue(sidebar.exists)
        XCTAssertEqual(sidebar.frame.minY, 40, accuracy: 2)
        XCTAssertEqual(sidebar.frame.maxY, app.frame.height - 40, accuracy: 2)
    }

    @MainActor
    func testLoginShowsPhoneScannableQRCode() {
        enterVideo()
        focusLikeFromPlaybackControls()
        press(.select)

        XCTAssertTrue(app.images["doutv.login.qr"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["doutv.login.close"].exists)
        attach("login-panel")

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.images["doutv.login.qr"].waitForNonExistence(timeout: 1))
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 3))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
    }

    @MainActor
    func testLoginSuccessShowsPromptAndAutoReturns() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_LOGIN_SUCCESS"] = "1"
        app.launch()
        enterVideo()
        focusLikeFromPlaybackControls()
        press(.select)

        let name = app.staticTexts["doutv.login.account.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.label, "DouTV 测试账号")
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.login.complete"]
                .waitForExistence(timeout: 1)
        )
        XCTAssertFalse(app.buttons["doutv.login.finish"].exists)
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        XCTAssertTrue(
            app.buttons["doutv.playback"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
    }

    @MainActor
    func testSettingsPageOpensFromSidebar() {
        enterVideo()
        openSidebar()

        let settings = app.buttons["doutv.sidebar.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        for _ in 0..<8 where !settings.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(settings.hasFocus)
        press(.select)

        XCTAssertTrue(
            app.buttons["doutv.settings.quality.auto"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.buttons["doutv.settings.playpause"].exists)
        XCTAssertFalse(app.buttons["doutv.seek.back"].exists)
        XCTAssertFalse(app.buttons["doutv.mute"].exists)
        XCTAssertFalse(app.buttons["doutv.settings.share"].exists)
        XCTAssertTrue(
            app.buttons["doutv.settings.danmaku-enabled"].exists
        )
        XCTAssertTrue(
            app.buttons["doutv.settings.danmaku.standard"].exists
        )
        XCTAssertTrue(
            app.buttons["doutv.settings.danmaku.font-size.large"].exists
        )
        XCTAssertTrue(
            app.buttons["doutv.settings.danmaku.weight.bold"].exists
        )
        XCTAssertTrue(
            app.buttons["doutv.settings.danmaku.top-margin.lower"].exists
        )
        let qualitySection = app.staticTexts["清晰度"]
        let playbackPreferences = app.staticTexts["播放偏好"]
        let recommendationSection = app.staticTexts["推荐"]
        let dataSection = app.staticTexts["数据"]
        XCTAssertTrue(qualitySection.waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.settings.page"].exists
        )
        let settingsPage = app.descendants(matching: .any)["doutv.settings.page"]
        XCTAssertEqual(settingsPage.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(settingsPage.frame.maxX, app.frame.width - 60, accuracy: 2)
        let qualityAuto = app.buttons["doutv.settings.quality.auto"]
        let quality540 = app.buttons["doutv.settings.quality.540"]
        XCTAssertGreaterThanOrEqual(
            qualityAuto.frame.minX,
            settingsPage.frame.minX + 12
        )
        XCTAssertLessThanOrEqual(
            quality540.frame.maxX,
            settingsPage.frame.maxX - 12
        )
        XCTAssertFalse(app.buttons["doutv.more.close"].exists)
        attach("settings-page")

        let clearHistory = app.buttons[
            "doutv.settings.clear-search-history"
        ]
        let resetPlayback = app.buttons[
            "doutv.settings.reset-playback"
        ]
        let clearCache = app.buttons["doutv.settings.clear-cache"]
        for _ in 0..<40 {
            if clearHistory.hasFocus
                || resetPlayback.hasFocus
                || clearCache.hasFocus {
                break
            }
            press(.down)
            pause()
        }
        XCTAssertTrue(clearHistory.waitForExistence(timeout: 3))
        XCTAssertTrue(resetPlayback.exists)
        XCTAssertTrue(clearCache.exists)
        for _ in 0..<4
        where !clearHistory.hasFocus
            && !resetPlayback.hasFocus
            && !clearCache.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(
            waitUntilAnyFocused(
                [clearHistory, resetPlayback, clearCache],
                timeout: 3
            )
        )
        XCTAssertTrue(recommendationSection.exists)
        XCTAssertTrue(dataSection.exists)
        XCTAssertGreaterThanOrEqual(
            playbackPreferences.frame.minY - qualitySection.frame.maxY,
            20
        )
        XCTAssertGreaterThanOrEqual(
            dataSection.frame.minX - recommendationSection.frame.maxX,
            20
        )

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar.panel"]
                .waitForExistence(timeout: 3)
        )
        openSidebar(expectedFocus: settings)
    }

    @MainActor
    func testDanmakuTypographySettingsAreFocusableAndSelectable() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "settings"
        app.launch()

        let fontSizeOptions = [
            app.buttons["doutv.settings.danmaku.font-size.small"],
            app.buttons["doutv.settings.danmaku.font-size.standard"],
            app.buttons["doutv.settings.danmaku.font-size.large"],
            app.buttons["doutv.settings.danmaku.font-size.extra-large"]
        ]
        let fontSizes = app.buttons["doutv.settings.danmaku.font-size.large"]
        for _ in 0..<32
        where !fontSizeOptions.contains(where: \.hasFocus) {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilAnyFocused(fontSizeOptions, timeout: 3))
        for _ in 0..<4 where !fontSizes.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(fontSizes, timeout: 3))
        press(.select)
        XCTAssertTrue(
            waitUntilValueContains(fontSizes, "已选择", timeout: 3)
        )

        let weightOptions = [
            app.buttons["doutv.settings.danmaku.weight.regular"],
            app.buttons["doutv.settings.danmaku.weight.medium"],
            app.buttons["doutv.settings.danmaku.weight.semibold"],
            app.buttons["doutv.settings.danmaku.weight.bold"]
        ]
        let bold = app.buttons["doutv.settings.danmaku.weight.bold"]
        press(.down)
        pause()
        XCTAssertTrue(waitUntilAnyFocused(weightOptions, timeout: 3))
        for _ in 0..<4 where !bold.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(bold, timeout: 3))
        press(.select)
        XCTAssertTrue(waitUntilValueContains(bold, "已选择", timeout: 3))

        let marginOptions = [
            app.buttons["doutv.settings.danmaku.top-margin.near"],
            app.buttons["doutv.settings.danmaku.top-margin.standard"],
            app.buttons["doutv.settings.danmaku.top-margin.relaxed"],
            app.buttons["doutv.settings.danmaku.top-margin.lower"]
        ]
        let lower = app.buttons[
            "doutv.settings.danmaku.top-margin.lower"
        ]
        press(.down)
        pause()
        XCTAssertTrue(waitUntilAnyFocused(marginOptions, timeout: 3))
        for _ in 0..<4 where !lower.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(lower, timeout: 3))
        press(.select)
        XCTAssertTrue(waitUntilValueContains(lower, "已选择", timeout: 3))
        attach("danmaku-typography-settings")

        let standardMargin = app.buttons[
            "doutv.settings.danmaku.top-margin.standard"
        ]
        press(.left)
        press(.left)
        XCTAssertTrue(waitUntilFocused(standardMargin, timeout: 3))
        press(.select)

        let semibold = app.buttons["doutv.settings.danmaku.weight.semibold"]
        press(.up)
        for _ in 0..<4 where !semibold.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(semibold, timeout: 3))
        press(.select)

        let standardSize = app.buttons[
            "doutv.settings.danmaku.font-size.standard"
        ]
        press(.up)
        for _ in 0..<4 where !standardSize.hasFocus {
            press(.left)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(standardSize, timeout: 3))
        press(.select)
    }

    @MainActor
    func testPlaybackMoreOpensFromActionRail() {
        enterVideo()
        press(.select)
        pause()

        let progress = app.descendants(matching: .any)["doutv.progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        press(.menu)
        XCTAssertTrue(progress.waitForNonExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.playback"], timeout: 3)
        )

        let more = app.buttons["doutv.action.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        press(.right)
        for _ in 0..<4 where !more.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(more, timeout: 3))
        press(.select)

        let panel = app.descendants(matching: .any)[
            "doutv.playback.more.panel"
        ]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["doutv.more.dislike"].exists)
        XCTAssertTrue(app.buttons["doutv.more.watch-later"].exists)
        XCTAssertTrue(app.buttons["doutv.more.refresh"].exists)
        let automaticQuality = app.buttons["doutv.more.quality.auto"]
        XCTAssertTrue(automaticQuality.exists)
        XCTAssertTrue(
            waitUntilValueContains(
                automaticQuality,
                "已选择",
                timeout: 3
            )
        )
        XCTAssertTrue(app.buttons["doutv.more.quality.1080"].exists)
        XCTAssertTrue(app.buttons["doutv.more.quality.720"].exists)
        XCTAssertTrue(app.buttons["doutv.more.quality.540"].exists)
        let quality720 = app.buttons["doutv.more.quality.720"]
        let qualityOptions = [
            automaticQuality,
            app.buttons["doutv.more.quality.1080"],
            quality720,
            app.buttons["doutv.more.quality.540"]
        ]
        for _ in 0..<8
        where !qualityOptions.contains(where: \.hasFocus) {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilAnyFocused(qualityOptions, timeout: 3))
        for _ in 0..<4 where !quality720.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(quality720, timeout: 3))
        press(.select)
        XCTAssertTrue(
            waitUntilValueContains(quality720, "已选择", timeout: 3)
        )
        for _ in 0..<4 where !automaticQuality.hasFocus {
            press(.left)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(automaticQuality, timeout: 3))
        press(.select)
        XCTAssertTrue(
            waitUntilValueContains(
                automaticQuality,
                "已选择",
                timeout: 3
            )
        )
        XCTAssertTrue(app.buttons["doutv.more.play-pause"].exists)
        XCTAssertFalse(app.buttons["doutv.share.copy"].exists)
        let surface = app.descendants(matching: .any)[
            "doutv.playback.more.surface"
        ]
        XCTAssertTrue(surface.exists)
        XCTAssertEqual(surface.frame.minX, app.frame.width - 640, accuracy: 2)
        XCTAssertEqual(surface.frame.width, 600, accuracy: 2)
        attach("playback-more-panel")

        press(.menu)
        pause(0.6)
        XCTAssertTrue(panel.waitForNonExistence(timeout: 2))
        XCTAssertTrue(
            app.buttons["doutv.playback"].waitForExistence(timeout: 3)
        )
    }

    @MainActor
    func testUnauthenticatedProfileHeaderIsTheOnlyLoginEntry() {
        enterVideo()
        openSidebar()

        let profile = app.buttons["doutv.sidebar.profile"]
        for _ in 0..<3 where !profile.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profile, timeout: 3))
        press(.select)

        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertFalse(app.images["doutv.login.qr"].waitForExistence(timeout: 1))

        let login = app.buttons["profile.login"]
        XCTAssertTrue(login.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(login, timeout: 3))
        XCTAssertFalse(app.buttons["profile.library.login.likes"].exists)
        XCTAssertFalse(app.buttons["profile.library.login.collections"].exists)
        XCTAssertFalse(app.buttons["profile.library.login.history"].exists)
        XCTAssertFalse(app.buttons["profile.library.login.watchLater"].exists)
        XCTAssertTrue(
            app.staticTexts["profile.header.title"].waitForExistence(timeout: 3)
        )

        press(.select)
        XCTAssertTrue(app.images["doutv.login.qr"].waitForExistence(timeout: 5))
        press(.menu)
        pause(0.6)
        XCTAssertTrue(
            app.images["doutv.login.qr"].waitForNonExistence(timeout: 2)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertTrue(app.buttons["profile.login"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testProfileContinueReturnsToThePausedFeed() {
        enterVideo()
        let originalTitle = app.staticTexts["doutv.title"].label
        openSidebar()
        let profileNavigation = app.buttons["doutv.sidebar.profile"]
        XCTAssertTrue(profileNavigation.exists)
        for _ in 0..<3 where !profileNavigation.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profileNavigation, timeout: 3))
        press(.select)
        pause(0.4)

        let header = app.staticTexts["profile.header.title"]
        XCTAssertTrue(header.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(header.frame.minY, 48)
        XCTAssertTrue(app.buttons["profile.login"].exists)
        XCTAssertFalse(app.buttons["profile.library.login.likes"].exists)
        XCTAssertFalse(app.buttons["profile.library.login.collections"].exists)
        XCTAssertFalse(app.buttons["profile.library.login.history"].exists)
        XCTAssertFalse(app.buttons["profile.library.login.watchLater"].exists)
        attach("profile-library")

        press(.menu)
        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"]
                .waitForExistence(timeout: 5)
        )
        let recommended = app.buttons["doutv.navigation.推荐"]
        for _ in 0..<8 where !recommended.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(recommended, timeout: 3))
        press(.select)

        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.playback"], timeout: 3)
        )
        XCTAssertEqual(app.staticTexts["doutv.title"].label, originalTitle)
        XCTAssertTrue(
            (app.buttons["doutv.playback"].value as? String ?? "")
                .contains("已暂停")
        )
    }

    @MainActor
    func testVerticalDirectionsSwitchVideos() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                "城市的夜色",
                timeout: 8
            )
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.progress"]
                .waitForNonExistence(timeout: 5)
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        press(.up)
        pause()
        XCTAssertTrue(
            waitUntilValueContains(playback, "海岸线", timeout: 3)
        )
        XCTAssertTrue(playback.hasFocus)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertTrue(app.buttons["doutv.action.author"].exists)

        press(.down)
        pause()
        XCTAssertTrue(
            waitUntilValueContains(playback, "城市的夜色", timeout: 3)
        )
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertTrue(app.buttons["doutv.action.author"].exists)
    }

    @MainActor
    func testVerticalPagingStillWorksWhenControlsAreHidden() {
        enterVideo()
        XCTAssertTrue(app.staticTexts["doutv.title"].waitForExistence(timeout: 8))
        let playback = app.buttons["doutv.playback"]

        press(.up)
        pause()
        XCTAssertTrue(
            waitUntilValueContains(playback, "海岸线", timeout: 3)
        )
        XCTAssertTrue(playback.hasFocus)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertTrue(app.buttons["doutv.action.author"].exists)

        press(.down)
        pause()
        XCTAssertTrue(
            waitUntilValueContains(playback, "城市的夜色", timeout: 3)
        )
    }

    @MainActor
    func testOpeningSidebarKeepsPlaybackChromeHidden() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.progress"]
                .waitForNonExistence(timeout: 5)
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        pause(0.6)

        press(.menu)
        pause(0.6)

        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.navigation.推荐"],
                timeout: 3
            )
        )
        XCTAssertEqual(app.state, .runningForeground)
        pause(0.8)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        press(.down)
        pause()
        XCTAssertFalse(app.buttons["doutv.action.author"].hasFocus)
        XCTAssertFalse(app.buttons["doutv.playback"].hasFocus)
        XCTAssertTrue(
            app.buttons["doutv.navigation.关注"].hasFocus
                || app.buttons["doutv.navigation.推荐"].hasFocus
                || app.buttons["doutv.navigation.直播"].hasFocus
                || app.buttons["doutv.navigation.搜索"].hasFocus
                || app.buttons["doutv.navigation.消息"].hasFocus
        )
        attach("sidebar-exclusive-focus")

        press(.menu)
        pause(0.8)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar"]
                .waitForNonExistence(timeout: 5)
        )
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertTrue(app.buttons["doutv.action.author"].exists)
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.playback"], timeout: 3)
        )
    }

    @MainActor
    func testLiveBrowserPlayerAndContentFooterUseSeparateFocus() {
        relaunchAuthenticated()
        enterVideo()
        openSidebar()
        XCTAssertTrue(
            app.buttons["doutv.navigation.直播"]
                .waitForExistence(timeout: 5)
        )
        press(.down)
        pause()
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.title"]
                .waitForExistence(timeout: 8)
        )
        XCTAssertEqual(
            app.descendants(matching: .any)["doutv.live.browser.title"].frame.minX,
            156,
            accuracy: 2
        )
        let firstRoom = app.buttons[
            "doutv.live.followed.live-fixture-1"
        ]
        XCTAssertTrue(firstRoom.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(firstRoom, timeout: 5))
        press(.select)
        pause()
        let title = app.staticTexts["doutv.live.player.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertTrue(title.label.contains("海边的落日直播"))
        let liveBack =
            app.descendants(matching: .any)["doutv.live.player.back"]
        XCTAssertTrue(liveBack.waitForExistence(timeout: 3))
        XCTAssertEqual(liveBack.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(liveBack.frame.minY, 60, accuracy: 2)
        XCTAssertEqual(liveBack.frame.width, 60, accuracy: 2)
        XCTAssertFalse(app.staticTexts["LIVE"].exists)
        let host = app.staticTexts["doutv.live.player.host"]
        XCTAssertTrue(host.waitForExistence(timeout: 3))
        XCTAssertEqual(host.label, "山海之间")
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.player.page"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.live.browser.title"]
                .isHittable
        )
        XCTAssertFalse(app.buttons["doutv.navigation.搜索"].exists)
        XCTAssertGreaterThan(app.buttons["doutv.live.player.surface"].frame.height, 900)
        let routeState =
            app.descendants(matching: .any)["doutv.route.focus.state"]
        XCTAssertTrue(routeState.waitForExistence(timeout: 3))
        XCTAssertTrue(
            (routeState.value as? String)?
                .contains("active:route.live.playback.page") == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("depth:1") == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("scope:app") == true
        )
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.player.surface"],
                timeout: 3
            )
        )

        press(.select)
        pause()
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.host.follow"],
                timeout: 3
            )
        )
        let browseChannels = app.buttons["doutv.live.footer.open"]
        XCTAssertTrue(browseChannels.waitForExistence(timeout: 3))
        for _ in 0..<3 where !browseChannels.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(browseChannels, timeout: 3))
        attach("live-browse-channel-focus")
        press(.select)
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.footer.room.live-fixture-1"],
                timeout: 3
            )
        )
        press(.down)
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.player.surface"],
                timeout: 3
            )
        )

        press(.left)
        pause()
        press(.right)
        pause()
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.live.seek.feedback"]
                .exists
        )
        XCTAssertTrue(app.buttons["doutv.live.player.surface"].hasFocus)

        press(.up)
        pause()
        XCTAssertTrue(
            app.buttons["doutv.live.footer.room.live-fixture-1"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.footer.room.live-fixture-1"],
                timeout: 3
            )
        )

        press(.right)
        pause()
        XCTAssertTrue(title.label.contains("海边的落日直播"))
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.footer.room.live-fixture-2"],
                timeout: 3
            )
        )
        let focusedFooterTitle = app.staticTexts[
            "doutv.live.footer.focused-title"
        ]
        XCTAssertTrue(focusedFooterTitle.waitForExistence(timeout: 3))
        XCTAssertTrue(focusedFooterTitle.label.contains("夜间城市漫步"))
        press(.select)
        pause()
        XCTAssertTrue(title.label.contains("夜间城市漫步"))
        XCTAssertEqual(host.label, "城市漫游")

        press(.down)
        pause()
        XCTAssertFalse(app.buttons["doutv.live.footer.room.live-fixture-2"].exists)
        press(.select)
        pause()
        let followed = app.buttons["doutv.live.host.follow"]
        let chat = app.buttons["doutv.live.chat.open"]
        XCTAssertFalse(app.buttons["doutv.live.playpause"].exists)
        XCTAssertTrue(waitUntilFocused(followed, timeout: 3))
        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(followed, timeout: 3))
        press(.down)
        pause()
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.quality.open"],
                timeout: 3
            )
        )
        press(.down)
        pause()
        XCTAssertTrue(chat.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(chat, timeout: 3))
        press(.select)
        pause()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.chat.title"]
                .waitForExistence(timeout: 3)
        )
        let chatPanel = app.descendants(matching: .any)["doutv.live.chat.panel"]
        XCTAssertTrue(chatPanel.waitForExistence(timeout: 3))
        let chatPanelFrame = app.descendants(matching: .any)["doutv.live.chat.panel.frame"]
        XCTAssertTrue(chatPanelFrame.waitForExistence(timeout: 3))
        XCTAssertEqual(chatPanelFrame.frame.minX, app.frame.width - 640, accuracy: 2)
        XCTAssertEqual(chatPanelFrame.frame.minY, 40, accuracy: 2)
        XCTAssertEqual(chatPanelFrame.frame.maxX, app.frame.width - 40, accuracy: 2)
        XCTAssertEqual(chatPanelFrame.frame.maxY, app.frame.height - 40, accuracy: 2)
        XCTAssertEqual(chatPanelFrame.frame.width, 600, accuracy: 2)
        XCTAssertEqual(chatPanelFrame.frame.height, app.frame.height - 80, accuracy: 2)
        attach("live-chat-floating-panel")
        let chatCompose = app.buttons["doutv.live.chat.compose"]
        XCTAssertTrue(chatCompose.exists)
        XCTAssertTrue(waitUntilFocused(chatCompose, timeout: 3))

        press(.select)
        pause()
        let liveInput = app.descendants(matching: .any)[
            "doutv.live.chat.input"
        ]
        let livePhone = app.buttons["doutv.live.chat.phone"]
        XCTAssertTrue(liveInput.waitForExistence(timeout: 5))
        XCTAssertTrue(livePhone.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(liveInput, timeout: 3))
        let liveSurface = app.descendants(matching: .any)[
            "doutv.live.chat.input.surface"
        ]
        XCTAssertTrue(liveSurface.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(liveSurface.frame.height, 68)
        XCTAssertLessThanOrEqual(liveSurface.frame.height, 76)
        XCTAssertEqual(
            liveSurface.frame.width,
            836,
            accuracy: 2
        )
        XCTAssertEqual(
            liveSurface.frame.midX,
            app.frame.midX,
            accuracy: 2
        )
        XCTAssertGreaterThanOrEqual(
            livePhone.frame.minY - liveSurface.frame.maxY,
            40
        )
        XCTAssertLessThanOrEqual(
            livePhone.frame.minY - liveSurface.frame.maxY,
            48
        )
        attach("live-chat-composer-focused")
        let phoneNavigation: [XCUIRemote.Button] = [
            .down, .right, .left, .down, .down, .up
        ]
        for direction in phoneNavigation where !livePhone.hasFocus {
            press(direction)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(livePhone, timeout: 3))
        press(.select)
        let phoneQR = app.images["doutv.live.chat.phone.qr"]
        XCTAssertTrue(phoneQR.waitForExistence(timeout: 5))
        press(.menu)
        pause(0.6)
        XCTAssertTrue(phoneQR.waitForNonExistence(timeout: 2))
        XCTAssertTrue(liveInput.exists)
        press(.menu)
        pause(0.6)
        XCTAssertTrue(chatPanel.exists)
        XCTAssertTrue(waitUntilFocused(chatCompose, timeout: 3))

        press(.right)
        pause()
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.live.seek.feedback"].exists
        )
        XCTAssertFalse(app.buttons["doutv.live.player.surface"].exists)
        XCTAssertFalse(app.buttons["doutv.live.chat.close"].exists)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.chat.message"]
                .firstMatch
                .exists
        )
        press(.menu)
        pause()
        XCTAssertTrue(app.buttons["doutv.live.player.surface"].hasFocus)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )

        press(.up)
        pause()
        XCTAssertTrue(
            app.buttons["doutv.live.footer.room.live-fixture-2"]
                .waitForExistence(timeout: 3)
        )
        press(.menu)
        pause()

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.buttons["doutv.live.footer.room.live-fixture-2"].exists)
        XCTAssertTrue(app.buttons["doutv.live.player.surface"].hasFocus)

        press(.menu)
        pause()

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.title"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            (routeState.value as? String)?
                .contains("active:route.root.live") == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("scope:section") == true
        )
    }

    @MainActor
    func testLivePlayerCanSwitchQualityAndDefaultsToAutomatic() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "live"
        app.launch()

        let firstRoom = app.buttons[
            "doutv.live.followed.live-fixture-1"
        ]
        XCTAssertTrue(firstRoom.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(firstRoom, timeout: 5))
        press(.select)

        let surface = app.buttons["doutv.live.player.surface"]
        XCTAssertTrue(surface.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(surface, timeout: 5))
        press(.select)
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.host.follow"],
                timeout: 3
            )
        )

        press(.right)
        press(.down)
        let quality = app.buttons["doutv.live.quality.open"]
        XCTAssertTrue(quality.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(quality, timeout: 3))
        XCTAssertTrue(quality.label.contains("自动"))
        attach("live-quality-entry")
        press(.select)

        let panel = app.descendants(matching: .any)[
            "doutv.live.quality.panel"
        ]
        XCTAssertTrue(panel.waitForExistence(timeout: 3))
        let auto = app.buttons["doutv.live.quality.auto"]
        XCTAssertTrue(auto.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilValueContains(auto, "已选择", timeout: 3))
        attach("live-quality-panel")

        let hd1 = app.buttons["doutv.live.quality.hd1"]
        XCTAssertTrue(hd1.waitForExistence(timeout: 3))
        press(.down)
        press(.down)
        press(.down)
        XCTAssertTrue(waitUntilFocused(hd1, timeout: 3))
        press(.select)
        XCTAssertTrue(panel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(quality, timeout: 3))
        XCTAssertTrue(quality.label.contains("超清"))

        press(.select)
        XCTAssertTrue(panel.waitForExistence(timeout: 3))
        press(.up)
        press(.up)
        press(.up)
        XCTAssertTrue(waitUntilFocused(auto, timeout: 3))
        press(.select)
        XCTAssertTrue(panel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(quality, timeout: 3))
        XCTAssertTrue(quality.label.contains("自动"))
    }

    @MainActor
    func testLiveQualityWithRealNetworkWhenEnabled() throws {
        guard ProcessInfo.processInfo.environment[
            "DOUTV_UI_LIVE_QUALITY_E2E"
        ] == "1" else {
            throw XCTSkip("Run with TEST_RUNNER_DOUTV_UI_LIVE_QUALITY_E2E=1")
        }

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_FIXTURE")
        app.launchEnvironment.removeValue(forKey: "DOUTV_UI_AUTHENTICATED")
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "live"
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.title"]
                .waitForExistence(timeout: 30)
        )
        let rooms = app.buttons.matching(
            NSPredicate(
                format:
                    "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                "doutv.live.featured.",
                "doutv.live.followed.",
                "doutv.live.room."
            )
        )
        XCTAssertTrue(rooms.firstMatch.waitForExistence(timeout: 30))
        XCTAssertTrue(
            waitUntilAnyFocused(
                rooms.allElementsBoundByIndex,
                timeout: 10
            )
        )
        press(.select)

        let surface = app.buttons["doutv.live.player.surface"]
        XCTAssertTrue(surface.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilFocused(surface, timeout: 10))
        press(.select)
        let quality = app.buttons["doutv.live.quality.open"]
        XCTAssertTrue(
            quality.waitForExistence(timeout: 8),
            "The first real live room exposed no alternate HLS quality"
        )
        XCTAssertTrue(waitUntilFocused(quality, timeout: 5))
        press(.select)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.quality.panel"]
                .waitForExistence(timeout: 5)
        )
        let options = app.buttons.matching(
            NSPredicate(
                format:
                    "identifier BEGINSWITH %@ AND identifier != %@",
                "doutv.live.quality.",
                "doutv.live.quality.open"
            )
        )
        XCTAssertGreaterThanOrEqual(options.count, 3)
        attach("live-real-quality-panel")

        press(.down)
        let selectedOption = options.allElementsBoundByIndex.first(
            where: \.hasFocus
        )
        XCTAssertNotNil(selectedOption)
        if selectedOption != nil {
            press(.select)
        }
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.quality.panel"]
                .waitForNonExistence(timeout: 3)
        )
        XCTAssertTrue(waitUntilFocused(quality, timeout: 5))

        press(.select)
        let auto = app.buttons["doutv.live.quality.auto"]
        XCTAssertTrue(auto.waitForExistence(timeout: 5))
        for _ in 0..<8 where !auto.hasFocus {
            press(.up)
        }
        XCTAssertTrue(waitUntilFocused(auto, timeout: 3))
        press(.select)
    }

    @MainActor
    func testLivePlaybackFailureHidesChatActionAndFocusesRetry() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_LIVE_PLAYBACK_ERROR"] = "1"
        app.launch()

        enterVideo()
        openSidebar()
        press(.down)
        pause()
        press(.select)

        let followedRoom = app.buttons[
            "doutv.live.followed.live-fixture-1"
        ]
        let featuredRoom = app.buttons[
            "doutv.live.featured.live-fixture-1"
        ]
        XCTAssertTrue(
            waitUntilAnyFocused(
                [followedRoom, featuredRoom],
                timeout: 8
            )
        )
        press(.select)

        let retry = app.buttons["doutv.live.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(retry, timeout: 3))
        XCTAssertFalse(app.buttons["doutv.live.chat.open"].exists)
        XCTAssertFalse(app.buttons["doutv.live.footer.open"].exists)
        attach("live-playback-failure")
    }

    @MainActor
    func testLiveReadyBufferingDoesNotShowInitialLoader() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_LIVE_READY_BUFFERING"] = "1"
        app.launch()

        enterVideo()
        openSidebar()
        press(.down)
        pause()
        press(.select)

        let room = app.buttons["doutv.live.followed.live-fixture-1"]
        XCTAssertTrue(room.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(room, timeout: 5))
        press(.select)

        XCTAssertTrue(
            app.staticTexts["doutv.live.player.title"]
                .waitForExistence(timeout: 8)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.live.buffering"].exists
        )
        XCTAssertTrue(app.buttons["doutv.live.player.surface"].hasFocus)
    }

    @MainActor
    func testLiveControlStateSurvivesFollowAndPlayPauseCommands() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launch()

        enterVideo()
        openSidebar()
        press(.down)
        pause()
        press(.select)

        let room = app.buttons["doutv.live.followed.live-fixture-1"]
        XCTAssertTrue(room.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(room, timeout: 5))
        press(.select)

        let playerSurface = app.buttons["doutv.live.player.surface"]
        XCTAssertTrue(playerSurface.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(playerSurface, timeout: 3))
        XCTAssertFalse(app.buttons["doutv.live.playpause"].exists)

        press(.playPause)
        pause()
        XCTAssertTrue(playerSurface.hasFocus)
        XCTAssertFalse(app.buttons["doutv.live.playpause"].exists)

        press(.select)
        pause()
        let follow = app.buttons["doutv.live.host.follow"]
        let chat = app.buttons["doutv.live.chat.open"]
        XCTAssertTrue(waitUntilFocused(follow, timeout: 3))
        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(follow, timeout: 3))

        press(.select)
        pause()
        XCTAssertTrue(waitUntilFocused(follow, timeout: 3))
        press(.down)
        pause()
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.quality.open"],
                timeout: 3
            )
        )
        press(.down)
        pause()
        XCTAssertTrue(waitUntilFocused(chat, timeout: 3))
        attach("live-control-focus-after-follow")

        let playbackState = app.descendants(matching: .any)[
            "doutv.live.playback.state"
        ]
        let stateBeforePlayPause = playbackState.label
        press(.playPause)
        pause()
        XCTAssertTrue(chat.hasFocus)
        XCTAssertFalse(app.buttons["doutv.live.playpause"].exists)
        XCTAssertNotEqual(
            playbackState.label,
            stateBeforePlayPause
        )
    }

    @MainActor
    func testLiveDuplicateMenuDoesNotEscapeCurrentLayer() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launch()

        enterVideo()
        openSidebar()
        press(.down)
        pause()
        press(.select)

        let room = app.buttons["doutv.live.followed.live-fixture-1"]
        XCTAssertTrue(room.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(room, timeout: 5))
        press(.select)

        let title = app.staticTexts["doutv.live.player.title"]
        let playerSurface = app.buttons["doutv.live.player.surface"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(playerSurface, timeout: 3))

        press(.select)
        pause()
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["doutv.live.host.follow"],
                timeout: 3
            )
        )
        press(.menu)
        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(title.exists)
        XCTAssertTrue(waitUntilFocused(playerSurface, timeout: 3))
        XCTAssertFalse(app.buttons["doutv.live.playpause"].exists)
        attach("live-player-after-duplicate-menu")

        press(.up)
        pause()
        let currentRoom = app.buttons[
            "doutv.live.footer.room.live-fixture-1"
        ]
        XCTAssertTrue(currentRoom.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(currentRoom, timeout: 3))

        press(.menu)
        press(.menu)
        pause(0.6)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(title.exists)
        XCTAssertTrue(waitUntilFocused(playerSurface, timeout: 3))
    }

    @MainActor
    func testLiveBrowserKeepsHeaderAndCanReachLongGridBottom() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_LIVE_LONG_LIST"] = "1"
        app.launchEnvironment["DOUTV_UI_LIVE_LOAD_DELAY_MS"] = "6000"
        app.launch()

        enterVideo()
        openSidebar()
        press(.down)
        pause()
        press(.select)

        let title = app.descendants(matching: .any)[
            "doutv.live.browser.title"
        ]
        let refresh = app.buttons["doutv.live.browser.refresh"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(refresh.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(refresh, timeout: 3))
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.loading"]
                .exists
        )
        let headerY = title.frame.minY

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.loading"]
                .waitForNonExistence(timeout: 8)
        )
        let firstRoom = app.buttons[
            "doutv.live.followed.live-fixture-1"
        ]
        XCTAssertTrue(firstRoom.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(firstRoom, timeout: 5))
        XCTAssertEqual(title.frame.minY, headerY, accuracy: 2)
        XCTAssertTrue(refresh.exists)
        let livePage = app.descendants(matching: .any)[
            "doutv.live.browser.page.surface"
        ]
        XCTAssertGreaterThanOrEqual(
            firstRoom.frame.minX,
            livePage.frame.minX + 12
        )

        for _ in 0..<8 {
            press(.down)
            pause()
        }
        press(.right)
        pause()
        press(.right)
        pause()

        let lastRoom = app.buttons["doutv.live.room.live-fixture-18"]
        XCTAssertTrue(lastRoom.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(lastRoom, timeout: 5))
        XCTAssertEqual(title.frame.minY, headerY, accuracy: 2)
        XCTAssertTrue(refresh.exists)
        XCTAssertLessThanOrEqual(
            lastRoom.frame.maxY,
            app.frame.height - 60
        )
        XCTAssertGreaterThanOrEqual(
            lastRoom.frame.minX,
            livePage.frame.minX + 12
        )
        XCTAssertLessThanOrEqual(
            lastRoom.frame.maxX,
            livePage.frame.maxX - 12
        )
        attach("live-browser-long-grid-bottom")

        press(.select)
        pause()
        let playerTitle = app.staticTexts["doutv.live.player.title"]
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(playerTitle.label.contains("长列表直播频道 18"))

        press(.up)
        pause()
        let currentFooterRoom = app.buttons[
            "doutv.live.footer.room.live-fixture-18"
        ]
        XCTAssertTrue(currentFooterRoom.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(currentFooterRoom, timeout: 5))
        attach("live-footer-current-offscreen")
    }

    @MainActor
    func testVideoLeftOpensAuthorAndRightRestoresActionRail() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        let original = playback.value as? String
        let navigationIndicator = app.descendants(matching: .any)[
            "doutv.navigation.indicator"
        ]
        XCTAssertTrue(navigationIndicator.exists)
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)
        XCTAssertEqual(navigationIndicator.frame.minY, 60, accuracy: 2)

        press(.left)
        pause()
        let authorPanel = app.descendants(matching: .any)["doutv.author.panel"]
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 3))
        XCTAssertFalse(navigationIndicator.hasFocus)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.seek.feedback"].exists
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertNotEqual(playback.value as? String, original)
        XCTAssertTrue(
            (playback.value as? String ?? "").contains("已暂停"),
            playback.value as? String ?? ""
        )

        press(.menu)
        pause()
        XCTAssertTrue(authorPanel.waitForNonExistence(timeout: 2))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        XCTAssertTrue(
            (playback.value as? String ?? "").contains("已暂停")
        )

        press(.menu)
        pause()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar.panel"]
                .waitForExistence(timeout: 3)
        )

        press(.menu)
        pause()
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )

        press(.right)
        pause()
        let author = app.buttons["doutv.action.author"]
        XCTAssertTrue(
            waitUntilFocused(author, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        press(.down)
        pause()
        let like = app.buttons["doutv.action.like"]
        XCTAssertTrue(
            waitUntilFocused(like, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        press(.left)
        pause()
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(like, timeout: 3))
    }

    @MainActor
    func testPlaybackBufferingShowsDelayedFloatingFeedback() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_BUFFERING"] = "1"
        app.launch()
        enterVideo()

        let buffering = app.descendants(matching: .any)[
            "doutv.playback.buffering"
        ]
        XCTAssertTrue(buffering.waitForExistence(timeout: 3))
        XCTAssertEqual(buffering.label, "正在加载视频")
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
        attach("playback-buffering")
    }

    @MainActor
    func testPlaybackFailureFocusesRetryAndNextRecoversVideo() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_PLAYBACK_ERROR"] = "1"
        app.launch()

        let failure = app.descendants(matching: .any)[
            "doutv.playback.failure"
        ]
        let retry = app.buttons["doutv.playback.retry"]
        let next = app.buttons["doutv.playback.next"]
        XCTAssertTrue(failure.waitForExistence(timeout: 3))
        XCTAssertTrue(retry.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(retry, timeout: 3))
        XCTAssertFalse(app.buttons["doutv.action.author"].exists)
        attach("playback-failure")

        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(next, timeout: 3))
        press(.select)
        pause(0.6)

        XCTAssertTrue(failure.waitForNonExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.playback"], timeout: 3)
        )
    }

    @MainActor
    func testPlaybackFailureRetryReloadsCurrentVideo() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_PLAYBACK_ERROR"] = "1"
        app.launch()

        let failure = app.descendants(matching: .any)[
            "doutv.playback.failure"
        ]
        let retry = app.buttons["doutv.playback.retry"]
        XCTAssertTrue(failure.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(retry, timeout: 3))

        press(.select)

        XCTAssertTrue(failure.waitForNonExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.playback"], timeout: 3)
        )
        XCTAssertTrue(app.staticTexts["doutv.title"].exists)
        attach("playback-retry-recovers-current-video")
    }

    @MainActor
    func testVideoSelectFocusesProgressAndPausesPlayback() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        let title = app.staticTexts["doutv.title"]
        let music = app.staticTexts["doutv.music"]
        XCTAssertTrue(music.waitForExistence(timeout: 3))
        let originalTitle = title.label
        let hiddenTitleY = title.frame.minY
        let hiddenMusicBottomMargin = app.frame.height - music.frame.maxY
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertGreaterThanOrEqual(hiddenMusicBottomMargin, 48)
        XCTAssertLessThanOrEqual(
            hiddenMusicBottomMargin,
            78,
            "Hidden metadata must sit on the 60 pt system safe-area edge"
        )

        press(.select)
        pause()

        let progress = app.descendants(matching: .any)["doutv.progress"]
        let author = app.buttons["doutv.action.author"]
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        XCTAssertFalse(author.hasFocus)
        attach("video-progress-focus")
        let progressMetadataGap = progress.frame.minY - music.frame.maxY
        XCTAssertGreaterThanOrEqual(progressMetadataGap, 24)
        XCTAssertLessThanOrEqual(
            progressMetadataGap,
            64,
            "Visible progress must stay close to the music line"
        )
        let status = app.staticTexts["doutv.progress.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 3))
        let progressStatusGap = status.frame.minY - progress.frame.maxY
        XCTAssertGreaterThanOrEqual(progressStatusGap, 8)
        XCTAssertLessThanOrEqual(progressStatusGap, 20)
        let bottomMargin = app.frame.height - status.frame.maxY
        XCTAssertGreaterThanOrEqual(bottomMargin, 60)
        XCTAssertLessThanOrEqual(bottomMargin, 64)
        XCTAssertTrue(app.buttons["doutv.action.like"].exists)
        XCTAssertTrue(app.buttons["doutv.action.comments"].exists)
        XCTAssertEqual(title.label, originalTitle)
        XCTAssertTrue(
            (playback.value as? String ?? "").contains("已暂停"),
            playback.value as? String ?? ""
        )
        XCTAssertLessThan(
            title.frame.minY,
            hiddenTitleY - 40,
            "Persistent metadata should reclaim the progress area"
        )

        press(.menu)
        XCTAssertTrue(progress.waitForNonExistence(timeout: 3))
        pause(0.35)
        XCTAssertEqual(
            title.frame.minY,
            hiddenTitleY,
            accuracy: 3,
            "Hidden progress must return metadata to its lower layout anchor"
        )

        press(.select)
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        XCTAssertLessThan(
            title.frame.minY,
            hiddenTitleY - 40,
            "Revealed progress must raise the same metadata container"
        )
        XCTAssertTrue(progress.waitForExistence(timeout: 1))
        press(.playPause)
        XCTAssertTrue(progress.waitForNonExistence(timeout: 8))
        pause(0.35)
        XCTAssertEqual(
            title.frame.minY,
            hiddenTitleY,
            accuracy: 3,
            "Auto-hidden progress must return metadata to its lower anchor"
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        let switchedTitle = XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "label != %@",
                originalTitle
            ),
            object: title
        )
        press(.up)
        XCTAssertEqual(
            XCTWaiter.wait(for: [switchedTitle], timeout: 3),
            .completed
        )
        XCTAssertFalse(progress.exists)
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        XCTAssertGreaterThanOrEqual(
            playback.frame.height,
            app.frame.height - 2
        )
        attach("video-switched-full-frame")
    }

    @MainActor
    func testProgressAutoHidesAfterFiveSecondsAndRestoresVideoFocus() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        let progress = app.descendants(matching: .any)["doutv.progress"]
        let startedAt = Date()

        press(.select)
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))

        pause(5.5)
        XCTAssertTrue(progress.exists)
        XCTAssertGreaterThanOrEqual(
            Date().timeIntervalSince(startedAt),
            5.0
        )
        press(.playPause)

        XCTAssertTrue(progress.waitForNonExistence(timeout: 7))
        let hint = app.descendants(matching: .any)["doutv.progress.hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 1))
        XCTAssertEqual(hint.label, "上下键切换视频")
        XCTAssertFalse(hint.hasFocus)
        attach("progress-hint-visible")
        XCTAssertGreaterThanOrEqual(
            playback.frame.height,
            app.frame.height - 2
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        attach("progress-auto-hidden")
    }

    @MainActor
    func testProgressConsumesVerticalInputAndActionRailRemainsSeparate() {
        enterVideo()
        press(.select)
        pause()
        let title = app.staticTexts["doutv.title"]
        let originalTitle = title.label
        let playback = app.buttons["doutv.playback"]
        let progress = app.descendants(matching: .any)["doutv.progress"]
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        let originalPlaybackValue = playback.value as? String
        let originalTime = app.staticTexts[
            "doutv.progress.current-time"
        ].label
        let currentTime = app.staticTexts[
            "doutv.progress.current-time"
        ]
        let status = app.staticTexts["doutv.progress.status"]
        let currentTimeMinX = currentTime.frame.minX
        let statusMinX = status.frame.minX

        for input in [XCUIRemote.Button.up, .down] {
            press(input)
            pause()
            XCTAssertTrue(
                waitUntilFocused(progress, timeout: 3),
                "Vertical input must not move focus off progress"
            )
            XCTAssertEqual(title.label, originalTitle)
            XCTAssertEqual(
                playback.value as? String,
                originalPlaybackValue
            )
            XCTAssertTrue(progress.exists)
        }
        attach("progress-vertical-consumed")

        press(.select)
        pause()
        XCTAssertTrue(
            waitUntilFocused(progress, timeout: 3),
            "Select must toggle playback without moving focus"
        )
        XCTAssertEqual(title.label, originalTitle)
        XCTAssertTrue(
            (playback.value as? String ?? "").contains("播放中"),
            playback.value as? String ?? ""
        )
        XCTAssertTrue(progress.exists)

        press(.select)
        pause()
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        XCTAssertTrue(
            (playback.value as? String ?? "").contains("已暂停"),
            playback.value as? String ?? ""
        )
        XCTAssertTrue(progress.exists)

        let beforeSingleStep = currentTime.label
        press(.right)
        pause(0.75)
        let feedback = app.descendants(matching: .any)[
            "doutv.seek.feedback"
        ]
        XCTAssertTrue(feedback.waitForExistence(timeout: 2))
        XCTAssertTrue(feedback.label.contains("快进"), feedback.label)
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        XCTAssertNotEqual(
            currentTime.label,
            originalTime
        )
        XCTAssertEqual(
            durationSeconds(currentTime.label)
                - durationSeconds(beforeSingleStep),
            5,
            accuracy: 1,
            "One Right press must seek exactly one five-second step"
        )
        XCTAssertEqual(
            currentTime.frame.minX,
            currentTimeMinX,
            accuracy: 1,
            "Status changes must not move the current-time slot"
        )
        XCTAssertEqual(
            status.frame.minX,
            statusMinX,
            accuracy: 1,
            "Status icon/text changes must not move the status slot"
        )
        XCTAssertEqual(title.label, originalTitle)

        press(.menu)
        pause()
        let hint = app.descendants(matching: .any)["doutv.progress.hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 1))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        XCTAssertFalse(progress.exists)
        XCTAssertFalse(
            app.buttons["doutv.navigation.搜索"].exists
        )

        press(.right)
        pause()
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.action.author"], timeout: 3)
        )
        press(.down)
        pause()
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.action.like"], timeout: 3)
        )
        XCTAssertFalse(progress.exists)
        XCTAssertEqual(title.label, originalTitle)

        press(.menu)
        pause()
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        XCTAssertEqual(app.state, .runningForeground)

        press(.menu)
        pause(0.6)
        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"]
                .waitForExistence(timeout: 3)
        )
    }

    @MainActor
    func testAuthorPanelUsesWorkGridAndMenuReturnsToVideo() {
        enterVideo()
        press(.select)
        pause()
        focusAuthorFromPlaybackControls()

        press(.select)
        pause()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 3)
        )
        let authorPage = app.descendants(matching: .any)["doutv.author.page.frame"]
        XCTAssertTrue(authorPage.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)
        XCTAssertFalse(app.buttons["doutv.action.like"].exists)
        XCTAssertFalse(app.staticTexts["doutv.title"].exists)
        XCTAssertEqual(authorPage.frame.minX, app.frame.width - 640, accuracy: 2)
        XCTAssertEqual(authorPage.frame.minY, 40, accuracy: 2)
        XCTAssertEqual(authorPage.frame.maxX, app.frame.width - 40, accuracy: 2)
        XCTAssertEqual(authorPage.frame.maxY, app.frame.height - 40, accuracy: 2)
        XCTAssertEqual(authorPage.frame.width, 600, accuracy: 2)
        XCTAssertEqual(authorPage.frame.height, app.frame.height - 80, accuracy: 2)
        XCTAssertFalse(app.buttons["doutv.author.close"].exists)
        XCTAssertFalse(app.buttons["doutv.author.dismiss"].exists)
        let signature = app.staticTexts["doutv.author.signature"]
        XCTAssertTrue(signature.waitForExistence(timeout: 5))
        let profileCover = app.descendants(matching: .any)[
            "doutv.author.cover"
        ]
        let authorName = app.staticTexts["doutv.author.name"]
        let douyinID = app.staticTexts["doutv.author.douyin-id"]
        let authorIP = app.staticTexts["doutv.author.ip"]
        XCTAssertTrue(profileCover.waitForExistence(timeout: 3))
        XCTAssertTrue(authorName.waitForExistence(timeout: 3))
        XCTAssertTrue(douyinID.waitForExistence(timeout: 3))
        XCTAssertTrue(authorIP.waitForExistence(timeout: 3))
        attach("author-panel-3x1-pregeometry")
        XCTAssertEqual(
            profileCover.frame.minX,
            authorPage.frame.minX + 24,
            accuracy: 2
        )
        XCTAssertEqual(
            profileCover.frame.maxX,
            authorPage.frame.maxX - 24,
            accuracy: 2
        )
        XCTAssertGreaterThanOrEqual(
            profileCover.frame.minY,
            authorPage.frame.minY + 24
        )
        XCTAssertEqual(
            profileCover.frame.height,
            profileCover.frame.width / 3,
            accuracy: 4
        )
        let follow = app.buttons["doutv.author.follow"]
        XCTAssertTrue(follow.exists)
        XCTAssertLessThanOrEqual(
            follow.frame.maxX,
            profileCover.frame.maxX - 18
        )
        XCTAssertTrue(douyinID.label.hasPrefix("抖音号 "))
        XCTAssertGreaterThanOrEqual(
            douyinID.frame.minY - authorName.frame.minY,
            48
        )
        XCTAssertTrue(authorIP.label.hasPrefix("IP 属地："))
        XCTAssertGreaterThan(authorIP.frame.minY, signature.frame.maxY)
        let likes = app.descendants(matching: .any)["doutv.author.stat.likes"]
        let avatar = app.otherElements["doutv.author.avatar.image"]
        let following = app.descendants(matching: .any)[
            "doutv.author.stat.following"
        ]
        let followers = app.descendants(matching: .any)[
            "doutv.author.stat.followers"
        ]
        let works = app.buttons.matching(identifier: "doutv.author.work")
        XCTAssertTrue(likes.waitForExistence(timeout: 5))
        XCTAssertTrue(avatar.exists)
        XCTAssertGreaterThanOrEqual(
            avatar.frame.minX,
            profileCover.frame.minX + 10
        )
        XCTAssertEqual(
            avatar.frame.width,
            128,
            accuracy: 2
        )
        XCTAssertTrue(following.exists)
        XCTAssertTrue(followers.exists)
        XCTAssertFalse(app.buttons["doutv.author.stat.following"].exists)
        XCTAssertFalse(app.buttons["doutv.author.stat.followers"].exists)
        XCTAssertTrue(works.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(works.firstMatch, timeout: 3))
        for index in 4..<works.count {
            let thirdRowCard = works.element(boundBy: index)
            guard thirdRowCard.exists else { continue }
            XCTAssertGreaterThanOrEqual(
                thirdRowCard.frame.minY,
                authorPage.frame.maxY - 24,
                "The default author viewport must not reveal a third row"
            )
        }
        XCTAssertFalse(app.buttons["doutv.author.mode.works"].exists)
        XCTAssertFalse(app.buttons["doutv.author.mode.related"].exists)
        XCTAssertEqual(
            likes.frame.minX,
            authorPage.frame.minX + 24,
            accuracy: 2
        )
        XCTAssertEqual(signature.frame.minX, likes.frame.minX, accuracy: 2)
        XCTAssertEqual(authorIP.frame.minX, likes.frame.minX, accuracy: 2)
        press(.left)
        pause()
        XCTAssertFalse(app.descendants(matching: .any)["doutv.seek.feedback"].exists)
        XCTAssertFalse(app.buttons["doutv.playback"].hasFocus)
        XCTAssertGreaterThan(following.frame.minX - likes.frame.maxX, 4)
        XCTAssertGreaterThanOrEqual(likes.frame.minY - avatar.frame.maxY, 12)
        XCTAssertGreaterThanOrEqual(signature.frame.minY - likes.frame.maxY, 12)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.stat.works"].exists
        )
        XCTAssertGreaterThanOrEqual(works.count, 3)
        let first = works.element(boundBy: 0)
        let second = works.element(boundBy: 1)
        let third = works.element(boundBy: 2)
        let fourth = works.element(boundBy: 3)
        attach("author-panel-first-row-focus")
        press(.down)
        pause()
        let focusedSecondRow = [third, fourth].first { $0.hasFocus }
        XCTAssertNotNil(focusedSecondRow)
        if let focusedSecondRow {
            attach("author-panel-second-row-focus")
            XCTAssertGreaterThanOrEqual(
                focusedSecondRow.frame.minY
                    - max(first.frame.maxY, second.frame.maxY),
                10
            )
            XCTAssertGreaterThanOrEqual(
                focusedSecondRow.frame.minY,
                authorPage.frame.minY + 24
            )
            XCTAssertLessThanOrEqual(
                focusedSecondRow.frame.maxY,
                authorPage.frame.maxY - 24
            )
        }
        XCTAssertTrue(
            works.allElementsBoundByIndex.contains(where: { $0.hasFocus })
        )
        let focusedWorks = works.allElementsBoundByIndex.filter(\.hasFocus)
        XCTAssertEqual(focusedWorks.count, 1)
        if let focusedWork = focusedWorks.first {
            for otherWork in works.allElementsBoundByIndex
            where otherWork.elementType == .button
                && otherWork.identifier == "doutv.author.work"
                && otherWork.frame != focusedWork.frame {
                XCTAssertFalse(
                    focusedWork.frame.insetBy(dx: -1, dy: -1)
                        .intersects(otherWork.frame.insetBy(dx: 1, dy: 1))
                )
            }
        }

        press(.up)
        pause()
        XCTAssertTrue(
            app.buttons["doutv.author.follow"].hasFocus
                || works.allElementsBoundByIndex.contains(where: { $0.hasFocus })
        )
        XCTAssertFalse(app.buttons["doutv.playback"].hasFocus)
        XCTAssertEqual(first.frame.midY, second.frame.midY, accuracy: 2)
        XCTAssertLessThan(first.frame.maxX, second.frame.minX)
        XCTAssertGreaterThan(third.frame.midY, first.frame.midY)
        XCTAssertEqual(third.frame.midX, first.frame.midX, accuracy: 2)
        XCTAssertEqual(fourth.frame.midY, third.frame.midY, accuracy: 2)
        for card in [first, second, third, fourth] {
            XCTAssertGreaterThanOrEqual(
                card.frame.minX,
                authorPage.frame.minX + 12
            )
            XCTAssertLessThanOrEqual(
                card.frame.maxX,
                authorPage.frame.maxX - 12
            )
        }
        XCTAssertGreaterThanOrEqual(
            first.frame.minY - authorIP.frame.maxY,
            12
        )
        XCTAssertLessThanOrEqual(
            first.frame.maxY,
            authorPage.frame.maxY - 24
        )
        XCTAssertLessThanOrEqual(
            second.frame.maxY,
            authorPage.frame.maxY - 24
        )
        XCTAssertLessThanOrEqual(
            third.frame.maxY,
            authorPage.frame.maxY - 24
        )
        XCTAssertLessThanOrEqual(
            fourth.frame.maxY,
            authorPage.frame.maxY - 24
        )

        press(.menu)
        pause()

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.panel"].exists
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
    }

    @MainActor
    func testAuthorMetricsAreStaticAndWorksOnlySurfaceRemainsIndependent() {
        enterVideo()
        press(.select)
        pause()
        focusAuthorFromPlaybackControls()
        press(.select)
        pause()

        let following = app.descendants(matching: .any)[
            "doutv.author.stat.following"
        ]
        let followers = app.descendants(matching: .any)[
            "doutv.author.stat.followers"
        ]
        let works = app.buttons.matching(identifier: "doutv.author.work")
        let follow = app.buttons["doutv.author.follow"]
        XCTAssertTrue(following.waitForExistence(timeout: 5))
        XCTAssertTrue(followers.exists)
        XCTAssertFalse(app.buttons["doutv.author.stat.following"].exists)
        XCTAssertFalse(app.buttons["doutv.author.stat.followers"].exists)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.follow.page"].exists
        )
        XCTAssertFalse(app.buttons["doutv.author.mode.works"].exists)
        XCTAssertFalse(app.buttons["doutv.author.mode.related"].exists)
        XCTAssertTrue(works.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(works.firstMatch, timeout: 3))

        press(.up)
        XCTAssertTrue(waitUntilFocused(follow, timeout: 3))
        press(.down)
        XCTAssertTrue(waitUntilFocused(works.firstMatch, timeout: 3))

        press(.left)
        pause()
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.seek.feedback"].exists
        )
        XCTAssertTrue(waitUntilFocused(works.firstMatch, timeout: 2))
        press(.right)
        pause()
        XCTAssertTrue(
            works.allElementsBoundByIndex.contains(where: \.hasFocus)
        )
        XCTAssertEqual(
            works.allElementsBoundByIndex.filter(\.hasFocus).count,
            1
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.follow.page"].exists
        )
    }

    @MainActor
    func testAuthorPanelPrewarmsBeforeSelection() {
        enterVideo()
        let scopeState = app.descendants(matching: .any)[
            "doutv.feed.scope.state"
        ]
        XCTAssertTrue(scopeState.waitForExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilValueContains(
                scopeState,
                "prewarmed:true",
                timeout: 4
            ),
            "The current author panel must finish layout prewarming " +
            "before its first presentation"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.panel"].exists,
            "A hidden prewarm surface must stay outside the accessibility tree"
        )

        let playback = app.buttons["doutv.playback"]
        let title = app.staticTexts["doutv.title"]
        let firstTitle = title.label
        press(.up)
        pause(0.8)
        XCTAssertNotEqual(
            title.label,
            firstTitle,
            "A hidden prewarm panel must not consume video direction input"
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        pause(0.8)

        focusAuthorFromPlaybackControls()
        press(.select)

        let panel = app.descendants(matching: .any)["doutv.author.panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 4))
        let firstWork = panel.buttons
            .matching(identifier: "doutv.author.work")
            .firstMatch
        XCTAssertTrue(firstWork.waitForExistence(timeout: 4))
        XCTAssertTrue(
            waitUntilFocused(firstWork, timeout: 4),
            "The playback author panel must open on the first work " +
                "without reacquiring the current playback position"
        )
    }

    @MainActor
    func testAuthorPanelReopensOnUpdatedAuthorWithoutCurrentWorkPositioning() {
        enterVideo()
        let title = app.staticTexts["doutv.title"]
        let firstTitle = title.label

        focusAuthorFromPlaybackControls()
        press(.select)
        let panel = app.descendants(matching: .any)["doutv.author.panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let firstWork = panel.buttons
            .matching(identifier: "doutv.author.work")
            .firstMatch
        XCTAssertTrue(waitUntilFocused(firstWork, timeout: 5))

        press(.menu)
        XCTAssertTrue(panel.waitForNonExistence(timeout: 3))
        press(.up)
        pause(0.8)
        let secondTitle = title.label
        XCTAssertNotEqual(secondTitle, firstTitle)

        focusAuthorFromPlaybackControls()
        press(.select)
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let focusedSecond = panel.buttons
            .matching(identifier: "doutv.author.work")
            .allElementsBoundByIndex
            .first(where: \.hasFocus)
        XCTAssertNotNil(focusedSecond)
        XCTAssertTrue(
            focusedSecond.map(accessibilityText)?.contains(secondTitle)
                == true
        )
        let reopenedCover = panel.descendants(matching: .any)[
            "doutv.author.cover"
        ]
        let reopenedFrame = panel.descendants(matching: .any)[
            "doutv.author.page.frame"
        ]
        XCTAssertTrue(reopenedCover.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(
            reopenedCover.frame.minY,
            reopenedFrame.frame.minY + 24
        )
    }

    @MainActor
    func testAuthorPanelMenuClosesWithoutLeavingApp() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_OPEN_AUTHOR"] = "1"
        app.launch()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 8)
        )

        press(.menu)
        pause(0.8)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForNonExistence(timeout: 3)
        )
        XCTAssertTrue(
            app.buttons["doutv.playback"].waitForExistence(timeout: 3)
        )
    }

    @MainActor
    func testAuthorPanelOpensAtFirstWorkAndSwitchesInsideAuthorPlayer() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_OPEN_AUTHOR"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHOR_LONG_WORKS"] = "1"
        app.launch()

        let authorPage = app.descendants(matching: .any)[
            "doutv.author.page.frame"
        ]
        let profileCover = app.descendants(matching: .any)[
            "doutv.author.cover"
        ]
        let works = app.buttons.matching(identifier: "doutv.author.work")
        XCTAssertTrue(authorPage.waitForExistence(timeout: 8))
        XCTAssertTrue(profileCover.waitForExistence(timeout: 5))
        XCTAssertTrue(works.firstMatch.waitForExistence(timeout: 5))
        let debugFocus = app.descendants(matching: .any)[
            "doutv.author.focus.state"
        ]
        let initialFirstWork = works.firstMatch
        XCTAssertTrue(
            waitUntilFocused(initialFirstWork, timeout: 5),
            "works=\(works.count), focus=\(debugFocus.value as? String ?? "nil")"
        )
        XCTAssertGreaterThanOrEqual(
            profileCover.frame.minY,
            authorPage.frame.minY + 24
        )

        press(.down)
        pause(0.6)
        press(.down)
        pause(0.6)

        let focusedWork = works.element(boundBy: 4)
        XCTAssertTrue(focusedWork.waitForExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(focusedWork, timeout: 4),
            "focus=\(debugFocus.value as? String ?? "nil"), works=\(works.count)"
        )
        XCTAssertLessThan(
            profileCover.frame.maxY,
            authorPage.frame.minY,
            "The profile header must scroll out with the work grid"
        )
        XCTAssertGreaterThanOrEqual(
            focusedWork.frame.minY,
            authorPage.frame.minY + 24
        )
        XCTAssertLessThanOrEqual(
            focusedWork.frame.maxY,
            authorPage.frame.maxY - 24
        )

        let selectedWorkDescription =
            focusedWork.label.components(separatedBy: "，").first ?? ""
        XCTAssertFalse(selectedWorkDescription.isEmpty)
        press(.select)
        pause(0.8)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        let playback = authorPlayer.buttons["doutv.playback"].firstMatch
        XCTAssertTrue(playback.waitForExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                selectedWorkDescription,
                timeout: 5
            )
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        press(.left)
        pause(0.8)

        let playerAuthorPage = authorPlayer.descendants(matching: .any)[
            "doutv.author.page.frame"
        ]
        let playerCover = authorPlayer.descendants(matching: .any)[
            "doutv.author.cover"
        ]
        let playerFirstWork = authorPlayer.buttons
            .matching(identifier: "doutv.author.work")
            .firstMatch
        XCTAssertTrue(playerAuthorPage.waitForExistence(timeout: 5))
        XCTAssertTrue(playerCover.exists)
        XCTAssertTrue(playerFirstWork.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(playerFirstWork, timeout: 5))
        XCTAssertGreaterThanOrEqual(
            playerCover.frame.minY,
            playerAuthorPage.frame.minY + 24
        )
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                selectedWorkDescription,
                timeout: 3
            )
        )

        press(.right)
        let playerSecondWork = authorPlayer.buttons
            .matching(identifier: "doutv.author.work")
            .element(boundBy: 1)
        XCTAssertTrue(waitUntilFocused(playerSecondWork, timeout: 4))
        let switchedDescription =
            playerSecondWork.label.components(separatedBy: "，").first
                ?? playerSecondWork.label
        XCTAssertFalse(switchedDescription.isEmpty)
        press(.select)
        pause(0.8)

        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(playerAuthorPage.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 4))
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                switchedDescription,
                timeout: 5
            )
        )
        XCTAssertFalse(
            app.descendants(matching: .any)[
                "doutv.playback.page.state.2"
            ].exists
        )

        pause(0.8)
        press(.menu)
        pause(0.8)
        XCTAssertTrue(authorPlayer.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(focusedWork, timeout: 4))
    }

    @MainActor
    func testAuthorPanelScrollHandlesDirectionalBoundaries() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_OPEN_AUTHOR"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHOR_VERY_LONG_WORKS"] = "1"
        app.launch()

        let authorPage = app.descendants(matching: .any)[
            "doutv.author.page.frame"
        ]
        let profileCover = app.descendants(matching: .any)[
            "doutv.author.cover"
        ]
        let works = app.buttons.matching(identifier: "doutv.author.work")
        XCTAssertTrue(authorPage.waitForExistence(timeout: 8))
        XCTAssertTrue(profileCover.waitForExistence(timeout: 5))
        XCTAssertTrue(works.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["doutv.author.mode.works"].exists)
        XCTAssertFalse(app.buttons["doutv.author.mode.related"].exists)

        let initialFirst = works.firstMatch
        XCTAssertTrue(initialFirst.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(initialFirst, timeout: 5))
        XCTAssertGreaterThanOrEqual(
            profileCover.frame.minY,
            authorPage.frame.minY + 24
        )

        func work(_ description: String) -> XCUIElement {
            app.buttons.matching(
                NSPredicate(
                    format: "identifier == %@ AND label CONTAINS %@",
                    "doutv.author.work",
                    description
                )
            ).firstMatch
        }

        press(.up)
        let follow = app.buttons["doutv.author.follow"]
        XCTAssertTrue(waitUntilFocused(follow, timeout: 3))
        XCTAssertGreaterThanOrEqual(
            profileCover.frame.minY,
            authorPage.frame.minY + 24
        )

        press(.down)
        XCTAssertTrue(waitUntilFocused(initialFirst, timeout: 3))
        XCTAssertGreaterThanOrEqual(
            profileCover.frame.minY,
            authorPage.frame.minY + 24
        )

        for description in [
            "深夜食堂：一碗热气腾腾的番茄牛腩面。",
            "长列表测试作品 1",
            "长列表测试作品 3",
            "长列表测试作品 5",
            "长列表测试作品 7"
        ] {
            press(.down)
            XCTAssertTrue(
                waitUntilFocused(work(description), timeout: 3)
            )
        }
        let lastRowLeft = work("长列表测试作品 7")
        let lastRowRight = work("长列表测试作品 8")
        XCTAssertTrue(waitUntilFocused(lastRowLeft, timeout: 3))
        XCTAssertLessThan(
            profileCover.frame.maxY,
            authorPage.frame.minY
        )
        XCTAssertGreaterThanOrEqual(
            lastRowLeft.frame.minY,
            authorPage.frame.minY + 24
        )
        XCTAssertLessThanOrEqual(
            lastRowLeft.frame.maxY,
            authorPage.frame.maxY - 24
        )

        press(.left)
        pause()
        XCTAssertTrue(lastRowLeft.hasFocus)
        XCTAssertTrue(waitUntilFocused(lastRowLeft, timeout: 2))

        press(.right)
        XCTAssertTrue(waitUntilFocused(lastRowRight, timeout: 3))
        XCTAssertGreaterThanOrEqual(
            lastRowRight.frame.minY,
            authorPage.frame.minY + 24
        )
        XCTAssertLessThanOrEqual(
            lastRowRight.frame.maxY,
            authorPage.frame.maxY - 24
        )
        press(.right)
        pause()
        XCTAssertTrue(lastRowRight.hasFocus)
        XCTAssertTrue(waitUntilFocused(lastRowRight, timeout: 2))

        press(.down)
        pause()
        XCTAssertTrue(lastRowRight.hasFocus)
        XCTAssertEqual(
            works.allElementsBoundByIndex.filter(\.hasFocus).count,
            1
        )

        let lastWorkDescription =
            lastRowRight.label.components(separatedBy: "，").first ?? ""
        XCTAssertFalse(lastWorkDescription.isEmpty)
        press(.select)
        pause(0.8)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        let playback = authorPlayer.buttons["doutv.playback"].firstMatch
        XCTAssertTrue(playback.waitForExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                lastWorkDescription,
                timeout: 5
            )
        )
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        press(.left)
        pause(0.8)
        let playerAuthorPage = authorPlayer.descendants(matching: .any)[
            "doutv.author.page.frame"
        ]
        let playerCover = authorPlayer.descendants(matching: .any)[
            "doutv.author.cover"
        ]
        let playerFirstWork = authorPlayer.buttons
            .matching(identifier: "doutv.author.work")
            .firstMatch
        XCTAssertTrue(playerAuthorPage.waitForExistence(timeout: 5))
        XCTAssertTrue(playerCover.exists)
        XCTAssertTrue(playerFirstWork.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(playerFirstWork, timeout: 5))
        XCTAssertGreaterThanOrEqual(
            playerCover.frame.minY,
            playerAuthorPage.frame.minY + 24
        )
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                lastWorkDescription,
                timeout: 3
            )
        )

        press(.menu)
        XCTAssertTrue(playerAuthorPage.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        press(.menu)
        pause(0.8)
        XCTAssertTrue(authorPlayer.waitForNonExistence(timeout: 3))
        let returnState = app.descendants(matching: .any)[
            "doutv.author.return.state"
        ]
        XCTAssertTrue(
            waitUntilFocused(lastRowRight, timeout: 5),
            "return=\(returnState.value as? String ?? "nil"), " +
                "focus=\(app.descendants(matching: .any)["doutv.author.focus.state"].value as? String ?? "nil"), " +
                "target=\(lastRowRight.frame), panel=\(authorPage.frame)"
        )
        XCTAssertTrue(
            (returnState.value as? String ?? "")
                .contains("cacheRecent:none")
        )
        XCTAssertLessThan(
            profileCover.frame.maxY,
            authorPage.frame.minY
        )
    }

    @MainActor
    func testSecondaryAuthorSelectionKeepsHomePanelFocusAndPosition() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_OPEN_AUTHOR"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHOR_VERY_LONG_WORKS"] = "1"
        app.launch()

        let homePanel = app.descendants(matching: .any)[
            "doutv.author.panel"
        ]
        let homeWorks = homePanel.buttons.matching(
            identifier: "doutv.author.work"
        )
        let focusState = homePanel.descendants(matching: .any)[
            "doutv.author.focus.state"
        ]
        let homeReturnState = homePanel.descendants(matching: .any)[
            "doutv.author.return.state"
        ]
        let homePanelInstance = homePanel.descendants(matching: .any)[
            "doutv.author.panel.instance"
        ]
        XCTAssertTrue(homePanel.waitForExistence(timeout: 8))
        XCTAssertTrue(homeWorks.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(homePanelInstance.waitForExistence(timeout: 3))
        let homePanelInstanceID = homePanelInstance.value as? String

        let originalFocusedWorks = homeWorks
            .allElementsBoundByIndex
            .filter(\.hasFocus)
        XCTAssertEqual(originalFocusedWorks.count, 1)
        let originalFocusedWork = originalFocusedWorks[0]
        let originalLabel = originalFocusedWork.label
        let originalFrame = originalFocusedWork.frame
        let originalFocusState = focusState.value as? String
        let originalWorkCount = homeWorks.count

        pause(0.8)
        press(.select)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        let queueInstance = app.descendants(matching: .any)[
            "doutv.author.queue.instance"
        ]
        XCTAssertTrue(queueInstance.waitForExistence(timeout: 3))
        let firstPageState = app.descendants(matching: .any)[
            "doutv.playback.page.state.1"
        ]
        XCTAssertTrue(firstPageState.waitForExistence(timeout: 3))
        let firstPageSessionID = routeField(
            firstPageState.value as? String,
            "session"
        )
        XCTAssertTrue(
            authorPlayer.buttons["doutv.playback"]
                .firstMatch
                .waitForExistence(timeout: 3)
        )

        press(.left)
        let secondaryPanel = authorPlayer.descendants(matching: .any)[
            "doutv.author.panel"
        ]
        XCTAssertTrue(secondaryPanel.waitForExistence(timeout: 5))
        let secondaryWorks = secondaryPanel.buttons.matching(
            identifier: "doutv.author.work"
        )
        XCTAssertTrue(secondaryWorks.firstMatch.waitForExistence(timeout: 5))
        let secondarySelection = secondaryWorks.matching(
            NSPredicate(
                format: "label CONTAINS %@",
                "深夜食堂：一碗热气腾腾的番茄牛腩面。"
            )
        ).firstMatch
        XCTAssertTrue(secondarySelection.waitForExistence(timeout: 3))
        for _ in 0..<10 where !secondarySelection.hasFocus {
            press(.down)
        }
        XCTAssertTrue(
            waitUntilFocused(secondarySelection, timeout: 4)
        )
        let selectedDescription =
            secondarySelection.label.components(separatedBy: "，").first
                ?? secondarySelection.label
        press(.select)
        pause(0.8)

        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(secondaryPanel.waitForNonExistence(timeout: 3))
        XCTAssertFalse(
            app.descendants(matching: .any)[
                "doutv.playback.page.state.2"
            ].exists
        )
        XCTAssertEqual(
            routeField(firstPageState.value as? String, "session"),
            firstPageSessionID
        )
        let playback = authorPlayer.buttons["doutv.playback"].firstMatch
        XCTAssertTrue(waitUntilFocused(playback, timeout: 4))
        XCTAssertTrue(
            waitUntilValueContains(
                playback,
                selectedDescription,
                timeout: 5
            )
        )
        attach("author-player-in-place-switch")

        press(.menu)
        pause(0.8)
        XCTAssertTrue(homePanel.waitForExistence(timeout: 5))
        XCTAssertFalse(authorPlayer.waitForExistence(timeout: 5))
        XCTAssertEqual(
            homePanelInstance.value as? String,
            homePanelInstanceID,
            "The source author panel must remain the same instance"
        )

        for _ in 0..<24 {
            let focusedWorks = homeWorks
                .allElementsBoundByIndex
                .filter(\.hasFocus)
            XCTAssertEqual(focusedWorks.count, 1)
            if focusedWorks.count == 1 {
                XCTAssertEqual(focusedWorks[0].label, originalLabel)
                XCTAssertEqual(
                    focusedWorks[0].frame.minX,
                    originalFrame.minX,
                    accuracy: 2
                )
                XCTAssertEqual(
                    focusedWorks[0].frame.minY,
                    originalFrame.minY,
                    accuracy: 2
                )
            }
            XCTAssertTrue(
                (homeReturnState.value as? String ?? "")
                    .contains("cacheRecent:none")
            )
            XCTAssertEqual(focusState.value as? String, originalFocusState)
            pause(0.05)
        }

        XCTAssertEqual(homeWorks.count, originalWorkCount)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testSecondaryAuthorPanelCloseReopenPreservesFocusedWorkPosition() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_OPEN_AUTHOR"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHOR_VERY_LONG_WORKS"] = "1"
        app.launch()

        let homePanel = app.descendants(matching: .any)[
            "doutv.author.panel"
        ]
        XCTAssertTrue(homePanel.waitForExistence(timeout: 8))
        pause(0.8)
        press(.select)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        XCTAssertTrue(
            authorPlayer.buttons["doutv.playback"]
                .firstMatch
                .waitForExistence(timeout: 3)
        )

        press(.left)
        let secondaryPanel = authorPlayer.descendants(matching: .any)[
            "doutv.author.panel"
        ]
        XCTAssertTrue(secondaryPanel.waitForExistence(timeout: 5))
        let secondaryWorks = secondaryPanel.buttons.matching(
            identifier: "doutv.author.work"
        )
        let secondaryPanelInstance = secondaryPanel.descendants(
            matching: .any
        )["doutv.author.panel.instance"]
        XCTAssertTrue(secondaryWorks.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(secondaryPanelInstance.waitForExistence(timeout: 3))
        let secondaryPanelInstanceID =
            secondaryPanelInstance.value as? String

        for _ in 0..<4 {
            press(.down)
            pause(0.3)
        }
        let focusedBeforeClose = secondaryWorks
            .allElementsBoundByIndex
            .filter(\.hasFocus)
        XCTAssertEqual(focusedBeforeClose.count, 1)
        let focusedLabelBeforeClose = focusedBeforeClose[0].label
        let focusedFrameBeforeClose = focusedBeforeClose[0].frame

        press(.menu)
        XCTAssertTrue(secondaryPanel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(
                authorPlayer.buttons["doutv.playback"].firstMatch,
                timeout: 3
            )
        )

        press(.left)
        XCTAssertTrue(secondaryPanel.waitForExistence(timeout: 3))
        XCTAssertEqual(
            secondaryPanel.descendants(matching: .any)[
                "doutv.author.panel.instance"
            ].value as? String,
            secondaryPanelInstanceID,
            "Closing and reopening the panel must preserve its instance"
        )
        let reopenedWorks = secondaryPanel.buttons.matching(
            identifier: "doutv.author.work"
        )
        XCTAssertTrue(reopenedWorks.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(
            waitUntilAnyFocused(
                reopenedWorks.allElementsBoundByIndex,
                timeout: 5
            ),
            "focus=\(secondaryPanel.descendants(matching: .any)["doutv.author.focus.state"].value as? String ?? "nil"), " +
                "state=\(secondaryPanel.descendants(matching: .any)["doutv.author.return.state"].value as? String ?? "nil")"
        )
        let focusedAfterReopen = reopenedWorks
            .allElementsBoundByIndex
            .filter(\.hasFocus)
        XCTAssertEqual(focusedAfterReopen.count, 1)
        XCTAssertEqual(
            focusedAfterReopen[0].label,
            focusedLabelBeforeClose,
            "Closing and reopening an author panel must preserve its focus; " +
                "before=\(focusedLabelBeforeClose), " +
                "after=\(focusedAfterReopen[0].label), " +
                "targetFrame=\(reopenedWorks.matching(NSPredicate(format: "label == %@", focusedLabelBeforeClose)).firstMatch.frame), " +
                "focus=\(secondaryPanel.descendants(matching: .any)["doutv.author.focus.state"].value as? String ?? "nil"), " +
                "state=\(secondaryPanel.descendants(matching: .any)["doutv.author.return.state"].value as? String ?? "nil")"
        )
        XCTAssertEqual(
            focusedAfterReopen[0].frame.minX,
            focusedFrameBeforeClose.minX,
            accuracy: 2,
            "Closing and reopening an author panel must preserve its position"
        )
        XCTAssertEqual(
            focusedAfterReopen[0].frame.minY,
            focusedFrameBeforeClose.minY,
            accuracy: 2,
            "Closing and reopening an author panel must preserve its position"
        )
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testAuthorWorkOpensScopedPlayerWithoutMenuAndMenuRestoresAuthorPage() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_OPEN_AUTHOR"] = "1"
        app.launch()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 8)
        )
        let works = app.buttons.matching(identifier: "doutv.author.work")
        XCTAssertTrue(works.firstMatch.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(works.count, 2)
        let work = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "沿着海岸线开一整天")
        ).firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        for _ in 0..<4
        where !works.allElementsBoundByIndex.contains(where: { $0.hasFocus }) {
            press(.down)
            pause()
        }
        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(work, timeout: 5))
        let selectedWorkDescription =
            work.label.components(separatedBy: "，").first ?? work.label
        press(.select)
        pause(0.8)

        let authorPlayer = app.descendants(matching: .any)["doutv.author.player"]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        let detachedRouteState = app.descendants(matching: .any)[
            "doutv.route.focus.state"
        ]
        XCTAssertTrue(detachedRouteState.waitForExistence(timeout: 3))
        XCTAssertTrue(
            (detachedRouteState.value as? String)?
                .contains("active:route.author.playback.page.detached") == true
        )
        XCTAssertTrue(
            (detachedRouteState.value as? String)?
                .contains("depth:1") == true
        )
        XCTAssertTrue(
            (detachedRouteState.value as? String)?
                .contains("scope:app") == true
        )
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)
        let playback = authorPlayer.buttons["doutv.playback"].firstMatch
        XCTAssertTrue(playback.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilValueContains(
            playback,
            selectedWorkDescription,
            timeout: 5
        ))
        attach("author-work-player")

        let backIndicator =
            authorPlayer.descendants(matching: .any)[
                "doutv.author.player.back"
            ]
        XCTAssertTrue(backIndicator.waitForExistence(timeout: 3))
        XCTAssertEqual(backIndicator.label, "返回作者详情")
        XCTAssertEqual(backIndicator.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(backIndicator.frame.width, 60, accuracy: 2)
        let authorAction = authorPlayer.buttons["doutv.action.author"]
        XCTAssertEqual(
            authorAction.frame.maxX,
            app.frame.width - 60,
            accuracy: 2
        )
        XCTAssertTrue(authorPlayer.staticTexts["doutv.title"].exists)
        XCTAssertTrue(authorPlayer.staticTexts["doutv.music"].exists)
        XCTAssertTrue(authorAction.exists)
        XCTAssertTrue(authorPlayer.buttons["doutv.action.like"].exists)
        XCTAssertTrue(authorPlayer.buttons["doutv.action.collect"].exists)
        XCTAssertTrue(authorPlayer.buttons["doutv.action.comments"].exists)
        XCTAssertTrue(authorPlayer.buttons["doutv.action.more"].exists)

        let authorProgress =
            authorPlayer.descendants(matching: .any)["doutv.progress"]
        XCTAssertFalse(authorProgress.exists)
        press(.select)
        XCTAssertTrue(authorProgress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(authorProgress, timeout: 3))
        XCTAssertTrue(
            (playback.value as? String ?? "").contains("已暂停"),
            playback.value as? String ?? ""
        )
        pause(0.2)
        press(.playPause)
        XCTAssertTrue(authorProgress.waitForNonExistence(timeout: 7))
        let authorHint =
            authorPlayer.descendants(matching: .any)["doutv.progress.hint"]
        XCTAssertTrue(authorHint.waitForExistence(timeout: 1))
        XCTAssertEqual(authorHint.label, "上下键切换视频")
        attach("author-progress-hint-visible")
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        attach("author-progress-auto-hidden")

        press(.left)
        pause()
        XCTAssertTrue(
            authorPlayer.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 3)
        )
        let playerScopeAuthorPanel =
            authorPlayer.descendants(matching: .any)["doutv.author.panel"]
        press(.menu)
        pause()
        XCTAssertTrue(playerScopeAuthorPanel.waitForNonExistence(timeout: 2))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        press(.right)
        pause()
        XCTAssertTrue(
            waitUntilFocused(
                authorPlayer.buttons["doutv.action.author"],
                timeout: 3
            )
        )
        press(.right)
        pause()
        XCTAssertTrue(
            authorPlayer.buttons["doutv.action.author"].hasFocus
        )
        press(.left)
        pause()
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        press(.select)
        XCTAssertTrue(authorProgress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(authorProgress, timeout: 3))

        let playerAuthorPanel =
            authorPlayer.descendants(matching: .any)["doutv.author.panel"]
        let playerFirstWork = authorPlayer.buttons
            .matching(identifier: "doutv.author.work")
            .firstMatch
        let loadCounts =
            authorPlayer.descendants(matching: .any)[
                "doutv.author.load-counts"
            ]
        let actionAuthor = authorPlayer.buttons["doutv.action.author"]

        press(.up)
        pause()
        XCTAssertTrue(waitUntilFocused(authorProgress, timeout: 3))
        press(.menu)
        pause()
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        XCTAssertTrue(authorProgress.waitForNonExistence(timeout: 3))
        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(actionAuthor, timeout: 3))
        press(.select)
        pause(0.8)

        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(playerAuthorPanel.waitForExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(playerFirstWork, timeout: 5),
            "focus=" +
                "\(authorPlayer.descendants(matching: .any)["doutv.author.focus.state"].value as? String ?? "nil"), " +
                "state=" +
                "\(authorPlayer.descendants(matching: .any)["doutv.author.return.state"].value as? String ?? "nil"), " +
                "target=\(playerFirstWork.frame)"
        )
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)
        let initialLoadCounts = loadCounts.value as? String
        XCTAssertEqual(initialLoadCounts, "works:0,profile:0")
        attach("author-player-author-panel")

        press(.menu)
        pause(0.5)
        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(playerAuthorPanel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(backIndicator.exists)

        press(.select)
        pause(0.5)
        XCTAssertTrue(authorProgress.waitForExistence(timeout: 3))
        press(.down)
        pause()
        XCTAssertTrue(waitUntilFocused(authorProgress, timeout: 3))
        press(.menu)
        pause()
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(actionAuthor, timeout: 3))
        press(.select)
        pause(0.8)

        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(playerAuthorPanel.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(playerFirstWork, timeout: 5))
        XCTAssertEqual(loadCounts.value as? String, initialLoadCounts)
        press(.menu)
        pause(0.5)
        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(playerAuthorPanel.waitForNonExistence(timeout: 3))

        press(.select)
        pause(0.5)
        XCTAssertTrue(authorProgress.waitForExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(authorProgress, timeout: 3))
        press(.menu)
        pause()
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        press(.right)
        pause()
        for _ in 0..<3 {
            press(.down)
            pause()
        }
        let playerComments = authorPlayer.buttons["doutv.action.comments"]
        XCTAssertTrue(waitUntilFocused(playerComments, timeout: 3))
        press(.select)
        XCTAssertTrue(
            authorPlayer.descendants(matching: .any)["doutv.comments.panel"]
                .waitForExistence(timeout: 5)
        )
        let commentsPanel =
            authorPlayer.descendants(matching: .any)["doutv.comments.panel"]
        XCTAssertTrue(authorPlayer.exists)
        press(.menu)
        XCTAssertTrue(commentsPanel.waitForNonExistence(timeout: 3))
        pause(0.6)
        XCTAssertTrue(authorPlayer.exists)

        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        press(.right)
        pause()
        XCTAssertTrue(
            waitUntilFocused(playerComments, timeout: 3)
        )
        let playerMore = authorPlayer.buttons["doutv.action.more"]
        for _ in 0..<2 where !playerMore.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(playerMore, timeout: 3))
        press(.select)
        XCTAssertTrue(
            authorPlayer.descendants(matching: .any)[
                "doutv.playback.more.panel"
            ]
            .waitForExistence(timeout: 5)
        )
        let morePanel = authorPlayer.descendants(matching: .any)[
            "doutv.playback.more.panel"
        ]
        XCTAssertTrue(authorPlayer.exists)
        press(.menu)
        XCTAssertTrue(morePanel.waitForNonExistence(timeout: 3))
        pause(0.6)
        XCTAssertTrue(authorPlayer.exists)

        // Closing More restores the video surface before exiting the player.
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        for _ in 0..<2 where authorPlayer.exists {
            press(.menu)
            pause(0.8)
        }
        XCTAssertFalse(authorPlayer.exists)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            waitUntilAnyFocused(
                app.buttons
                    .matching(identifier: "doutv.author.work")
                    .allElementsBoundByIndex,
                timeout: 3
            )
        )
        let focusedWorks = app.buttons
            .matching(identifier: "doutv.author.work")
            .allElementsBoundByIndex
            .filter(\.hasFocus)
        XCTAssertEqual(focusedWorks.count, 1)
        let authorReturnState = app.descendants(matching: .any)[
            "doutv.author.return.state"
        ]
        XCTAssertTrue(
            focusedWorks[0].label.contains(selectedWorkDescription),
            "focus=\(focusedWorks[0].label), expected=\(selectedWorkDescription), " +
                "state=\(authorReturnState.value as? String ?? "nil")"
        )
        XCTAssertTrue(
            (authorReturnState.value as? String ?? "")
                .contains("cacheRecent:none")
        )
        XCTAssertTrue(
            (detachedRouteState.value as? String)?
                .contains("scope:section") == true
        )
        XCTAssertEqual(app.state, .runningForeground)
        attach("author-work-return")

        press(.menu)
        pause(0.8)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.panel"].exists
        )
        XCTAssertTrue(
            app.buttons["doutv.playback"].waitForExistence(timeout: 3)
        )
        XCTAssertEqual(app.state, .runningForeground)
        press(.select)
        pause(0.5)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.progress"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertFalse(app.buttons["doutv.navigation.open"].exists)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.navigation.indicator"]
                .exists
        )
        attach("author-work-home")
    }

    @MainActor
    func testLongHorizontalPressOnVideoDoesNotSeek() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        let originalValue = playback.value as? String

        hold(.right, for: 0.9)
        pause(0.15)

        XCTAssertEqual(playback.value as? String, originalValue)
        XCTAssertFalse(playback.hasFocus)
        XCTAssertTrue(
            app.buttons["doutv.action.author"].hasFocus
                || app.buttons["doutv.action.like"].hasFocus
                || app.buttons["doutv.action.collect"].hasFocus
                || app.buttons["doutv.action.comments"].hasFocus
                || app.buttons["doutv.action.more"].hasFocus
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.seek.feedback"].exists
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.progress"].exists
        )
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testRepeatedHorizontalPressUpdatesTargetImmediately() {
        enterVideo()
        press(.select)
        pause()
        XCTAssertTrue(
            waitUntilFocused(
                app.descendants(matching: .any)["doutv.progress"],
                timeout: 3
            )
        )
        let currentTime = app.staticTexts[
            "doutv.progress.current-time"
        ]
        let beforeRepeatedPresses = currentTime.label
        press(.right)
        press(.right)
        pause(0.4)

        let feedback = app.descendants(matching: .any)["doutv.seek.feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 2))
        XCTAssertTrue(feedback.label.contains("快进 5 秒"), feedback.label)
        XCTAssertEqual(
            durationSeconds(currentTime.label)
                - durationSeconds(beforeRepeatedPresses),
            10,
            accuracy: 1,
            "Two independent Right presses must advance exactly two steps"
        )
        XCTAssertTrue(app.descendants(matching: .any)["doutv.progress"].hasFocus)
    }

    @MainActor
    func testMenuSectionRoundTripResumesTheSameShortAtItsStoredTime() {
        enterVideo()
        let playback = app.buttons["doutv.playback"]
        let title = app.staticTexts["doutv.title"]
        let recoveryState = app.descendants(matching: .any)[
            "doutv.feed.scope.state"
        ]
        let originalTitle = title.label

        press(.select)
        let progress = app.descendants(matching: .any)["doutv.progress"]
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        let currentTime = app.staticTexts[
            "doutv.progress.current-time"
        ]
        press(.right)
        press(.right)
        pause(0.4)
        let storedTime = currentTime.label
        XCTAssertNotEqual(storedTime, "00:00")

        press(.menu)
        XCTAssertTrue(progress.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        openSidebar()

        let search = app.buttons["doutv.navigation.搜索"]
        for _ in 0..<4 where !search.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(search, timeout: 3))
        press(.select)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.search.page.surface"]
                .waitForExistence(timeout: 5)
        )

        selectLiveSidebarItem("doutv.navigation.推荐")
        XCTAssertTrue(playback.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 4))
        XCTAssertEqual(title.label, originalTitle)
        XCTAssertTrue(
            (playback.value as? String ?? "").contains("已暂停"),
            playback.value as? String ?? ""
        )
        XCTAssertTrue(
            (recoveryState.value as? String ?? "")
                .contains("item:demo-city")
        )

        press(.select)
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        XCTAssertEqual(currentTime.label, storedTime)
    }

    @MainActor
    func testProgressHoldScrubsWithoutLeavingTimeline() {
        enterVideo()
        press(.select)
        pause()
        let progress = app.descendants(matching: .any)["doutv.progress"]
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        let playback = app.buttons["doutv.playback"]
        let title = app.staticTexts["doutv.title"]
        let originalPlaybackValue = playback.value as? String
        let originalTitle = title.label
        let currentTime = app.staticTexts[
            "doutv.progress.current-time"
        ]
        let originalTime = currentTime.label

        hold(.right, for: 0.9)
        pause()

        let feedback = app.descendants(matching: .any)[
            "doutv.seek.feedback"
        ]
        XCTAssertTrue(feedback.waitForExistence(timeout: 2))
        XCTAssertTrue(feedback.label.contains("快进"), feedback.label)
        XCTAssertTrue(waitUntilFocused(progress, timeout: 3))
        XCTAssertEqual(playback.value as? String, originalPlaybackValue)
        XCTAssertEqual(title.label, originalTitle)
        XCTAssertNotEqual(currentTime.label, originalTime)
    }

    @MainActor
    func testMessagesFriendStripOpensAuthorAndRestoresFriendFocus() {
        relaunchAuthenticated()
        enterVideo()
        openSidebar()

        let messages = app.buttons["doutv.navigation.消息"]
        for _ in 0..<8 where !messages.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(messages, timeout: 3))
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.messages.friends"]
                .waitForExistence(timeout: 5)
        )
        let friends = app.buttons.matching(
            identifier: "doutv.messages.friend"
        ).allElementsBoundByIndex
        XCTAssertFalse(friends.isEmpty)
        attach("messages-friend-strip")

        for _ in 0..<6
        where !friends.contains(where: { $0.exists && $0.hasFocus }) {
            press(.up)
            pause()
        }
        XCTAssertTrue(
            waitUntilAnyFocused(friends, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 5)
        )
        attach("messages-friend-author")

        press(.menu)
        pause(0.6)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.messages.page.content"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            waitUntilAnyFocused(friends, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testAuthenticatedProfileExposesNetworkLibraryAndUtilityPages() {
        relaunchAuthenticated()
        enterVideo()
        openSidebar()

        let profile = app.buttons["doutv.sidebar.profile"]
        for _ in 0..<3 where !profile.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profile, timeout: 3))
        press(.select)
        pause(0.6)

        XCTAssertTrue(
            app.staticTexts["profile.header.title"]
                .waitForExistence(timeout: 5)
        )
        let profilePage = app.descendants(matching: .any)[
            "doutv.profile.page.surface"
        ]
        XCTAssertTrue(profilePage.waitForExistence(timeout: 3))
        XCTAssertEqual(profilePage.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(profilePage.frame.minY, 60, accuracy: 2)
        XCTAssertEqual(
            profilePage.frame.maxX,
            app.frame.width - 60,
            accuracy: 2
        )
        XCTAssertEqual(
            profilePage.frame.maxY,
            app.frame.height - 60,
            accuracy: 2
        )
        XCTAssertEqual(
            app.staticTexts["profile.header.title"].label,
            "DouTV 测试账号"
        )
        XCTAssertFalse(app.buttons["profile.login"].exists)
        XCTAssertTrue(app.buttons["profile.following.open"].exists)
        XCTAssertTrue(app.buttons["profile.followers.open"].exists)
        XCTAssertTrue(app.buttons["profile.logout"].exists)
        let followingMetric = app.buttons["profile.following.open"]
        let followersMetric = app.buttons["profile.followers.open"]
        let likesMetric = app.descendants(matching: .any)["profile.metrics.likes"]
        XCTAssertTrue(likesMetric.exists)
        XCTAssertFalse(
            app.descendants(matching: .any)["profile.metrics.works"].exists,
            "The content-library Works tab is the only works entry"
        )
        XCTAssertLessThan(likesMetric.frame.maxX, followingMetric.frame.minX)
        XCTAssertLessThan(followingMetric.frame.maxX, followersMetric.frame.minX)
        XCTAssertGreaterThanOrEqual(
            followersMetric.frame.minX - followingMetric.frame.maxX,
            10
        )
        XCTAssertTrue(app.buttons["profile.library.tab.collections"].exists)
        XCTAssertTrue(app.buttons["profile.library.tab.watchLater"].exists)
        let postsTab = app.buttons["profile.library.tab.posts"]
        let privateTab = app.buttons["profile.library.tab.privatePosts"]
        let likesTab = app.buttons["profile.library.tab.likes"]
        XCTAssertTrue(postsTab.exists)
        XCTAssertTrue(privateTab.exists)
        XCTAssertTrue(likesTab.exists)
        XCTAssertTrue(
            waitUntilFocused(followingMetric, timeout: 3)
        )
        XCTAssertFalse(postsTab.hasFocus)
        let profileState = app.descendants(matching: .any)[
            "doutv.profile.page.state"
        ]
        XCTAssertTrue(
            (profileState.value as? String ?? "")
                .contains("libraryLoads:posts:0"),
            "Default Following focus must not request the first works page"
        )
        press(.down)
        pause()
        if !postsTab.hasFocus {
            for _ in 0..<4 where !postsTab.hasFocus {
                press(.left)
                pause()
            }
        }
        XCTAssertTrue(waitUntilFocused(postsTab, timeout: 3))
        XCTAssertTrue(
            app.buttons.matching(identifier: "profile.library.item.posts")
                .firstMatch
                .waitForExistence(timeout: 5)
        )
        pause()
        let cardTitles = app.staticTexts.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "profile.library.card.title.posts."
            )
        )
        XCTAssertGreaterThanOrEqual(cardTitles.count, 6)
        var firstRow: [XCUIElement] = []
        for _ in 0..<20 {
            firstRow = Array(
                cardTitles.allElementsBoundByIndex
                    .filter {
                        $0.frame.width > 0
                            && $0.frame.intersects(app.frame)
                    }
                    .sorted {
                        if abs($0.frame.minY - $1.frame.minY) > 2 {
                            return $0.frame.minY < $1.frame.minY
                        }
                        return $0.frame.minX < $1.frame.minX
                    }
                    .prefix(6)
            )
            if firstRow.count == 6,
               firstRow.allSatisfy({
                   $0.frame.minX >= profilePage.frame.minX + 12
                       && $0.frame.maxX <= profilePage.frame.maxX - 12
               }) {
                break
            }
            pause(0.05)
        }
        XCTAssertEqual(firstRow.count, 6)
        XCTAssertLessThanOrEqual(
            firstRow.map(\.frame.minY).max()! - firstRow.map(\.frame.minY).min()!,
            2
        )
        for card in firstRow {
            XCTAssertGreaterThanOrEqual(
                card.frame.minX,
                profilePage.frame.minX + 12,
                "frames=\(firstRow.map(\.frame)), profile=\(profilePage.frame)"
            )
            XCTAssertLessThanOrEqual(
                card.frame.maxX,
                profilePage.frame.maxX - 12
            )
        }
        attach("profile-library-six-columns")

        for _ in 0..<2 where !likesTab.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(likesTab, timeout: 3))
        press(.select)
        XCTAssertTrue(
            app.buttons.matching(identifier: "profile.library.item.likes")
                .firstMatch
                .waitForExistence(timeout: 5)
        )

        for _ in 0..<3 where !privateTab.hasFocus {
            press(.left)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(privateTab, timeout: 3))
        press(.select)
        XCTAssertTrue(
            app.buttons.matching(identifier: "profile.library.item.privatePosts")
                .firstMatch
                .waitForExistence(timeout: 5)
        )

        press(.menu)
        pause(0.6)
        let messages = app.buttons["doutv.navigation.消息"]
        XCTAssertTrue(messages.waitForExistence(timeout: 5))
        for _ in 0..<8 where !messages.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(messages, timeout: 3))
        press(.select)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.messages.page.content"]
                .waitForExistence(timeout: 5)
        )
        let messagesContent = app.descendants(matching: .any)[
            "doutv.messages.page.content"
        ]
        XCTAssertTrue(messagesContent.exists)
        XCTAssertFalse(app.buttons["doutv.messages.close"].exists)
        let allGroup = app.buttons["doutv.messages.group.700"]
        XCTAssertTrue(allGroup.exists)
        XCTAssertTrue(app.buttons["doutv.messages.mark-read"].exists)
        let commentsGroup = app.buttons["doutv.messages.group.2"]
        XCTAssertTrue(commentsGroup.exists)
        for _ in 0..<5 where !allGroup.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(
            waitUntilFocused(allGroup, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
        press(.right)
        pause()
        XCTAssertTrue(waitUntilFocused(commentsGroup, timeout: 3))
        press(.select)
        XCTAssertTrue(
            app.staticTexts["这个镜头在大屏上很好看"]
                .waitForExistence(timeout: 5)
        )
        attach("notices-panel")
        press(.menu)
        pause(0.5)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.sidebar.panel"]
                .waitForExistence(timeout: 3)
        )

        let profileNavigation = app.buttons["doutv.sidebar.profile"]
        for _ in 0..<8 where !profileNavigation.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profileNavigation, timeout: 3))
        press(.select)

        let collectionsTab = app.buttons["profile.library.tab.collections"]
        XCTAssertTrue(collectionsTab.waitForExistence(timeout: 5))
        press(.down)
        pause()
        for _ in 0..<3 where !collectionsTab.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(collectionsTab, timeout: 3))
        press(.select)

        XCTAssertTrue(app.buttons["profile.collections.open"].exists)

        let collections = app.buttons["profile.collections.open"]
        for _ in 0..<3 where !collections.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(collections, timeout: 3))
        press(.select)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.collections.page"]
                .waitForExistence(timeout: 5)
        )
        let collectionsPage = app.descendants(matching: .any)[
            "doutv.collections.page"
        ]
        XCTAssertEqual(collectionsPage.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(collectionsPage.frame.minY, 60, accuracy: 2)
        XCTAssertEqual(
            collectionsPage.frame.maxX,
            app.frame.width - 60,
            accuracy: 2
        )
        XCTAssertEqual(
            collectionsPage.frame.maxY,
            app.frame.height - 60,
            accuracy: 2
        )
        let back = app.descendants(matching: .any)[
            "doutv.collections.back"
        ]
        XCTAssertTrue(back.exists)
        XCTAssertEqual(back.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(back.frame.minY, 60, accuracy: 2)
        let collectionRouteState = app.descendants(matching: .any)[
            "doutv.route.focus.state"
        ]
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("active:route.collections.page") == true
        )
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("depth:1") == true
        )
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("scope:app") == true
        )
        XCTAssertFalse(app.buttons["doutv.collections.close"].exists)
        attach("collections-plain-page")

        let collectionTopic = app.buttons
            .matching(identifier: "doutv.collections.topic")
            .firstMatch
        XCTAssertTrue(collectionTopic.waitForExistence(timeout: 5))
        for _ in 0..<6 where !collectionTopic.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(collectionTopic, timeout: 3))
        press(.select)

        let collectionPlayer = app.descendants(matching: .any)[
            "doutv.collection.player"
        ]
        XCTAssertTrue(collectionPlayer.waitForExistence(timeout: 6))
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("active:route.collection.playback.page.") == true
        )
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("depth:2") == true
        )
        let collectionPlayerBack = app.descendants(matching: .any)[
            "doutv.collection.player.back"
        ]
        XCTAssertTrue(collectionPlayerBack.exists)

        press(.menu)
        pause(0.15)
        press(.menu)
        pause(0.15)
        XCTAssertTrue(collectionPlayer.waitForNonExistence(timeout: 2))
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.collections.page"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.collections.page"]
                .exists,
            "A duplicate Menu must not close the Collections page"
        )
        pause(0.35)
        XCTAssertTrue(waitUntilFocused(collectionTopic, timeout: 3))
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("active:route.collections.page") == true
        )
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("depth:1") == true
        )

        press(.menu)
        pause(0.5)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.collections.page"]
                .waitForNonExistence(timeout: 2)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertTrue(
            waitUntilFocused(collections, timeout: 3)
        )
        XCTAssertTrue(
            (collectionRouteState.value as? String)?
                .contains("scope:section") == true
        )
    }

    @MainActor
    func testProfileLibraryTabFocusClearanceAndPlaybackAvatarStability() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "profile"
        app.launch()

        XCTAssertTrue(
            app.staticTexts["profile.header.title"]
                .waitForExistence(timeout: 8)
        )
        let libraryTitle = app.staticTexts["profile.library.title"]
        let postsTab = app.buttons["profile.library.tab.posts"]
        let privateTab = app.buttons["profile.library.tab.privatePosts"]
        let likesTab = app.buttons["profile.library.tab.likes"]
        let collectionsTab = app.buttons["profile.library.tab.collections"]
        let historyTab = app.buttons["profile.library.tab.history"]
        let watchLaterTab = app.buttons["profile.library.tab.watchLater"]
        let postsShelfTitle = app.staticTexts[
            "profile.library.shelf.title.posts"
        ]
        XCTAssertTrue(libraryTitle.waitForExistence(timeout: 3))
        XCTAssertTrue(postsTab.waitForExistence(timeout: 3))
        XCTAssertTrue(postsShelfTitle.waitForExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["profile.following.open"],
                timeout: 3
            )
        )
        press(.down)
        pause()
        if !postsTab.hasFocus {
            for _ in 0..<4 where !postsTab.hasFocus {
                press(.left)
                pause()
            }
        }
        XCTAssertTrue(waitUntilFocused(postsTab, timeout: 3))
        let profilePage = app.descendants(matching: .any)[
            "doutv.profile.page.surface"
        ]
        let tabFrames = [
            postsTab,
            privateTab,
            likesTab,
            collectionsTab,
            historyTab,
            watchLaterTab
        ].map(\.frame)
        XCTAssertGreaterThanOrEqual(
            postsTab.frame.minX,
            profilePage.frame.minX + 12
        )
        XCTAssertLessThanOrEqual(
            watchLaterTab.frame.maxX,
            profilePage.frame.maxX - 12
        )
        XCTAssertGreaterThan(
            privateTab.frame.width,
            postsTab.frame.width
        )
        for index in 1..<tabFrames.count {
            XCTAssertGreaterThanOrEqual(
                tabFrames[index].minX - tabFrames[index - 1].maxX,
                12
            )
        }
        assertLibraryTabFocusClearance(
            postsTab,
            below: libraryTitle,
            above: postsShelfTitle
        )
        attach("profile-library-tab-focus-clearance")

        for _ in 0..<2 where !likesTab.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(likesTab, timeout: 3))
        XCTAssertEqual(postsTab.frame.width, tabFrames[0].width, accuracy: 1)
        XCTAssertEqual(
            privateTab.frame.width,
            tabFrames[1].width,
            accuracy: 1
        )
        let likesShelfTitle = app.staticTexts[
            "profile.library.shelf.title.likes"
        ]
        XCTAssertTrue(likesShelfTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(likesTab.value as? String, "已选择")
        assertLibraryTabFocusClearance(
            likesTab,
            below: libraryTitle,
            above: likesShelfTitle
        )
        attach("profile-library-likes-tab-focus")

        press(.menu)
        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"]
                .waitForExistence(timeout: 5)
        )
        selectLiveSidebarItem("doutv.navigation.推荐")
        enterVideo()

        let author = app.buttons["doutv.action.author"]
        press(.right)
        XCTAssertTrue(waitUntilFocused(author, timeout: 3))
        pause(0.3)
        let avatarRegion = author.frame.insetBy(dx: 6, dy: 6)
        let stablePixels = croppedPixelData(
            from: app.screenshot(),
            in: avatarRegion
        )
        XCTAssertNotNil(stablePixels)
        for _ in 0..<12 {
            pause(0.05)
            XCTAssertEqual(
                croppedPixelData(
                    from: app.screenshot(),
                    in: avatarRegion
                ),
                stablePixels
            )
        }
        attach("playback-author-avatar-stable")
    }

    @MainActor
    func testProfileLibraryOpensRootPlaybackAndRestoresSourceCard() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "profile"
        app.launch()

        let following = app.buttons["profile.following.open"]
        let postsTab = app.buttons["profile.library.tab.posts"]
        XCTAssertTrue(following.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(following, timeout: 5))
        let profilePageState = app.descendants(matching: .any)[
            "doutv.profile.page.state"
        ]
        XCTAssertTrue(profilePageState.waitForExistence(timeout: 3))
        XCTAssertTrue(
            (profilePageState.value as? String)?
                .contains("libraryLoads:posts:0,") == true,
            "Following default focus must not fetch the works page"
        )

        press(.down)
        pause()
        if !postsTab.hasFocus {
            for _ in 0..<4 where !postsTab.hasFocus {
                press(.left)
                pause()
            }
        }
        XCTAssertTrue(waitUntilFocused(postsTab, timeout: 3))

        let sourceItem = app.buttons
            .matching(identifier: "profile.library.item.posts")
            .firstMatch
        XCTAssertTrue(sourceItem.waitForExistence(timeout: 5))
        for _ in 0..<4 where !sourceItem.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(sourceItem, timeout: 3))
        let sourceFrame = sourceItem.frame
        let sourceLabel = sourceItem.label

        press(.select)
        let libraryPlayer = app.descendants(matching: .any)[
            "doutv.library.player"
        ]
        let playback = libraryPlayer.buttons["doutv.playback"].firstMatch
        XCTAssertTrue(libraryPlayer.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 5))
        XCTAssertTrue(
            libraryPlayer.descendants(matching: .any)[
                "doutv.library.player.back"
            ].exists
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.player"].exists
        )
        let coveredProfile = app.descendants(matching: .any)[
            "doutv.profile.page.surface"
        ]
        XCTAssertFalse(coveredProfile.isHittable)
        let routeState = app.descendants(matching: .any)[
            "doutv.route.focus.state"
        ]
        XCTAssertTrue(
            (routeState.value as? String)?
                .contains("active:route.library.playback.page.posts") == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("depth:1") == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("scope:app") == true
        )
        attach("profile-library-root-playback")

        press(.right)
        XCTAssertTrue(
            waitUntilFocused(
                libraryPlayer.buttons["doutv.action.author"],
                timeout: 3
            )
        )
        press(.select)
        let authorPanel = libraryPlayer.descendants(matching: .any)[
            "doutv.author.panel"
        ]
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 5))
        let authorWork = authorPanel.buttons
            .matching(identifier: "doutv.author.work")
            .firstMatch
        XCTAssertTrue(authorWork.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(authorWork, timeout: 5))
        press(.select)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        XCTAssertTrue(
            (routeState.value as? String)?
                .contains("active:route.author.playback.page.detached")
                == true
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("depth:2") == true
        )

        press(.menu)
        pause(0.6)
        XCTAssertTrue(authorPlayer.waitForNonExistence(timeout: 3))
        XCTAssertTrue(libraryPlayer.exists)
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 3))
        XCTAssertTrue(
            (routeState.value as? String)?
                .contains("active:route.library.playback.page.posts") == true
        )

        press(.menu)
        pause(0.3)
        XCTAssertTrue(authorPanel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        pause(0.4)
        press(.menu)
        pause(0.6)

        XCTAssertTrue(libraryPlayer.waitForNonExistence(timeout: 3))
        XCTAssertTrue(
            app.descendants(matching: .any)[
                "doutv.profile.page.surface"
            ].waitForExistence(timeout: 3)
        )
        let restoredItem = app.buttons
            .matching(identifier: "profile.library.item.posts")
            .firstMatch
        XCTAssertTrue(waitUntilFocused(restoredItem, timeout: 5))
        XCTAssertEqual(restoredItem.label, sourceLabel)
        XCTAssertEqual(
            restoredItem.frame.minX,
            sourceFrame.minX,
            accuracy: 2
        )
        XCTAssertEqual(
            restoredItem.frame.minY,
            sourceFrame.minY,
            accuracy: 2
        )
        XCTAssertTrue(
            (routeState.value as? String)?.contains("scope:section") == true
        )
        XCTAssertEqual(app.state, .runningForeground)
        attach("profile-library-source-restored")
    }

    @MainActor
    func testAuthenticatedProfileExposesLogoutConfirmation() {
        relaunchAuthenticated()
        enterVideo()
        openSidebar()

        let profile = app.buttons["doutv.sidebar.profile"]
        for _ in 0..<3 where !profile.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profile, timeout: 3))
        press(.select)
        pause(0.5)

        let logout = app.buttons["profile.logout"]
        XCTAssertTrue(logout.waitForExistence(timeout: 5))
        for _ in 0..<8 where !logout.hasFocus {
            press(.up)
            pause()
            if !logout.hasFocus {
                press(.right)
                pause()
            }
        }
        XCTAssertTrue(waitUntilFocused(logout, timeout: 3))
        press(.select)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        let alertTitle = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "退出抖音账号")
        ).firstMatch
        XCTAssertTrue(alertTitle.waitForExistence(timeout: 2))
        attach("profile-logout-confirmation")
    }

    @MainActor
    func testAuthenticatedSidebarShowsAccountAvatarAndNickname() {
        relaunchAuthenticated()
        enterVideo()
        openSidebar()

        let name = app.staticTexts["doutv.sidebar.profile.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.label, "DouTV 测试账号")
        let loadedAvatar = app.descendants(matching: .any)[
            "doutv.sidebar.profile.avatar.image"
        ]
        let initialAvatar = app.staticTexts[
            "doutv.sidebar.profile.avatar.initial"
        ]
        XCTAssertTrue(
            waitUntilAnyExisting(
                [loadedAvatar, initialAvatar],
                timeout: 5
            )
        )
        let avatar = loadedAvatar.exists ? loadedAvatar : initialAvatar
        XCTAssertEqual(name.frame.midY, avatar.frame.midY, accuracy: 2)
        XCTAssertEqual(
            app.buttons["doutv.sidebar.profile"].label,
            "DouTV 测试账号，已登录"
        )
        attach("sidebar-account")
    }

    @MainActor
    func testProfileFollowersPageClosesWithMenuBeforeNavigation() {
        relaunchAuthenticated()
        enterVideo()
        openSidebar()

        let profile = app.buttons["doutv.sidebar.profile"]
        for _ in 0..<3 where !profile.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profile, timeout: 3))
        press(.select)

        let followers = app.buttons["profile.followers.open"]
        XCTAssertTrue(followers.waitForExistence(timeout: 5))
        let focusRoute: [XCUIRemote.Button] = [
            .up, .right, .left, .up, .right, .left, .up
        ]
        for direction in focusRoute where !followers.hasFocus {
            press(direction)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(followers, timeout: 3))
        press(.select)

        let followPage = app.descendants(matching: .any)["doutv.follow.page"]
        XCTAssertTrue(followPage.waitForExistence(timeout: 5))
        XCTAssertEqual(followPage.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(followPage.frame.minY, 60, accuracy: 2)
        XCTAssertEqual(
            followPage.frame.maxX,
            app.frame.width - 60,
            accuracy: 2,
            "Following and follower lists must be independent full pages"
        )
        XCTAssertEqual(
            followPage.frame.maxY,
            app.frame.height - 60,
            accuracy: 2
        )
        let back = app.descendants(matching: .any)[
            "doutv.follow.back"
        ]
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        XCTAssertEqual(back.frame.minX, 60, accuracy: 2)
        XCTAssertEqual(back.frame.minY, 60, accuracy: 2)
        XCTAssertEqual(back.frame.width, 60, accuracy: 2)
        XCTAssertEqual(back.frame.height, 60, accuracy: 2)
        let followPageTitle = app.staticTexts["doutv.follow.title"]
        XCTAssertTrue(followPageTitle.waitForExistence(timeout: 3))
        XCTAssertEqual(followPageTitle.frame.minX, 156, accuracy: 2)
        XCTAssertTrue(followPageTitle.label.hasPrefix("粉丝（"))
        XCTAssertFalse(app.buttons["doutv.follow.tab.following"].exists)
        XCTAssertFalse(app.buttons["doutv.follow.tab.followers"].exists)
        XCTAssertTrue(
            app.buttons.matching(identifier: "doutv.follow.remove")
                .firstMatch
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            waitUntilAnyFocused(
                [
                    app.buttons.matching(identifier: "doutv.follow.user").firstMatch,
                    app.buttons["doutv.follow.retry"]
                ],
                timeout: 3
            )
        )
        let followRows = app.buttons.matching(
            identifier: "doutv.follow.user"
        )
        XCTAssertTrue(followRows.firstMatch.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(followRows.count, 2)
        attach("follow-page-flat-list-followers")
        let firstRelationRow = followRows.element(boundBy: 0)
        let secondRelationRow = followRows.element(boundBy: 1)
        XCTAssertLessThanOrEqual(
            abs(firstRelationRow.frame.minX - secondRelationRow.frame.minX),
            24,
            "Follow rows must remain left aligned in one list column"
        )
        XCTAssertGreaterThan(
            secondRelationRow.frame.minY,
            firstRelationRow.frame.minY
        )
        let followUser = app.buttons
            .matching(identifier: "doutv.follow.user")
            .firstMatch
        for _ in 0..<8 where !followUser.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(followUser, timeout: 3))

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(followPage.waitForNonExistence(timeout: 2))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertTrue(
            app.staticTexts["profile.header.title"].waitForExistence(timeout: 3)
        )
        XCTAssertTrue(waitUntilFocused(followers, timeout: 3))
    }

    @MainActor
    func testFollowLoadingOwnsFocusAndMenuClosesBeforeUsersLoad() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "profile"
        app.launchEnvironment["DOUTV_UI_RELATION_DELAY_MS"] = "5000"
        app.launch()

        openAuthenticatedFollowPage(
            rawValue: "followers",
            title: "粉丝"
        )
        let followPage = app.descendants(matching: .any)[
            "doutv.follow.page"
        ]
        let loading = app.descendants(matching: .any)[
            "doutv.follow.loading"
        ]
        XCTAssertTrue(loading.waitForExistence(timeout: 2))
        XCTAssertTrue(
            waitUntilFocused(loading, timeout: 2),
            "The loading relation page must own focus before users exist"
        )

        press(.menu)
        pause(0.35)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(followPage.waitForNonExistence(timeout: 2))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["profile.followers.open"],
                timeout: 3
            )
        )
    }

    @MainActor
    func testFollowPageUserOpensAuthorPlaybackWithPanelVisible() {
        assertFollowPageUserRevealsAuthorPlayback(
            rawValue: "following",
            title: "关注"
        )
    }

    @MainActor
    func testFollowerPageUserOpensAuthorPlaybackWithPanelVisible() {
        assertFollowPageUserRevealsAuthorPlayback(
            rawValue: "followers",
            title: "粉丝"
        )
    }

    @MainActor
    func testAuthorPlaybackWithoutWorksKeepsPanelAndRetryFocus() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "profile"
        app.launchEnvironment["DOUTV_UI_EMPTY_AUTHOR_WORKS"] = "1"
        app.launch()

        openAuthenticatedFollowPage(
            rawValue: "followers",
            title: "粉丝"
        )
        let user = app.buttons
            .matching(identifier: "doutv.follow.user")
            .firstMatch
        XCTAssertTrue(user.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(user, timeout: 3))
        press(.select)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        let authorPanel =
            authorPlayer.descendants(matching: .any)["doutv.author.panel"]
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 5))
        let retry = authorPanel.buttons["doutv.author.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        let focusState = authorPanel.descendants(matching: .any)[
            "doutv.author.focus.state"
        ]
        XCTAssertTrue(focusState.waitForExistence(timeout: 3))
        XCTAssertTrue(
            waitUntilFocused(retry, timeout: 5),
            "Logical author focus: " +
                "\(focusState.value as? String ?? "nil")"
        )
        XCTAssertEqual(focusState.value as? String, "retry")
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testDelayedAuthorWorksCannotFocusPoppedRoute() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "profile"
        app.launchEnvironment["DOUTV_UI_AUTHOR_WORKS_DELAY_MS"] = "5000"
        app.launch()

        openAuthenticatedFollowPage(
            rawValue: "following",
            title: "关注"
        )
        let followUser = app.buttons
            .matching(identifier: "doutv.follow.user")
            .firstMatch
        XCTAssertTrue(followUser.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(followUser, timeout: 3))
        let followUserFrame = followUser.frame
        press(.select)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 3))
        let authorPanel =
            authorPlayer.descendants(matching: .any)["doutv.author.panel"]
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 3))

        press(.menu)
        pause(0.15)
        press(.menu)
        pause(0.15)
        XCTAssertFalse(authorPanel.exists)
        XCTAssertTrue(
            authorPlayer.exists,
            "A duplicate Menu must not pop the author route; route=" +
                "\(app.descendants(matching: .any)["doutv.route.focus.state"].value as? String ?? "nil")"
        )
        pause(0.35)
        press(.menu)
        pause(0.5)
        XCTAssertFalse(authorPlayer.exists)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.follow.page"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(waitUntilFocused(followUser, timeout: 3))
        XCTAssertEqual(
            followUser.frame.minX,
            followUserFrame.minX,
            accuracy: 2
        )
        XCTAssertEqual(
            followUser.frame.minY,
            followUserFrame.minY,
            accuracy: 2
        )

        pause(5.5)

        XCTAssertFalse(authorPlayer.exists)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.panel"].exists
        )
        XCTAssertTrue(
            waitUntilFocused(followUser, timeout: 3)
        )
        let topLevelRouteState = app.descendants(matching: .any)[
            "doutv.route.focus.state"
        ]
        XCTAssertTrue(topLevelRouteState.waitForExistence(timeout: 3))
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains(
                    "active:route.following.page"
                ) == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains("depth:1") == true
        )
    }

    @MainActor
    func testEmptyFollowPageFocusesRetryAndClosesWithMenu() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_EMPTY_RELATIONS"] = "1"
        app.launch()

        enterVideo()
        openSidebar()

        let profile = app.buttons["doutv.sidebar.profile"]
        for _ in 0..<3 where !profile.hasFocus {
            press(.up)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(profile, timeout: 3))
        press(.select)

        let followers = app.buttons["profile.followers.open"]
        XCTAssertTrue(followers.waitForExistence(timeout: 5))
        let focusRoute: [XCUIRemote.Button] = [
            .up, .right, .left, .up, .right, .left, .up
        ]
        for direction in focusRoute where !followers.hasFocus {
            press(direction)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(followers, timeout: 3))
        press(.select)

        let followPage = app.descendants(matching: .any)["doutv.follow.page"]
        XCTAssertTrue(followPage.waitForExistence(timeout: 5))
        let retry = app.buttons["doutv.follow.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["还没有粉丝"].exists)
        XCTAssertTrue(waitUntilFocused(retry, timeout: 3))

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(followPage.waitForNonExistence(timeout: 2))
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.sidebar.panel"].exists
        )
        XCTAssertTrue(
            app.staticTexts["profile.header.title"].waitForExistence(timeout: 3)
        )
    }

    @MainActor
    private func press(_ button: XCUIRemote.Button) {
        XCUIRemote.shared.press(button)
    }

    @MainActor
    private func focusedButtonIdentifiers() -> String {
        let identifiers = app.buttons.allElementsBoundByIndex
            .filter(\.hasFocus)
            .map { element in
                let identifier = element.identifier
                return identifier.isEmpty ? element.label : identifier
            }
        return identifiers.isEmpty
            ? "none"
            : identifiers.joined(separator: ", ")
    }

    @MainActor
    private func hold(_ button: XCUIRemote.Button, for duration: TimeInterval) {
        XCUIRemote.shared.press(button, forDuration: duration)
    }

    @MainActor
    private func enterVideo() {
        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 8))
        let progress = app.descendants(matching: .any)["doutv.progress"]
        if progress.waitForExistence(timeout: 2) {
            press(.menu)
            pause(0.6)
        }
        XCTAssertTrue(
            waitUntilFocused(playback, timeout: 3),
            "Focused controls: \(focusedButtonIdentifiers())"
        )
    }

    @MainActor
    private func focusCommentsFromPlaybackControls() {
        restoreVideoFocusBeforeUsingActionRail()
        let more = app.buttons["doutv.action.more"]
        let comments = app.buttons["doutv.action.comments"]

        press(.right)
        pause()
        for _ in 0..<3 where !comments.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(comments, timeout: 3))
        XCTAssertTrue(more.exists)
    }

    @MainActor
    private func focusAuthorFromPlaybackControls() {
        restoreVideoFocusBeforeUsingActionRail()
        press(.right)
        pause()
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.action.author"], timeout: 3)
        )
    }

    @MainActor
    private func focusLikeFromPlaybackControls() {
        restoreVideoFocusBeforeUsingActionRail()
        press(.right)
        pause()
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.action.author"], timeout: 3)
        )
        press(.down)
        pause()
        XCTAssertTrue(
            waitUntilFocused(app.buttons["doutv.action.like"], timeout: 3)
        )
    }

    @MainActor
    private func restoreVideoFocusBeforeUsingActionRail() {
        let playback = app.buttons["doutv.playback"]
        let progress = app.descendants(matching: .any)["doutv.progress"]
        for _ in 0..<3 where playback.hasFocus == false || progress.exists {
            if progress.exists {
                press(.menu)
                pause(0.35)
                _ = progress.waitForNonExistence(timeout: 1)
            } else {
                pause(0.2)
            }
        }
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
        XCTAssertTrue(
            progress.waitForNonExistence(timeout: 2),
            "Menu must remove the progress layer before action-rail input"
        )
    }

    @MainActor
    private func openSearchForTest() {
        let field = app.descendants(matching: .any)["doutv.search.field"]
        if field.waitForExistence(timeout: 2) {
            XCTAssertTrue(waitUntilFocused(field, timeout: 3))
            return
        }

        enterVideo()
        openSidebar()
        for _ in 0..<2 {
            press(.down)
            pause()
        }
        press(.select)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(field, timeout: 3))
    }

    @MainActor
    private func relaunchAuthenticated() {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launch()
    }

    @MainActor
    private func assertFollowPageUserRevealsAuthorPlayback(
        rawValue: String,
        title: String
    ) {
        app.terminate()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launchEnvironment["DOUTV_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["DOUTV_UI_START_SECTION"] = "profile"
        app.launchEnvironment["DOUTV_UI_AUTHOR_WORKS_DELAY_MS"] = "800"
        app.launchEnvironment["DOUTV_UI_AUTHOR_PROFILE_ERROR"] = "1"
        app.launch()

        let topLevelRouteState = app.descendants(matching: .any)[
            "doutv.route.focus.state"
        ]
        XCTAssertTrue(topLevelRouteState.waitForExistence(timeout: 3))
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains("active:route.root.profile") == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains("scope:section") == true
        )
        let profilePageState = app.descendants(matching: .any)[
            "doutv.profile.page.state"
        ]
        XCTAssertTrue(profilePageState.waitForExistence(timeout: 3))
        let profilePageInstance = routeField(
            profilePageState.value as? String,
            "page"
        )
        XCTAssertNotEqual(profilePageInstance, nil)

        openAuthenticatedFollowPage(
            rawValue: rawValue,
            title: title
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains(
                    "active:route.\(rawValue).page"
                ) == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?.contains("depth:1") == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains("scope:app") == true
        )
        let followState = app.descendants(matching: .any)[
            "doutv.follow.state"
        ]
        XCTAssertTrue(followState.waitForExistence(timeout: 3))
        let followRows = app.buttons.matching(
            identifier: "doutv.follow.user"
        )
        XCTAssertTrue(followRows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(followRows.count, 3)
        let followUser = followRows.element(boundBy: 2)
        for _ in 0..<8 where !followUser.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(
            waitUntilFocused(followUser, timeout: 3),
            "The third relation row must receive focus before playback"
        )
        XCTAssertFalse(
            followRows.element(boundBy: 0).hasFocus,
            "The third row must not collapse back to the first row"
        )
        let focusedReturnFrame = followUser.frame
        let stateBeforePlayback = followState.value as? String
        XCTAssertTrue(
            stateBeforePlayback?.contains("focus:user.") == true
        )
        let followPageInstance = routeField(
            stateBeforePlayback,
            "instance"
        )
        XCTAssertNotEqual(followPageInstance, nil)
        press(.select)

        let authorPlayer = app.descendants(matching: .any)[
            "doutv.author.player"
        ]
        XCTAssertTrue(authorPlayer.waitForExistence(timeout: 5))
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains(
                    "active:route.author."
                ) == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?.contains("depth:2") == true
        )
        let authorPanel =
            authorPlayer.descendants(matching: .any)["doutv.author.panel"]
        XCTAssertTrue(authorPanel.waitForExistence(timeout: 5))
        XCTAssertFalse(
            authorPlayer.descendants(matching: .any)[
                "doutv.author.relation.nested.panel"
            ].exists
        )

        let initialPanelTargets = [
            authorPanel.buttons["doutv.author.follow"],
            authorPanel.buttons
                .matching(identifier: "doutv.author.work")
                .firstMatch,
            authorPanel.buttons["doutv.author.retry"]
        ]
        XCTAssertTrue(
            waitUntilAnyFocused(initialPanelTargets, timeout: 3),
            "Expected author panel focus, route state: " +
                "\(topLevelRouteState.value as? String ?? "nil")"
        )
        XCTAssertFalse(
            followUser.exists,
            "Covered follow row must leave the accessibility focus tree"
        )
        let coveredProfileMetric =
            app.buttons["profile.\(rawValue).open"]
        XCTAssertFalse(
            coveredProfileMetric.isHittable,
            "Covered profile metric must not receive input"
        )
        XCTAssertFalse(
            coveredProfileMetric.hasFocus,
            "Covered profile metric must not own focus"
        )

        let work = authorPanel.buttons
            .matching(identifier: "doutv.author.work")
            .firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilFocused(work, timeout: 5))
        XCTAssertTrue(accessibilityText(work).contains("正在播放"))

        press(.menu)
        pause(0.5)
        XCTAssertTrue(authorPlayer.exists)
        XCTAssertTrue(authorPanel.waitForNonExistence(timeout: 2))
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains(
                    "active:route.author."
                ) == true
        )
        let playback = authorPlayer.buttons["doutv.playback"].firstMatch
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))

        press(.menu)
        pause(0.6)
        XCTAssertFalse(authorPlayer.exists)
        let followPage = app.descendants(matching: .any)[
            "doutv.follow.page"
        ]
        XCTAssertTrue(followPage.waitForExistence(timeout: 3))
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains(
                    "active:route.\(rawValue).page"
                ) == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?.contains("depth:1") == true
        )
        XCTAssertEqual(
            app.descendants(matching: .any)["doutv.follow.state"]
                .value as? String,
            stateBeforePlayback
        )
        XCTAssertEqual(
            routeField(
                app.descendants(matching: .any)["doutv.follow.state"]
                    .value as? String,
                "instance"
            ),
            followPageInstance
        )
        XCTAssertTrue(waitUntilFocused(followUser, timeout: 3))
        XCTAssertEqual(
            followUser.frame.minX,
            focusedReturnFrame.minX,
            accuracy: 2
        )
        XCTAssertEqual(
            followUser.frame.minY,
            focusedReturnFrame.minY,
            accuracy: 2,
            "Returning from playback must preserve the third row and scroll position"
        )

        press(.menu)
        pause(0.5)
        XCTAssertTrue(
            waitUntilFocused(
                app.buttons["profile.\(rawValue).open"],
                timeout: 3
            )
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains("active:route.root.profile") == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?.contains("depth:1") == true
        )
        XCTAssertTrue(
            (topLevelRouteState.value as? String)?
                .contains("scope:section") == true
        )
        XCTAssertTrue(profilePageState.waitForExistence(timeout: 3))
        XCTAssertEqual(
            routeField(profilePageState.value as? String, "page"),
            profilePageInstance,
            "Returning from the root route must preserve the mounted Profile page"
        )
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    private func openAuthenticatedFollowPage(
        rawValue: String,
        title: String
    ) {
        XCTAssertTrue(
            app.staticTexts["profile.header.title"]
                .waitForExistence(timeout: 8)
        )
        let metric = app.buttons["profile.\(rawValue).open"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5))
        let route: [XCUIRemote.Button] = [
            .up, .up, .left, .right, .up, .left, .right
        ]
        for direction in route where !metric.hasFocus {
            press(direction)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(metric, timeout: 3))
        press(.select)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.follow.page"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.staticTexts["doutv.follow.title"]
                .label
                .hasPrefix(title)
        )
    }

    @MainActor
    private func openSidebar(expectedFocus: XCUIElement? = nil) {
        if app.buttons["doutv.action.author"].exists {
            press(.menu)
            pause(0.6)
        }
        if !app.buttons["doutv.navigation.搜索"].exists {
            press(.menu)
            pause(0.6)
        }
        XCTAssertTrue(
            app.buttons["doutv.navigation.搜索"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            waitUntilFocused(
                expectedFocus ?? app.buttons["doutv.navigation.推荐"],
                timeout: 3
            )
        )
    }

    @MainActor
    private func selectLiveSidebarItem(_ identifier: String) {
        let search = app.buttons["doutv.navigation.搜索"]
        if !search.waitForExistence(timeout: 2) {
            for _ in 0..<2 where !search.exists {
                press(.menu)
                pause(0.6)
            }
        }
        XCTAssertTrue(search.waitForExistence(timeout: 8))

        let target = app.buttons[identifier]
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        for _ in 0..<9 where !target.hasFocus {
            press(.down)
            pause()
        }
        if !target.hasFocus {
            for _ in 0..<9 where !target.hasFocus {
                press(.up)
                pause()
            }
        }
        XCTAssertTrue(waitUntilFocused(target, timeout: 3))
        press(.select)
        pause(0.8)
    }

    @MainActor
    private func waitUntilFocused(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasFocus == true"),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func waitUntilLabel(
        _ element: XCUIElement,
        _ label: String,
        timeout: TimeInterval
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", label),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func waitUntilValueContains(
        _ element: XCUIElement,
        _ text: String,
        timeout: TimeInterval
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "value CONTAINS[c] %@",
                text
            ),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func routeField(
        _ value: String?,
        _ key: String
    ) -> String? {
        guard let value else { return nil }
        let prefix = "\(key):"
        return value
            .split(separator: ",")
            .first(where: { $0.hasPrefix(prefix) })
            .map { String($0.dropFirst(prefix.count)) }
    }

    private func waitUntilAnyFocused(
        _ elements: [XCUIElement],
        timeout: TimeInterval
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                elements.contains { $0.exists && $0.hasFocus }
            },
            object: nil
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func assertLibraryTabFocusClearance(
        _ tab: XCUIElement,
        below previousContent: XCUIElement,
        above nextContent: XCUIElement
    ) {
        XCTAssertGreaterThanOrEqual(
            tab.frame.minY - previousContent.frame.maxY,
            10
        )
        XCTAssertGreaterThanOrEqual(
            nextContent.frame.minY - tab.frame.maxY,
            10
        )
    }

    private func waitUntilAnyExisting(
        _ elements: [XCUIElement],
        timeout: TimeInterval
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                elements.contains { $0.exists }
            },
            object: nil
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func accessibilityText(_ element: XCUIElement) -> String {
        "\(element.label) \(element.value as? String ?? "")"
    }

    private func pause(_ duration: TimeInterval = 0.25) {
        Thread.sleep(forTimeInterval: duration)
    }

    private func durationSeconds(_ label: String) -> Double {
        let parts = label.split(separator: ":").compactMap {
            Double($0)
        }
        guard parts.count >= 2, parts.count <= 3 else { return 0 }
        return parts.reduce(0) { partial, component in
            partial * 60 + component
        }
    }

    private func croppedPixelData(
        from screenshot: XCUIScreenshot,
        in rect: CGRect
    ) -> Data? {
        let image = screenshot.image
        guard let source = image.cgImage else { return nil }
        let scaleX = CGFloat(source.width) / image.size.width
        let scaleY = CGFloat(source.height) / image.size.height
        let cropRect = CGRect(
            x: rect.minX * scaleX,
            y: rect.minY * scaleY,
            width: rect.width * scaleX,
            height: rect.height * scaleY
        ).integral
        guard let cropped = source.cropping(to: cropRect) else {
            return nil
        }
        let width = cropped.width
        let height = cropped.height
        var bytes = [UInt8](
            repeating: 0,
            count: width * height * 4
        )
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.draw(
            cropped,
            in: CGRect(x: 0, y: 0, width: width, height: height)
        )
        return Data(bytes)
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
