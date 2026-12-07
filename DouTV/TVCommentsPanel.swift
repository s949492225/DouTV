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
            Divider().overlay(Color.white.opacity(0.1))
            composerAndReactions
            Divider().overlay(Color.white.opacity(0.12))
            content
        }
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.52))
        .clipShape(TVDesign.sidePanelShape)
        .overlay {
            TVDesign.sidePanelShape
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
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                focused = .compose
                resetFocus(in: panelFocusScope)
            }
        }) {
            TVCommentComposer(
                model: model,
                isPresented: $showComposer,
                replyTarget: replyTarget
            )
        }
        .sheet(isPresented: $showLogin, onDismiss: {
            Task { await model.reloadAfterLoginIfNeeded() }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                focused = .compose
                resetFocus(in: panelFocusScope)
            }
        }) {
            TVLoginView(login: model.login)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.comments.panel")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("评论")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text("\(max(model.comments.count, model.current?.stats.comment ?? 0)) 条讨论")
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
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
        .padding(.horizontal, TVDesign.panelHeaderInset)
        .padding(.vertical, 24)
    }

    private var composerAndReactions: some View {
        VStack(spacing: TVDesign.controlSpacing) {
            Button {
                replyTarget = nil
                showComposer = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "keyboard")
                    Text("写评论")
                    Spacer()
                    Text("支持系统听写")
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                .padding(.horizontal, TVDesign.panelContentInset)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(TVPanelWideButtonStyle())
            .focused($focused, equals: .compose)
            .accessibilityIdentifier("doutv.comments.compose")

            HStack(spacing: TVDesign.controlSpacing) {
                ForEach(["👍", "😂", "哈哈哈"], id: \.self) { reaction in
                    Button {
                        sendQuickReaction(reaction)
                    } label: {
                        Text(reaction)
                            .font(.system(size: TVDesign.bodySize, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(.white.opacity(0.055), in: Capsule())
                    }
                    .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                    .focused($focused, equals: .reaction(reaction))
                    .accessibilityLabel("快捷评论：\(reaction)")
                    .accessibilityIdentifier("doutv.comments.reaction")
                }
            }
        }
        .padding(.horizontal, TVDesign.panelContentInset)
        .padding(.vertical, 18)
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
                LazyVStack(spacing: 10) {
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
                .padding(.horizontal, TVDesign.panelContentInset)
                .padding(.vertical, 18)
            }
            .clipped()
        }
    }

    private func commentRow(_ comment: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 14) {
            AsyncImage(url: comment.avatar.flatMap(URL.init(string:))) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Circle()
                        .fill(.white.opacity(0.14))
                        .overlay {
                            Text(String(comment.name.prefix(1)))
                                .font(.system(size: TVDesign.secondarySize, weight: .bold, design: .rounded))
                        }
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(comment.name)
                        .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                        .foregroundStyle(TVDesign.secondaryText)
                        .lineLimit(1)
                    if let replyToName = comment.replyToName, !replyToName.isEmpty {
                        Image(systemName: "arrowtriangle.right.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.4))
                        Text(replyToName)
                            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                            .foregroundStyle(TVDesign.secondaryText)
                            .lineLimit(1)
                    }
                    if let ip = comment.ip, !ip.isEmpty {
                        Text(ip)
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.42))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Label(
                        FeedFormatting.compactCount(comment.digg),
                        systemImage: "heart"
                    )
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                }
                Text(comment.text)
                    .font(.system(size: TVDesign.bodySize, weight: .regular))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if comment.replies > 0 {
                    Text("\(comment.replies) 条回复")
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
    }
}

private struct TVPanelWideButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVPanelWideButtonBody(configuration: configuration)
    }
}

private struct TVPanelWideButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .brightness(isFocused ? 0.05 : 0)
            .scaleEffect(isFocused ? 1.015 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.22) : .clear,
                radius: 10
            )
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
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
