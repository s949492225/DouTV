import DouTVCore
import SwiftUI

struct TVCommentComposerDialog: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject private var emojiStore = TVCommentEmojiStore.shared
    @Binding var isPresented: Bool
    let replyTarget: CommentItem?
    let threadRoot: CommentItem?
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var showLogin = false
    @State private var showPhoneContinuation = false
    @State private var menuGuardUntil: TimeInterval = 0
    @FocusState private var focused: ComposerFocus?

    private enum ComposerFocus: Hashable {
        case emoji(String)
        case phone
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
        TVDialogScaffold(width: 900) {
            VStack(alignment: .leading, spacing: 0) {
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
                .padding(.bottom, TVDesign.moduleSpacing)

                TVShadowTextInput(
                    text: $draft,
                    prompt: "写点什么…",
                    accessibilityIdentifier: "doutv.comment.input",
                    height: TVDesign.inputHeight,
                    multiline: true,
                    isExternallyFocused: focused == nil,
                    emojiImages: emojiStore.images,
                    emojiTokens: emojiStore.knownDisplayNames
                )
                    .overlay {
                        Color.clear
                            .allowsHitTesting(false)
                            .accessibilityElement(children: .ignore)
                            .accessibilityIdentifier(
                                "doutv.comment.input.surface"
                            )
                    }

                emojiStrip
                    .padding(.top, TVDesign.inputAdjacentContentSpacing)

                if let error = model.commentError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.accent)
                        .padding(.top, TVDesign.moduleSpacing)
                }

                HStack(spacing: 16) {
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

                    if phoneContinuationURL != nil {
                        Button {
                            showPhoneContinuation = true
                        } label: {
                            Label("在手机上继续", systemImage: "qrcode")
                        }
                        .buttonStyle(TVComposerCapsuleStyle())
                        .focused($focused, equals: .phone)
                        .accessibilityIdentifier("doutv.comment.phone")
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
                .padding(.top, TVDesign.moduleSpacing)
            }
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .topLeading
            )
        }
        .onExitCommand(perform: handleMenuExit)
        .task {
            await model.loadCommentEmojis()
            await emojiStore.load(catalog: model.commentEmojis)
        }
        .onChange(of: model.commentEmojis) { _, emojis in
            Task { await emojiStore.load(catalog: emojis) }
        }
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            model.endCover()
            menuGuardUntil =
                ProcessInfo.processInfo.systemUptime + 0.35
            Task { await model.reloadAfterLoginIfNeeded() }
        }) {
            TVLoginDialog(model: model, login: model.login)
        }
        .onChange(of: showLogin) { _, shown in
            if shown {
                model.beginCover()
            }
        }
        .fullScreenCover(
            isPresented: $showPhoneContinuation,
            onDismiss: {
                menuGuardUntil =
                    ProcessInfo.processInfo.systemUptime + 0.35
            }
        ) {
            if let phoneContinuationURL {
                TVPhoneContinuationDialog(
                    title: model.current?.desc ?? "继续评论",
                    url: phoneContinuationURL,
                    accessibilityPrefix: "doutv.comment.phone"
                )
            }
        }
    }

    private func handleMenuExit() {
        guard ProcessInfo.processInfo.systemUptime >= menuGuardUntil else {
            return
        }
        dismiss()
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

    private var phoneContinuationURL: URL? {
        guard let item = model.current else { return nil }
        return TVPhoneContinuationDestination.video(id: item.id)
    }

    private var emojiStrip: some View {
        TVCommentEmojiStrip(
            emojis: model.commentEmojis,
            isLoading: model.commentEmojisLoading,
            isDisabled: false,
            focusedEmoji: focusedEmojiName,
            onInsert: { emoji in
                draft += emoji.displayName
                focused = .emoji(emoji.displayName)
            },
            onFocus: { displayName in
                focused = .emoji(displayName)
            }
        )
    }

    private var focusedEmojiName: String? {
        if case .emoji(let displayName) = focused {
            return displayName
        }
        return nil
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
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
            .tvFocusGlow(isFocused: isFocused)
            .focusEffectDisabled()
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
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
            .tvFocusGlow(isFocused: isFocused)
            .focusEffectDisabled()
    }
}
