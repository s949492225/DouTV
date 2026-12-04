import XCTest

final class DouTVUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["DOUTV_UI_FIXTURE"] = "1"
        app.launch()
    }

    func testDefaultFeedExposesTVChannelsAndActions() {
        XCTAssertTrue(app.buttons["doutv.channel.0"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["doutv.channel.1"].exists)
        XCTAssertTrue(app.buttons["doutv.channel.2"].exists)
        XCTAssertTrue(app.buttons["doutv.playback"].exists)
        XCTAssertTrue(app.buttons["doutv.action.like"].exists)
        XCTAssertTrue(app.buttons["doutv.action.comments"].exists)
        XCTAssertTrue(app.buttons["doutv.action.collect"].exists)
        XCTAssertTrue(app.buttons["doutv.action.more"].exists)
    }

    @MainActor
    func testCommentsUseFocusableTVPanel() {
        let comments = app.buttons["doutv.action.comments"]
        XCTAssertTrue(comments.waitForExistence(timeout: 8))
        press(.right)
        pause()
        press(.down)
        pause()
        press(.select)
        pause()

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.comments.close"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comments.compose"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["doutv.comment"].firstMatch.exists)
        press(.left)
        pause()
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
    func testUnavailableChannelShowsClearReturnAction() {
        let following = app.buttons["doutv.channel.0"]
        XCTAssertTrue(following.waitForExistence(timeout: 8))
        press(.left)
        press(.left)
        press(.select)

        XCTAssertTrue(app.buttons["doutv.channel.back"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSearchOpensNativeInputFlow() {
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 8))
        press(.left)
        pause()
        press(.right)
        pause()
        press(.right)
        pause()
        press(.right)
        pause()
        press(.select)

        XCTAssertTrue(
            app.descendants(matching: .any)["doutv.search.field"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.descendants(matching: .any)["doutv.search.submit"].exists)
    }

    @MainActor
    func testLoginShowsPhoneScannableQRCode() {
        XCTAssertTrue(app.buttons["doutv.playback"].waitForExistence(timeout: 8))
        press(.left)
        pause()
        for _ in 0..<4 {
            press(.right)
            pause()
        }
        press(.select)

        XCTAssertTrue(app.images["doutv.login.qr"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["doutv.login.close"].exists)
    }

    @MainActor
    func testVerticalDirectionsSwitchVideos() {
        let title = app.staticTexts["doutv.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertTrue(title.label.contains("城市的夜色"))

        press(.down)
        pause()
        XCTAssertTrue(app.staticTexts["doutv.title"].label.contains("海岸线"))

        press(.up)
        pause()
        XCTAssertTrue(app.staticTexts["doutv.title"].label.contains("城市的夜色"))
    }

    @MainActor
    private func press(_ button: XCUIRemote.Button) {
        XCUIRemote.shared.press(button)
    }

    private func pause() {
        Thread.sleep(forTimeInterval: 0.2)
    }
}
