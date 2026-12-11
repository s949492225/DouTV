import Foundation

public enum CommentEmojiSegment: Equatable, Sendable {
    case text(String)
    case emoji(displayName: String)
}

public enum CommentEmojiParser {
    public static let maximumTokenLength = 14

    public static func segments(
        in text: String,
        knownDisplayNames: Set<String>
    ) -> [CommentEmojiSegment] {
        var result: [CommentEmojiSegment] = []
        var textBuffer = ""
        var index = text.startIndex

        func flushText() {
            guard !textBuffer.isEmpty else { return }
            result.append(.text(textBuffer))
            textBuffer = ""
        }

        while index < text.endIndex {
            if text[index] == "[",
               let close = text[index...].firstIndex(of: "]") {
                let token = String(text[index...close])
                if token.count <= maximumTokenLength,
                   knownDisplayNames.contains(token) {
                    flushText()
                    result.append(.emoji(displayName: token))
                    index = text.index(after: close)
                    continue
                }
            }

            textBuffer.append(text[index])
            index = text.index(after: index)
        }

        flushText()
        return result
    }

    public static func deletingTrailingEmojiToken(
        previous: String,
        proposed: String,
        knownDisplayNames: Set<String>
    ) -> String? {
        guard
            previous.count == proposed.count + 1,
            previous.hasPrefix(proposed),
            previous.last == "]",
            let open = previous.lastIndex(of: "["),
            let close = previous.lastIndex(of: "]"),
            open < close
        else {
            return nil
        }

        let token = String(previous[open...close])
        guard token.count <= maximumTokenLength,
              knownDisplayNames.contains(token) else {
            return nil
        }
        return String(previous[..<open])
    }

    public static func spokenText(
        _ text: String,
        knownDisplayNames: Set<String>
    ) -> String {
        segments(in: text, knownDisplayNames: knownDisplayNames)
            .map { segment in
                switch segment {
                case .text(let value):
                    return value
                case .emoji(let displayName):
                    let name = displayName.dropFirst().dropLast()
                    return "\(name)表情"
                }
            }
            .joined()
    }
}
