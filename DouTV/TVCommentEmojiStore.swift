import DouTVCore
import SwiftUI
import UIKit

@MainActor
final class TVCommentEmojiStore: ObservableObject {
    static let shared = TVCommentEmojiStore()

    nonisolated static let maximumImageSide: CGFloat = 28
    private nonisolated static let unicodeFallbacks: [String: String] = [
        "[微笑]": "🙂",
        "[笑哭]": "😂",
        "[大笑]": "😆",
        "[呲牙]": "😁",
        "[捂脸]": "🤦",
        "[流泪]": "😢",
        "[大哭]": "😭",
        "[害羞]": "😊",
        "[得意]": "😎",
        "[调皮]": "😜",
        "[思考]": "🤔",
        "[疑问]": "❓",
        "[赞]": "👍",
        "[点赞]": "👍",
        "[强]": "👍",
        "[弱]": "👎",
        "[鼓掌]": "👏",
        "[比心]": "🫰",
        "[爱心]": "❤️",
        "[玫瑰]": "🌹",
        "[握手]": "🤝",
        "[加油]": "💪",
        "[ok]": "👌",
        "[OK]": "👌",
        "[再见]": "👋"
    ]

    @Published private(set) var catalog: [DouyinCommentEmoji] = []
    @Published private(set) var images: [String: UIImage] = [:]

    private struct ImageTaskEntry {
        let id: UUID
        let task: Task<UIImage?, Never>
    }

    private var imageTasks: [String: ImageTaskEntry] = [:]

    private init() {}

    var knownDisplayNames: Set<String> {
        Set(catalog.map(\.displayName))
    }

    func load(catalog newCatalog: [DouyinCommentEmoji]) async {
        var seen = Set<String>()
        catalog = newCatalog.filter {
            !$0.displayName.isEmpty && seen.insert($0.displayName).inserted
        }

        var pending: [(String, Task<UIImage?, Never>)] = []
        for emoji in catalog {
            guard
                let rawURL = emoji.url,
                let url = URL(string: rawURL),
                ["http", "https"].contains(url.scheme?.lowercased() ?? "")
            else {
                continue
            }
            if images[emoji.displayName] != nil { continue }
            pending.append((emoji.displayName, imageTask(for: url)))
        }

        for (displayName, task) in pending {
            guard let image = await task.value else { continue }
            images[displayName] = image
        }
    }

    func image(for displayName: String) -> UIImage? {
        images[displayName]
    }

    func richText(_ text: String) -> Text {
        let parsed = CommentEmojiParser.segments(
            in: text,
            knownDisplayNames: knownDisplayNames
        )
        return parsed.reduce(Text("")) { output, segment in
            switch segment {
            case .text(let value):
                return output + Text(value)
            case .emoji(let displayName):
                guard let image = images[displayName] else {
                    return output + Text(
                        Self.unicodeFallback(for: displayName)
                            ?? displayName
                    )
                }
                return output
                    + Text(Image(uiImage: image))
                    .baselineOffset(-2)
            }
        }
    }

    func inlineText(
        _ text: String,
        images: [String: UIImage]
    ) -> Text {
        let known = Set(images.keys)
        return CommentEmojiParser.segments(
            in: text,
            knownDisplayNames: known
        ).reduce(Text("")) { output, segment in
            switch segment {
            case .text(let value):
                return output + Text(value)
            case .emoji(let displayName):
                guard let image = images[displayName] else {
                    return output + Text(
                        Self.unicodeFallback(for: displayName)
                            ?? displayName
                    )
                }
                return output
                    + Text(Image(uiImage: image))
                    .baselineOffset(-2)
            }
        }
    }

    func spokenText(_ text: String) -> String {
        CommentEmojiParser.spokenText(
            text,
            knownDisplayNames: knownDisplayNames
        )
    }

    func accessibilityName(for displayName: String) -> String {
        CommentEmojiParser.spokenText(
            displayName,
            knownDisplayNames: knownDisplayNames
        )
    }

    nonisolated static func unicodeFallback(for displayName: String) -> String? {
        unicodeFallbacks[displayName]
    }

