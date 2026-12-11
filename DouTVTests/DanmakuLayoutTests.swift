import DouTVCore
import XCTest
@testable import DouTV

final class DanmakuLayoutTests: XCTestCase {
    func testHighDensityUsesFive48PointLanesInsideUpperThird() {
        let items = (0..<80).map {
            DouyinDanmakuItem(
                id: "item-\($0)",
                text: "可读弹幕\($0)",
                offset: Double($0) / 12
            )
        }
        let placements = TVFeedDanmakuLayout.make(
            items: items,
            density: .high,
            size: CGSize(width: 1_920, height: 1_080),
            topInset: 60
        )

        XCTAssertFalse(placements.isEmpty)
        XCTAssertEqual(TVFeedDanmakuLayout.fontSize, 26)
        XCTAssertEqual(TVFeedDanmakuLayout.laneHeight, 48)
        XCTAssertTrue(placements.allSatisfy { (0..<5).contains($0.lane) })
        XCTAssertEqual(placements.map(\.lane).max(), 4)

        let region = TVFeedDanmakuLayout.region(
            height: 1_080,
            topInset: 60
        )
        XCTAssertEqual(region.top, 88, accuracy: 0.001)
        XCTAssertEqual(region.bottom, 360, accuracy: 0.001)
        for placement in placements {
            let centerY = region.top
                + CGFloat(placement.lane)
                    * TVFeedDanmakuLayout.laneHeight
                + TVFeedDanmakuLayout.laneHeight / 2
            XCTAssertGreaterThanOrEqual(centerY - 16, region.top)
            XCTAssertLessThanOrEqual(centerY + 16, region.bottom)
        }
    }

    func testSameLaneMaintainsSpacingAtLargerType() {
        let items = (0..<120).map {
            DouyinDanmakuItem(
                id: "spacing-\($0)",
                text: $0.isMultiple(of: 3)
                    ? "短弹幕\($0)"
                    : "这是一条更长的弹幕内容\($0)",
                offset: Double($0) / 10
            )
        }
        let screen = CGSize(width: 1_920, height: 1_080)
        let placements = TVFeedDanmakuLayout.make(
            items: items,
            density: .high,
            size: screen,
            topInset: 60
        )

        for lane in Set(placements.map(\.lane)) {
            let laneItems = placements
                .filter { $0.lane == lane }
                .sorted { $0.start < $1.start }
            for pair in zip(laneItems, laneItems.dropFirst()) {
                let previousX = screen.width
                    - CGFloat(pair.1.start - pair.0.start)
                        * pair.0.speed
                XCTAssertLessThanOrEqual(
                    previousX + pair.0.width
                        + TVFeedDanmakuLayout.gap,
                    screen.width
                )
            }
        }
    }

    func testShortScreenDynamicallyReducesLaneCount() {
        let items = (0..<40).map {
            DouyinDanmakuItem(
                id: "short-\($0)",
                text: "弹幕\($0)",
                offset: Double($0) / 8
            )
        }
        let placements = TVFeedDanmakuLayout.make(
            items: items,
            density: .high,
            size: CGSize(width: 1_280, height: 600),
            topInset: 60
        )

        XCTAssertFalse(placements.isEmpty)
        XCTAssertTrue(placements.allSatisfy { (0..<2).contains($0.lane) })
        XCTAssertLessThanOrEqual(placements.map(\.lane).max() ?? 0, 1)
    }

    func testTypographySettingsScaleLanesAndRespectUpperThird() {
        let items = (0..<80).map {
            DouyinDanmakuItem(
                id: "custom-\($0)",
                text: "可调弹幕样式\($0)",
                offset: Double($0) / 12
            )
        }
        let placements = TVFeedDanmakuLayout.make(
            items: items,
            density: .high,
            size: CGSize(width: 1_920, height: 1_080),
            topInset: 60,
            fontSize: .extraLarge,
            weight: .bold,
            topMargin: .lower
        )
        let region = TVFeedDanmakuLayout.region(
            height: 1_080,
            topInset: 60,
            topMargin: FeedDanmakuTopMargin.lower.points
        )
        let laneHeight = TVFeedDanmakuLayout.laneHeight(
            for: .extraLarge
        )

        XCTAssertFalse(placements.isEmpty)
        XCTAssertEqual(region.top, 132, accuracy: 0.001)
        XCTAssertEqual(region.bottom, 360, accuracy: 0.001)
        XCTAssertEqual(laneHeight, 56, accuracy: 0.001)
        XCTAssertEqual(FeedDanmakuFontSize.extraLarge.pointSize, 34)
        XCTAssertEqual(FeedDanmakuWeight.bold.title, "粗体")
        XCTAssertTrue(placements.allSatisfy { (0..<4).contains($0.lane) })
        for placement in placements {
            let centerY = region.top
                + CGFloat(placement.lane) * laneHeight
                + laneHeight / 2
            XCTAssertGreaterThanOrEqual(
                centerY - FeedDanmakuFontSize.extraLarge.pointSize / 2,
                region.top
            )
            XCTAssertLessThanOrEqual(
                centerY + FeedDanmakuFontSize.extraLarge.pointSize / 2,
                region.bottom
            )
        }
    }
}
