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
        XCTAssertFalse(app.buttons["doutv.channel.0"].exists)
        openSidebar()
        XCTAssertTrue(app.buttons["搜索"].exists)
    }

    @MainActor
    func testActiveFeedIsImmersiveFullScreen() {
        enterVideo()

        let playback = app.buttons["doutv.playback"]
        XCTAssertTrue(playback.hasFocus)
        XCTAssertTrue(app.buttons["doutv.video.position"].exists)
        XCTAssertLessThanOrEqual(app.collectionViews["Sidebar"].frame.width, 1)
        attach("immersive-feed")
    }

    @MainActor
    func testCommentsUseFocusableTVPanel() {
        let comments = app.buttons["doutv.action.comments"]
        XCTAssertTrue(comments.waitForExistence(timeout: 8))
        enterVideo()
        press(.select)
        pause()
        for _ in 0..<2 {
            press(.down)
            pause()
        }
        press(.select)
        pause()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.close"]
                .waitForExistence(timeout: 5)
        )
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
        press(.select)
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
        press(.select)

        XCTAssertTrue(app.images["doutv.login.qr"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["doutv.login.close"].exists)
        attach("login-panel")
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
        XCTAssertLessThanOrEqual(app.collectionViews["Sidebar"].frame.width, 1)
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
        press(.right)
        pause()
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
        let like = app.buttons["doutv.action.like"]

        press(.select)
        pause()

        XCTAssertTrue(like.hasFocus)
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
        XCTAssertTrue(app.buttons["doutv.action.like"].hasFocus)

        press(.down)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.collect"].hasFocus)
        XCTAssertEqual(title.label, originalTitle)

        press(.down)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.comments"].hasFocus)

        press(.up)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.collect"].hasFocus)

        press(.up)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.like"].hasFocus)

        press(.left)
        pause()
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
        XCTAssertTrue(app.buttons["doutv.action.like"].waitForNonExistence(timeout: 1))

        press(.select)
        pause()
        XCTAssertTrue(app.buttons["doutv.action.like"].hasFocus)
        press(.menu)
        pause()
        XCTAssertTrue(app.buttons["doutv.playback"].hasFocus)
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
        if feedback.exists {
            XCTAssertTrue(feedback.firstMatch.label.contains("×"))
        }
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
        let sidebar = app.collectionViews["Sidebar"]
        if sidebar.exists, sidebar.frame.width > 1 {
            press(.select)
            pause(0.35)
        }
        XCTAssertTrue(playback.hasFocus)
    }

    @MainActor
    private func openSidebar() {
        let sidebar = app.collectionViews["Sidebar"]
        if sidebar.frame.width <= 1 {
            press(.menu)
            pause(0.6)
        }
        if sidebar.frame.width <= 1 {
            press(.menu)
            pause(0.6)
        }
        XCTAssertTrue(app.buttons["搜索"].waitForExistence(timeout: 5))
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