    private func imageTask(for url: URL) -> Task<UIImage?, Never> {
        let key = url.absoluteString
        if let existing = imageTasks[key] {
            return existing.task
        }
        let id = UUID()
        let task = Task<UIImage?, Never> {
            await Self.downloadScaledImage(from: url)
        }
        imageTasks[key] = ImageTaskEntry(id: id, task: task)
        Task { [weak self] in
            _ = await task.value
            guard self?.imageTasks[key]?.id == id else { return }
            self?.imageTasks.removeValue(forKey: key)
        }
        return task
    }

    private nonisolated static func downloadScaledImage(
        from url: URL
    ) async -> UIImage? {
        guard
            let (data, response) = try? await URLSession.shared.data(from: url),
            (response as? HTTPURLResponse).map({
                (200..<300).contains($0.statusCode)
            }) ?? true,
            let image = UIImage(data: data)
        else {
            return nil
        }
        return scaled(image)
    }

    nonisolated static func scaled(_ image: UIImage) -> UIImage? {
        let sourceSize = image.size
        guard sourceSize.width > 0, sourceSize.height > 0 else {
            return nil
        }
        let ratio = min(
            maximumImageSide / sourceSize.width,
            maximumImageSide / sourceSize.height
        )
        let pointSize = CGSize(
            width: max(1, sourceSize.width * ratio),
            height: max(1, sourceSize.height * ratio)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, image.scale)
        format.opaque = false
        return UIGraphicsImageRenderer(
            size: pointSize,
            format: format
        ).image { _ in
            image.draw(in: CGRect(origin: .zero, size: pointSize))
        }
    }
}

struct TVEmojiText: View {
    @ObservedObject private var store = TVCommentEmojiStore.shared
    let text: String

    var body: some View {
        store.richText(text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(store.spokenText(text))
    }
}

struct TVCommentEmojiStrip: View {
    @ObservedObject private var store = TVCommentEmojiStore.shared
    let emojis: [DouyinCommentEmoji]
    let isLoading: Bool
    let isDisabled: Bool
    let focusedEmoji: String?
    let onInsert: (DouyinCommentEmoji) -> Void
    let onFocus: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                if isLoading, emojis.isEmpty {
                    ProgressView().controlSize(.small)
                }
                ForEach(emojis.prefix(40)) { emoji in
                    TVCommentEmojiButton(
                        emoji: emoji,
                        image: store.image(for: emoji.displayName),
                        accessibilityName: store.accessibilityName(
                            for: emoji.displayName
                        ),
                        isDisabled: isDisabled,
                        isFocused: focusedEmoji == emoji.displayName,
                        onInsert: { onInsert(emoji) },
                        onFocus: { onFocus(emoji.displayName) }
                    )
                }
            }
            .padding(.horizontal, TVDesign.moduleSpacing)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .frame(height: 84)
        .focusSection()
    }
}

private struct TVCommentEmojiButton: View {
    let emoji: DouyinCommentEmoji
    let image: UIImage?
    let accessibilityName: String
    let isDisabled: Bool
    let isFocused: Bool
    let onInsert: () -> Void
    let onFocus: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: onInsert) {
            label
                .padding(.horizontal, 20)
                .frame(minWidth: 64, minHeight: 68)
        }
        .buttonStyle(TVComposerEmojiButtonStyle())
        .focused($focused)
        .onChange(of: focused) { _, focused in
            if focused {
                onFocus()
            }
        }
        .onAppear {
            if isFocused {
                focused = true
            }
        }
        .disabled(isDisabled)
        .accessibilityLabel("插入\(accessibilityName)")
        .accessibilityIdentifier("doutv.comment.emoji")
    }

    @ViewBuilder
    private var label: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(
                    maxWidth: TVCommentEmojiStore.maximumImageSide,
                    maxHeight: TVCommentEmojiStore.maximumImageSide
                )
        } else if let fallback = TVCommentEmojiStore.unicodeFallback(
            for: emoji.displayName
        ) {
            Text(fallback)
                .font(
                    .system(
                        size: TVCommentEmojiStore.maximumImageSide,
                        weight: .regular
                    )
                )
        } else {
            Text(emoji.displayName)
                .font(
                    .system(
                        size: TVDesign.secondarySize,
                        weight: .semibold
                    )
                )
        }
    }
}

private struct TVComposerEmojiButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                isFocused ? Color.white.opacity(0.24) : Color.white.opacity(0.1),
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
            .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
            .focusEffectDisabled()
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
