import DouTVCore
import SwiftUI

struct TVCommentsPanel: View {
    @ObservedObject var model: FeedViewModel
    let onClose: () -> Void
    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: CommentFocus?
    @State private var showComposer = false
    @State private var showLogin = false
    @State private var replyTarget: CommentItem?
    @Namespace private var panelFocusScope

    private enum CommentFocus: Hashable {
        case compose
        case reaction(String)
        case close
        case comment(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            quickReactions
            Divider().overlay(Color.white.opacity(0.12))
            content
        }
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.52))
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        }
        .focusSection()
        .focusScope(panelFocusScope)
        .onExitCommand(perform: onClose)
        .defaultFocus($focused, .compose)
        .task {
            await model.loadComments()
            try? await Task.sleep(for: .milliseconds(160))
            focused = .compose
            resetFocus(in: panelFocusScope)
        }
        .sheet(isPresented: $showComposer, onDismiss: {
            replyTarget = nil
        }) {
            TVCommentComposer(
                model: model,
                isPresented: $showComposer,
                replyTarget: replyTarget
            )
        }
        .sheet(isPresented: $showLogin, onDismiss: {
            Task { await model.reloadAfterLoginIfNeeded() }
        }) {
            TVLoginView(login: model.login)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("评论")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text("\(max(model.comments.count, model.current?.stats.comment ?? 0)) 条讨论")
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            Button {
                replyTarget = nil
                showComposer = true
            } label: {
                Label("写评论 · 可听写", systemImage: "keyboard")
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .padding(.horizontal, 22)
                    .frame(minHeight: 68)
                    .background(.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
            .focused($focused, equals: .compose)
            .accessibilityIdentifier("doutv.comments.compose")

            Button {
                onClose()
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
        .padding(.horizontal, 36)
        .padding(.vertical, 28)
    }

    private var quickReactions: some View {
        HStack(spacing: 14) {
            ForEach(["👍", "😂", "哈哈哈"], id: \.self) { reaction in
                Button {
                    sendQuickReaction(reaction)
                } label: {
                    Text(reaction)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 66)
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .reaction(reaction))
                .accessibilityLabel("快捷评论：\(reaction)")
                .accessibilityIdentifier("doutv.comments.reaction")
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 20)
    }

    private func sendQuickReaction(_ text: String) {
        guard model.isLoggedIn else {
            showLogin = true
            return
        }
        Task {
            _ = await model.publishComment(text)
        }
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
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
            }
            .foregroundStyle(TVDesign.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(model.comments) { comment in
                        Button {
                            replyTarget = comment
                            showComposer = true
                        } label: {
                            commentRow(comment)
                        }
                        .buttonStyle(CommentRowButtonStyle())
                        .focused($focused, equals: .comment(comment.id))
                        .accessibilityLabel("\(comment.name)的评论：\(comment.text)。选择以回复")
                        .accessibilityIdentifier("doutv.comment")
                    }
                }
                .padding(.horizontal, 28)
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
                        .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                        .foregroundStyle(TVDesign.secondaryText)
                    if let ip = comment.ip, !ip.isEmpty {
                        Text(ip)
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.42))
                    }
                }
                Text(comment.text)
                    .font(.system(size: TVDesign.bodySize, weight: .regular))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if comment.replies > 0 {
                    Text("\(comment.replies) 条回复")
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
            Spacer(minLength: 28)
            VStack(spacing: 4) {
                Image(systemName: "heart")
                    .font(.system(size: 22, weight: .medium))
                Text(FeedFormatting.compactCount(comment.digg))
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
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
