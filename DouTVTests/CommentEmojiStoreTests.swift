import XCTest
@testable import DouTV
import UIKit

final class CommentEmojiStoreTests: XCTestCase {
    func testEmojiImageScalingKeepsAspectRatioAt28PointMaximum() throws {
        let source = UIGraphicsImageRenderer(
            size: CGSize(width: 80, height: 40)
        ).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 80, height: 40))
        }
        let scaled = try XCTUnwrap(TVCommentEmojiStore.scaled(source))

        XCTAssertEqual(
            max(scaled.size.width, scaled.size.height),
            28,
            accuracy: 0.001
        )
        XCTAssertEqual(
            scaled.size.width / scaled.size.height,
            source.size.width / source.size.height,
            accuracy: 0.001
        )
    }

    func testCommonOfficialEmojiHaveLocalUnicodeFallbacks() {
        XCTAssertEqual(
            TVCommentEmojiStore.unicodeFallback(for: "[微笑]"),
            "🙂"
        )
        XCTAssertEqual(
            TVCommentEmojiStore.unicodeFallback(for: "[笑哭]"),
            "😂"
        )
        XCTAssertEqual(
            TVCommentEmojiStore.unicodeFallback(for: "[比心]"),
            "🫰"
        )
        XCTAssertNil(TVCommentEmojiStore.unicodeFallback(for: "[未知]"))
    }
}
