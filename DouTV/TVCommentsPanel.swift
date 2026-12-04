import DouTVCore
import SwiftUI

struct TVCommentsPanel: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: CommentFocus?
    @State private var showComposer = false

    private enum CommentFocus: Hashable {
        case close
        case comment(String)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Divider().overlay(Color.white.opacity(0.12))
                content
            }
        }
        .defaultFocus($focused, .close)
        .task {
            await model.loadComments()
        }
        .sheet(isPresented: $showComposer) {
            TVCommentComposer(model: model, isPresented: $showComposer)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("评论")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                Text("\(max(model.comments.count, model.current?.stats.comment ?? 0)) 条讨论")
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            Button {
                showComposer = true
            } label: {
                Label("写评论", systemImage: "square.and.pencil")
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 22)
                    .frame(height: 54)
                    .background(.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
            .accessibilityIdentifier("doutv.comments.compose")

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 58, height: 58)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Circle())))
            .focused($focused, equals: .close)
            .accessibilityLabel("关闭评论")
            .accessibilityIdentifier("doutv.comments.close")
        }
        .padding(.horizontal, 64)
        .padding(.vertical, 38)
    }

    @ViewBuilder
    private var content: some View {
        if model.commentsLoading, model.comments.isEmpty {
            ProgressView("正在加载评论")
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.comments.isEmpty {
            VStack(spacing: 18) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 48, weight: .light))
                Text("还没有评论")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(TVDesign.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(model.comments) { comment in
                        Button {
                            // tvOS comments are read-only in this first port; focusing the
                            // row provides a stable scroll target without pretending to reply.
                        } label: {
                            commentRow(comment)
                        }
                        .buttonStyle(CommentRowButtonStyle())
                        .focused($focused, equals: .comment(comment.id))
                        .accessibilityIdentifier("doutv.comment")
                    }
                }
                .padding(.horizontal, 64)
                .padding(.vertical, 26)
            }
        }
    }

    private func commentRow(_ comment: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 18) {
            AsyncImage(url: comment.avatar.flatMap(URL.init(string:))) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Circle()
                        .fill(.white.opacity(0.14))
                        .overlay {
                            Text(String(comment.name.prefix(1)))
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                        }
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 12) {
                    Text(comment.name)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(TVDesign.secondaryText)
                    if let ip = comment.ip, !ip.isEmpty {
                        Text(ip)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.42))
                    }
                }
                Text(comment.text)
                    .font(.system(size: 22, weight: .regular, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if comment.replies > 0 {
                    Text("\(comment.replies) 条回复")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
            Spacer(minLength: 28)
            VStack(spacing: 4) {
                Image(systemName: "heart")
                    .font(.system(size: 18, weight: .medium))
                Text(FeedFormatting.compactCount(comment.digg))
                    .font(.system(size: 14, weight: .medium, design: .rounded))
            }
            .foregroundStyle(TVDesign.secondaryText)
            .frame(width: 70)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
    }
}

private struct CommentRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CommentRowButtonBody(configuration: configuration)
    }
}

private struct CommentRowButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isFocused ? Color.white.opacity(0.12) : Color.white.opacity(0.035))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        isFocused ? Color.white.opacity(0.8) : Color.white.opacity(0.06),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.012 : 1)
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
