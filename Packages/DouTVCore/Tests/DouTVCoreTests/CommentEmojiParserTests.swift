import XCTest
@testable import DouTVCore

final class CommentEmojiParserTests: XCTestCase {
    private let known: Set<String> = ["[微笑]", "[笑哭]", "[赞]"]

    func testMixedTextAndConsecutiveOfficialEmoji() {
        XCTAssertEqual(
            CommentEmojiParser.segments(
                in: "今天[微笑][笑哭]开心",
                knownDisplayNames: known
            ),
            [
                .text("今天"),
                .emoji(displayName: "[微笑]"),
                .emoji(displayName: "[笑哭]"),
                .text("开心")
            ]
        )
    }

    func testUnknownUnclosedLongAndUnicodeEmojiArePreserved() {
        let long = "[" + String(repeating: "长", count: 13) + "]"
        let input = "[不存在] abc [微笑 开心😄 \(long)"
        let output = CommentEmojiParser.segments(
            in: input,
            knownDisplayNames: known
        )

        XCTAssertEqual(output, [.text(input)])
    }

    func testWhitespaceNewlinesPunctuationAndSystemEmojiRemainIntact() {
        let input = "abc\n[微笑] 😄，Hello!"
        XCTAssertEqual(
            CommentEmojiParser.segments(
                in: input,
                knownDisplayNames: known
            ),
            [
                .text("abc\n"),
                .emoji(displayName: "[微笑]"),
                .text(" 😄，Hello!")
            ]
        )
    }

    func testBackspaceDeletesOneRecognizedTokenButKeepsUnknownText() {
        XCTAssertEqual(
            CommentEmojiParser.deletingTrailingEmojiToken(
                previous: "今天[微笑]",
                proposed: "今天[微笑",
                knownDisplayNames: known
            ),
            "今天"
        )
        XCTAssertNil(
            CommentEmojiParser.deletingTrailingEmojiToken(
                previous: "今天[未知]",
                proposed: "今天[未知",
                knownDisplayNames: known
            )
        )
        XCTAssertNil(
            CommentEmojiParser.deletingTrailingEmojiToken(
                previous: "今天[微笑]x",
                proposed: "今天[微笑]",
                knownDisplayNames: known
            )
        )
    }

    func testVoiceOverTextUsesReadableEmojiNamesWithoutURLs() {
        XCTAssertEqual(
            CommentEmojiParser.spokenText(
                "今天[微笑]开心😄",
                knownDisplayNames: known
            ),
            "今天微笑表情开心😄"
        )
    }
}
