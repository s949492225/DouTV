import DouTVCore
import SwiftUI

struct TVAuthorPanel: View {
    let item: FeedItem
    let onClose: () -> Void
    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: AuthorPanelFocus?
    @Namespace private var panelFocusScope

    private enum AuthorPanelFocus: Hashable {
        case close
        case dismiss
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                profile
                currentWork
                stats
                Button("返回视频") {
                    onClose()
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .dismiss)
                .accessibilityIdentifier("doutv.author.dismiss")
            }
            .padding(TVDesign.panelHeaderInset)
        }
        .scrollIndicators(.hidden)
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.66))
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        }
        .focusSection()
        .focusScope(panelFocusScope)
        .defaultFocus($focused, .close)
        .task {
            try? await Task.sleep(for: .milliseconds(160))
            focused = .close
            resetFocus(in: panelFocusScope)
        }
        .onExitCommand(perform: onClose)
        .accessibilityIdentifier("doutv.author.panel")
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("作者详情")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text("当前作品的创作者")
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 58, height: 58)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Circle())))
            .focused($focused, equals: .close)
            .accessibilityLabel("关闭作者详情")
            .accessibilityIdentifier("doutv.author.close")
        }
    }

    private var profile: some View {
        HStack(alignment: .center, spacing: 24) {
            AsyncImage(url: item.author.avatar.flatMap(URL.init(string:))) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Circle()
                        .fill(.white.opacity(0.16))
                        .overlay {
                            Text(String(item.author.name.prefix(1)))
                                .font(.system(size: 46, weight: .bold, design: .rounded))
                        }
                }
            }
            .frame(width: 104, height: 104)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.white.opacity(0.7), lineWidth: 2)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("@\(item.author.name)")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text("来自当前短视频作品")
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer(minLength: 0)
        }
    }

    private var currentWork: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("当前作品")
                .font(.system(size: 31, weight: .semibold, design: .rounded))

            VStack(alignment: .leading, spacing: 14) {
                AsyncImage(url: item.coverURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), Color.black.opacity(0.42)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .overlay {
                            Image(systemName: "play.rectangle.fill")
                                .font(.system(size: 42, weight: .medium))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }
                }
                .frame(height: 170)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                Text(item.desc.isEmpty ? "作者作品" : item.desc)
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private var stats: some View {
        HStack(spacing: 12) {
            stat(
                title: FeedFormatting.compactCount(item.stats.digg),
                label: "点赞",
                symbol: "heart.fill"
            )
            stat(
                title: FeedFormatting.compactCount(item.stats.comment),
                label: "评论",
                symbol: "text.bubble.fill"
            )
            stat(
                title: FeedFormatting.compactCount(item.stats.collect),
                label: "收藏",
                symbol: "bookmark.fill"
            )
        }
    }

    private func stat(title: String, label: String, symbol: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(TVDesign.accent)
            Text(title)
                .font(.system(size: TVDesign.secondarySize, weight: .bold))
            Text(label)
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 96)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    }
}
