import XCTest

final class DouTVUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launch()
    }

    @MainActor
    func testDefaultFeedExposesSidebarContentAndActions() {
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["doutv.action.like"].exists)
        XCTAssertTrue(app.buttons["doutv.action.comments"].exists)
        XCTAssertTrue(app.buttons["doutv.action.collect"].exists)
        XCTAssertFalse(app.buttons["doutv.video.options"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["doutv.progress"].exists)
        XCTAssertTrue(app.buttons["doutv.navigation.open"].exists)
        XCTAssertFalse(app.buttons["doutv.channel.0"].exists)
        openSidebar()
        XCTAssertTrue(app.buttons["doutv.navigation.搜索"].exists)
        XCTAssertFalse(app.staticTexts["按 Menu 返回视频"].exists)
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
    func testMenuClosesSidebarBeforeLeavingApp() {
        enterVideo()
        press(.menu)
        pause(0.6)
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
    func testMenuOpensSidebarFromSearchWithoutLeavingApp() {
        enterVideo()
        openSidebar()
        for _ in 0..<2 {
            press(.down)
            pause()
        }
        press(.select)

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
        for _ in 0..<3 {
            press(.down)
            pause()
        }
        press(.select)
        pause()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.close"]
                .waitForExistence(timeout: 5)
        )
        let panel = app.descendants(matching: .any)["doutv.comments.panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 3))
        XCTAssertLessThanOrEqual(panel.frame.minY, 1)
        XCTAssertGreaterThanOrEqual(panel.frame.maxY, app.frame.height - 1)
        XCTAssertGreaterThanOrEqual(panel.frame.maxX, app.frame.width - 1)
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comments.compose"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comment"].firstMatch.exists)
        attach("comments-panel")
        press(.select)
        pause()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comment.input"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comment.send"].exists)
        press(.menu)
        pause(0.6)
        if app.descendants(matching: .any)["doutv.comment.close"].exists {
            press(.menu)
            pause(0.6)
        }

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.descendants(matching: .any)["doutv.comment.input"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comments.close"].exists)

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.close"]
                .waitForNonExistence(timeout: 1)
        )
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testSearchOpensNativeInputFlow() {
        enterVideo()
        openSidebar()
        for _ in 0..<2 {
            press(.down)
            pause()
        }
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.search.field"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.descendants(matching: .any)["doutv.search.submit"].exists)
        attach("search-panel")
    }

    @MainActor
    func testLoginShowsPhoneScannableQRCode() {
        enterVideo()
        press(.select)
        pause()
        press(.down)
        pause()
        press(.select)

        XCTAssertTrue(app.images["doutv.login.qr"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["doutv.login.close"].exists)
        attach("login-panel")

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.images["doutv.login.qr"].waitForNonExistence(timeout: 1))
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testPlaybackSettingsLiveInProfileSettings() {
        enterVideo()
        openSidebar()
        for _ in 0..<3 {
            press(.down)
            pause()
        }
        press(.select)
        pause(0.4)

        let settings = app.buttons["profile.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        for _ in 0..<8 where !settings.hasFocus {
            press(.down)
            pause()
        }
        XCTAssertTrue(settings.hasFocus)
        press(.select)

        XCTAssertTrue(app.buttons["doutv.seek.back"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["doutv.seek.forward"].exists)
        XCTAssertTrue(app.buttons["doutv.short.previous"].exists)
        XCTAssertTrue(app.buttons["doutv.short.next"].exists)
        XCTAssertTrue(app.buttons["doutv.mute"].exists)
        XCTAssertTrue(app.buttons["doutv.more.close"].exists)
        attach("more-panel")

        press(.menu)
        pause(0.6)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.buttons["doutv.more.close"].waitForNonExistence(timeout: 1))
        XCTAssertTrue(app.buttons["profile.settings"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testVerticalDirectionsSwitchVideos() {
        enterVideo()
        let title = app.staticTexts["doutv.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertTrue(title.label.contains("城市的夜色"))

        press(.down)
        pause()
        XCTAssertTrue(app.staticTexts["doutv.title"].label.contains("海岸线"))

        press(.up)
        pause()
        XCTAssertTrue(app.staticTexts["doutv.title"].label.contains("城市的夜色"))
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
    }

    @MainActor
    func testVerticalPagingStillWorksWhenControlsAreHidden() {
        enterVideo()
        XCTAssertTrue(app.staticTexts["doutv.title"].waitForNonExistence(timeout: 8))

        press(.down)
        pause()
        XCTAssertTrue(app.staticTexts["doutv.title"].label.contains("海岸线"))

        press(.up)
        pause()
        XCTAssertTrue(app.staticTexts["doutv.title"].label.contains("城市的夜色"))
    }

    @MainActor
    func testLiveBrowserPlayerAndContentFooterUseSeparateFocus() {
        enterVideo()
        press(.menu)
        pause(0.6)
        XCTAssertTrue(app.buttons["直播"].waitForExistence(timeout: 5))
        press(.down)
        pause()
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.browser.title"]
                .waitForExistence(timeout: 8)
        )
        let firstRoom = app.buttons["doutv.live.featured.live-fixture-1"]
        XCTAssertTrue(firstRoom.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(firstRoom, timeout: 5))
        attach("live-browser")

        press(.select)
        pause()
        let title = app.staticTexts["doutv.live.player.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertTrue(title.label.contains("海边的落日直播"))
        XCTAssertFalse(app.buttons["doutv.navigation.搜索"].exists)
        XCTAssertGreaterThan(app.buttons["doutv.live.player.surface"].frame.height, 900)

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
        press(.select)
        pause()
        XCTAssertTrue(title.label.contains("夜间城市漫步"))

        press(.down)
        pause()
        XCTAssertFalse(app.buttons["doutv.live.footer.room.live-fixture-2"].exists)
        attach("live-player-footer")

        press(.select)
        pause()
        let chat = app.buttons["doutv.live.chat.open"]
        XCTAssertTrue(chat.waitForExistence(timeout: 3))
        if !chat.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(chat, timeout: 3))
        press(.select)
        pause()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.live.chat.title"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(app.buttons["doutv.live.chat.compose"].exists)
        press(.menu)
        pause()
        XCTAssertTrue(app.buttons["doutv.live.player.surface"].hasFocus)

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
    }

    @MainActor
    func testHorizontalSeekKeepsCurrentVideo() {
        enterVideo()
        let title = app.staticTexts["doutv.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        let original = title.label

        press(.left)
        pause()
        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.seek.feedback"]
                .waitForExistence(timeout: 2)
        )
        XCTAssertEqual(title.label, original)
    }

    @MainActor
    func testVideoSelectOpensActionRailWithoutChangingPlayback() {
        enterVideo()
        let author = app.buttons["doutv.action.author"]

        press(.select)
        pause()

        XCTAssertTrue(author.hasFocus)
        XCTAssertTrue(app.buttons["doutv.action.like"].exists)
        XCTAssertTrue(app.buttons["doutv.action.comments"].exists)
        attach("video-action-rail")
    }

    @MainActor
    func testActionRailOwnsDirectionsAndReturnsToVideo() {
        enterVideo()
        let title = app.staticTexts["doutv.title"]
        let originalTitle = title.label
        press(.select)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.author"].hasFocus)

        press(.up)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.author"].hasFocus)

        press(.right)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.author"].hasFocus)

        press(.down)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.like"].hasFocus)
        XCTAssertEqual(title.label, originalTitle)

        press(.down)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.collect"].hasFocus)

        press(.down)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.comments"].hasFocus)

        press(.down)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.comments"].hasFocus)

        press(.right)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.comments"].hasFocus)

        press(.up)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.collect"].hasFocus)

        press(.up)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.like"].hasFocus)

        press(.up)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.author"].hasFocus)

        press(.left)
        pause()
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
        XCTAssertTrue(app.buttons["doutv.action.author"].waitForNonExistence(timeout: 2))

        press(.select)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.author"].hasFocus)
        press(.menu)
        pause()
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
        XCTAssertFalse(app.buttons["doutv.navigation.搜索"].exists)
    }

    @MainActor
    func testAuthorPanelUsesWorkGridAndMenuReturnsToVideo() {
        enterVideo()
        press(.select)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.author"].hasFocus)

        press(.select)
        pause()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertFalse(app.buttons["doutv.author.close"].exists)
        XCTAssertFalse(app.buttons["doutv.author.dismiss"].exists)
        XCTAssertTrue(
            app.staticTexts["doutv.author.signature"]
                .waitForExistence(timeout: 5)
        )
        let likes = app.descendants(matching: .any)["doutv.author.stat.likes"]
        let following = app.descendants(matching: .any)["doutv.author.stat.following"]
        XCTAssertTrue(likes.waitForExistence(timeout: 5))
        XCTAssertTrue(following.exists)
        XCTAssertGreaterThan(following.frame.minX - likes.frame.maxX, 4)
        let works = app.buttons.matching(identifier: "doutv.author.work")
        XCTAssertGreaterThanOrEqual(works.count, 4)
        XCTAssertTrue(works.firstMatch.waitForExistence(timeout: 5))
        attach("author-panel")
        if !works.allElementsBoundByIndex.contains(where: { $0.hasFocus }) {
            press(.down)
            pause()
        }
        XCTAssertTrue(
            works.allElementsBoundByIndex.contains(where: { $0.hasFocus })
        )

        press(.up)
        pause()
        XCTAssertTrue(
            app.buttons["doutv.author.follow"].hasFocus
                || works.allElementsBoundByIndex.contains(where: { $0.hasFocus })
        )
        XCTAssertFalse(app.buttons["doutv.playback"].hasFocus)
        let first = works.element(boundBy: 0)
        let second = works.element(boundBy: 1)
        XCTAssertEqual(first.frame.midY, second.frame.midY, accuracy: 2)
        XCTAssertLessThan(first.frame.maxX, second.frame.minX)

        press(.menu)
        pause()

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.panel"].exists
        )
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
    }

    @MainActor
    func testAuthorWorkPlaysInlineAndMenuRestoresUnderlyingVideo() {
        enterVideo()
        let originalTitle = app.staticTexts["doutv.title"].label
        press(.select)
        pause()
        press(.select)
        pause()

        let works = app.buttons.matching(identifier: "doutv.author.work")
        XCTAssertGreaterThanOrEqual(works.count, 2)
        let work = works.element(boundBy: 1)
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        if !work.hasFocus {
            press(.right)
            pause()
        }
        XCTAssertTrue(waitUntilFocused(work, timeout: 5))
        press(.select)
        pause(0.8)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.author.panel"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.player"].exists
        )
        XCTAssertTrue(work.hasFocus)
        XCTAssertNotEqual(app.staticTexts["doutv.title"].label, originalTitle)
        XCTAssertTrue(work.label.contains("正在播放"))
        attach("author-work-inline")

        press(.menu)
        pause(0.8)

        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(
            app.descendants(matching: .any)["doutv.author.panel"].exists
        )
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
        XCTAssertEqual(app.staticTexts["doutv.title"].label, originalTitle)
    }

    @MainActor
    func testLongHorizontalPressDoesNotChangeFocusOrVideo() {
        enterVideo()
        let title = app.staticTexts["doutv.title"]
        let originalTitle = title.label

        hold(.right, for: 0.9)
        pause(0.15)

        XCTAssertEqual(title.label, originalTitle)
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
        let feedback = app.descendants(matching: .any)["doutv.seek.feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 2))
    }

    @MainActor
    private func press(_ button: XCUIRemote.Button) {
        XCUIRemote.shared.press(button)
    }

    @MainActor
    private func hold(_ button: XCUIRemote.Button, for duration: TimeInterval) {
        XCUIRemote.shared.press(button, forDuration: duration)
    }

    @MainActor
    private func enterVideo() {
        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.waitForExistence(timeout: 8))
        XCTAssertTrue(waitUntilFocused(playback, timeout: 3))
    }

    @MainActor
    private func openSidebar() {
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
                app.buttons["doutv.navigation.推荐"],
                timeout: 3
            )
        )
    }

    @MainActor
    private func waitUntilFocused(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasFocus == true"),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func pause(_ duration: TimeInterval = 0.25) {
        Thread.sleep(forTimeInterval: duration)
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
