import DouTVCore
import SwiftUI

struct TVCommentComposer: View {
    @ObservedObject var model: FeedViewModel
    @Binding var isPresented: Bool
    let replyTarget: CommentItem?
    let threadRoot: CommentItem?
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var showLogin = false
    @FocusState private var focused: ComposerFocus?

    private enum ComposerFocus: Hashable {
        case draft
        case emoji(String)
        case send
        case login
    }

    init(
        model: FeedViewModel,
        isPresented: Binding<Bool>,
        replyTarget: CommentItem?,
        threadRoot: CommentItem? = nil
    ) {
        self.model = model
        self._isPresented = isPresented
        self.replyTarget = replyTarget
        self.threadRoot = threadRoot
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(composerTitle)
                            .font(.system(size: TVDesign.titleSize, weight: .bold))
                        if let current = model.current {
                            Text(current.desc)
                                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                                .foregroundStyle(TVDesign.secondaryText)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                }

                TextField("写点什么…", text: $draft, axis: .vertical)
                    .lineLimit(2...6)
                    .textFieldStyle(.plain)
                    .font(.system(size: TVDesign.bodySize, weight: .regular))
                    .padding(22)
                    .frame(minHeight: 120, alignment: .topLeading)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                    .focused($focused, equals: .draft)
                    .accessibilityIdentifier("doutv.comment.input")

                emojiStrip

                if let error = model.commentError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.accent)
                }

                HStack {
                    if model.isLoggedIn {
                        Text("将以已登录的抖音账号发表")
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    } else {
                        Button {
                            showLogin = true
                        } label: {
                            Label("登录后发表", systemImage: "person.crop.circle")
                        }
                        .buttonStyle(TVComposerCapsuleStyle())
                        .focused($focused, equals: .login)
                        .accessibilityIdentifier("doutv.comment.login")
                    }
                    Spacer()
                    Button {
                        Task {
                            if await model.publishComment(
                                draft,
                                replyTo: threadRoot?.id ?? replyTarget?.id,
                                replyToReplyID: threadRoot == nil
                                    ? nil
                                    : replyTarget?.id,
                                insertAsTopLevel: threadRoot == nil
                                    && replyTarget == nil
                            ) {
                                isPresented = false
                                dismiss()
                            }
                        }
                    } label: {
                        if model.commentsPosting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("发表", systemImage: "paperplane.fill")
                        }
                    }
                    .buttonStyle(TVComposerPrimaryStyle())
                    .focused($focused, equals: .send)
                    .disabled(
                        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || model.commentsPosting
                            || !model.isLoggedIn
                    )
                    .accessibilityIdentifier("doutv.comment.send")
                }
            }
            .padding(TVDesign.dialogContentInset)
            .frame(width: 900)
            .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
        }
        .defaultFocus($focused, .draft)
        .onExitCommand {
            dismiss()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            focused = .draft
        }
        .task {
            await model.loadCommentEmojis()
        }
        .sheet(isPresented: $showLogin, onDismiss: {
            Task { await model.reloadAfterLoginIfNeeded() }
        }) {
            TVLoginView(model: model, login: model.login)
        }
    }

    private var composerTitle: String {
        if let replyTarget {
            return "回复 @\(replyTarget.name)"
        }
        if let threadRoot {
            return "回复 @\(threadRoot.name)"
        }
        return "发表评论"
    }

    private var emojiStrip: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                if model.commentEmojisLoading, model.commentEmojis.isEmpty {
                    ProgressView().controlSize(.small)
                }
                ForEach(model.commentEmojis.prefix(40)) { emoji in
                    Button {
                        draft += emoji.displayName
                    } label: {
                        Text(emoji.displayName)
                            .font(.system(size: TVDesign.bodySize, weight: .semibold))
                            .padding(.horizontal, 20)
                            .frame(minHeight: 68)
                    }
                    .buttonStyle(TVComposerCapsuleStyle())
                    .focused($focused, equals: .emoji(emoji.displayName))
                    .accessibilityLabel("插入表情 \(emoji.displayName)")
                    .accessibilityIdentifier("doutv.comment.emoji")
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .focusSection()
    }
}

private struct TVComposerCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVComposerCapsuleBody(configuration: configuration)
    }
}

private struct TVComposerCapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .padding(.horizontal, 24)
            .frame(height: 68)
            .background(
                isFocused ? Color.white.opacity(0.24) : Color.white.opacity(0.1),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
    }
}

private struct TVComposerPrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVComposerPrimaryBody(configuration: configuration)
    }
}

private struct TVComposerPrimaryBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .frame(height: 72)
            .background(
                isFocused ? TVDesign.accent : Color.white.opacity(0.12),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
    }
}
