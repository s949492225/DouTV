import DouTVCore
import SwiftUI

struct TVCommentsPanel: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject private var emojiStore = TVCommentEmojiStore.shared
    let onClose: () -> Void
    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: CommentFocus?
    @State private var showCommentComposerDialog = false
    @State private var showDanmakuComposerDialog = false
    @State private var showLogin = false
    @State private var replyTarget: CommentItem?
    @State private var replyThread: CommentItem?
    @State private var replyThreadItems: [CommentItem] = []
    @State private var replyThreadCursor = 0
    @State private var replyThreadHasMore = false
    @State private var replyThreadLoading = false
    @State private var replyThreadError: String?
    @State private var selectedTab: PanelTab = .comments
    @State private var deleteTarget: CommentItem?
    @State private var menuGuardUntil: TimeInterval = 0
    @State private var preferredRestoreFocus: CommentFocus?
    @State private var replyThreadFocusTask: Task<Void, Never>?
    @Namespace private var panelFocusScope

    private enum CommentFocus: Hashable {
        case tab(PanelTab)
        case compose
        case danmakuCompose
        case reaction(String)
        case replies(String)
        case comment(String)
        case like(String)
        case delete(String)
        case translate(String)
        case reply(String)
        case replyRoot
        case replyRetry
        case commentsRetry
        case danmaku(String)
    }

    private enum PanelTab: String, CaseIterable, Identifiable {
        case comments = "评论"
        case danmaku = "弹幕"

        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.1))
            if let replyThread {
                replyThreadDetail(replyThread)
            } else {
                tabSelector
                Divider().overlay(Color.white.opacity(0.1))
                composerAndReactions
                Divider().overlay(Color.white.opacity(0.12))
                content
            }
        }
        .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: false)
        .focusSection()
        .focusScope(panelFocusScope)
        .onExitCommand(perform: handleExit)
        .defaultFocus($focused, .compose)
        .task {
            Task { await loadCommentEmojiCatalog() }
            await model.loadComments()
            try? await Task.sleep(for: .milliseconds(160))
            if focused == nil {
                focused = .compose
                resetFocus(in: panelFocusScope)
            }
        }
        .onDisappear {
            replyThreadFocusTask?.cancel()
            replyThreadFocusTask = nil
        }
        .onAppear {
            focused = .compose
            resetFocus(in: panelFocusScope)
        }
        .onChange(of: selectedTab) { _, tab in
            if tab == .danmaku {
                Task { await model.loadDanmaku() }
            }
        }
        .onChange(of: model.commentEmojis) { _, emojis in
            Task { await emojiStore.load(catalog: emojis) }
        }
        .onChange(of: model.commentLoadError) { _, error in
            guard error != nil, selectedTab == .comments else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                guard model.commentLoadError != nil else { return }
                focused = .commentsRetry
                resetFocus(in: panelFocusScope)
            }
        }
        .alert(
            "删除这条评论？",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { presented in
                    if !presented {
                        deleteTarget = nil
                    }
                }
            )
        ) {
            Button("删除", role: .destructive) {
                guard let target = deleteTarget else { return }
                deleteTarget = nil
                Task {
                    if await model.deleteComment(target) {
                        if replyThread?.id == target.id {
                            closeReplyThread()
                        } else {
                            replyThreadItems.removeAll {
                                $0.id == target.id
                            }
                        }
                    }
                }
            }
            Button("取消", role: .cancel) {
                deleteTarget = nil
            }
        } message: {
            Text("删除后无法恢复。")
        }
        .fullScreenCover(isPresented: $showCommentComposerDialog, onDismiss: {
            model.endCover()
            menuGuardUntil =
                ProcessInfo.processInfo.systemUptime + 0.35
            replyTarget = nil
            Task { @MainActor in
                if replyThread != nil {
                    await loadReplyThread(reset: true)
                } else {
                    await restoreFocus(to: .compose)
                }
            }
        }) {
            TVCommentComposerDialog(
                model: model,
                isPresented: $showCommentComposerDialog,
                replyTarget: replyTarget,
                threadRoot: replyThread
            )
        }
        .fullScreenCover(
            isPresented: $showDanmakuComposerDialog,
            onDismiss: {
                model.endCover()
                menuGuardUntil =
                    ProcessInfo.processInfo.systemUptime + 0.35
                Task { @MainActor in
                    await restoreFocus(to: .danmakuCompose)
                }
            }
        ) {
            TVDanmakuComposerDialog(
                model: model,
                isPresented: $showDanmakuComposerDialog
            )
        }
        .onChange(of: showCommentComposerDialog) { _, shown in
            if shown {
                model.beginCover()
            }
        }
        .onChange(of: showDanmakuComposerDialog) { _, shown in
            if shown {
                model.beginCover()
            }
        }
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            model.endCover()
            menuGuardUntil =
                ProcessInfo.processInfo.systemUptime + 0.35
            Task { await model.reloadAfterLoginIfNeeded() }
            Task { @MainActor in
                await restoreFocus(to: .compose)
            }
        }) {
            TVLoginDialog(model: model, login: model.login)
        }
        .onChange(of: showLogin) { _, shown in
            if shown {
                model.beginCover()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.comments.panel")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(replyThread == nil ? selectedTab.rawValue : "回复")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text(headerSubtitle)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
        .padding(
            .horizontal,
            TVDesign.panelHeaderInset + TVDesign.focusClearance
        )
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var headerSubtitle: String {
        if let replyThread {
            let count = replyThreadItems.isEmpty
                ? max(replyThread.replies, 0)
                : replyThreadItems.count
            return "\(replyThread.name) · \(count) 条"
        }
        switch selectedTab {
        case .comments:
            return "\(max(model.comments.count, model.current?.stats.comment ?? 0)) 条讨论"
        case .danmaku:
            return model.danmakuLoading
                ? "正在加载弹幕"
                : "\(visibleDanmakuItems.count) 条弹幕"
        }
    }

    private var tabSelector: some View {
        HStack(spacing: TVDesign.controlSpacing) {
            ForEach(PanelTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(
                            selectedTab == tab
                                ? Color.white.opacity(0.16)
                                : Color.white.opacity(0.05),
                            in: Capsule()
                        )
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .tab(tab))
                .accessibilityIdentifier("doutv.comments.tab.\(tab.rawValue)")
            }
        }
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var composerAndReactions: some View {
        if selectedTab == .comments {
            commentComposerAndReactions
        } else {
            danmakuComposer
        }
    }

    private var commentComposerAndReactions: some View {
        VStack(spacing: TVDesign.controlSpacing) {
            Button {
                replyTarget = nil
                showCommentComposerDialog = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "keyboard")
                    Text("写评论")
                    Spacer()
                    Text("支持系统听写")
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .padding(.horizontal, TVDesign.panelContentInset)
                .frame(maxWidth: .infinity, minHeight: 68)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(TVPanelWideButtonStyle())
            .focused($focused, equals: .compose)
            .prefersDefaultFocus(
                preferredRestoreFocus == .compose,
                in: panelFocusScope
            )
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
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .padding(.vertical, 18)
    }

    private var danmakuComposer: some View {
        Button {
            showDanmakuComposerDialog = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "text.bubble")
                Text("发送弹幕")
                Spacer()
                Text("在当前位置发送")
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .padding(.horizontal, TVDesign.panelContentInset)
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(TVPanelWideButtonStyle())
        .focused($focused, equals: .danmakuCompose)
        .prefersDefaultFocus(
            preferredRestoreFocus == .danmakuCompose,
            in: panelFocusScope
        )
        .accessibilityIdentifier("doutv.danmaku.compose")
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .padding(.vertical, 18)
    }

    private func replyThreadDetail(_ thread: CommentItem) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: TVDesign.controlSpacing) {
                    commentRow(thread)
                        .background(
                            Color.white.opacity(0.045),
                            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                        )
                        .accessibilityElement(children: .combine)
                    commentActions(thread)

                    if replyThreadLoading, replyThreadItems.isEmpty {
                        ProgressView("正在加载回复")
                            .controlSize(.large)
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else if let replyThreadError, replyThreadItems.isEmpty {
                        VStack(spacing: 16) {
                            Text(replyThreadError)
                                .font(.system(size: TVDesign.bodySize, weight: .medium))
                                .foregroundStyle(TVDesign.secondaryText)
                                .multilineTextAlignment(.center)
                            Button("重新加载") {
                                Task { await loadReplyThread(reset: true) }
                            }
                            .buttonStyle(TVPanelWideButtonStyle())
                            .focused($focused, equals: .replyRetry)
                            .accessibilityIdentifier("doutv.comment.replies.retry")
                        }
                        .frame(maxWidth: .infinity, minHeight: 180)
                    } else if replyThreadItems.isEmpty {
                        VStack(spacing: 16) {
                            Text("暂时没有可见回复")
                                .font(.system(size: TVDesign.bodySize, weight: .medium))
                                .foregroundStyle(TVDesign.secondaryText)
                            Button("重新加载") {
                                Task { await loadReplyThread(reset: true) }
                            }
                            .buttonStyle(TVPanelWideButtonStyle())
                            .focused($focused, equals: .replyRetry)
                            .accessibilityIdentifier("doutv.comment.replies.retry")
                        }
                        .frame(maxWidth: .infinity, minHeight: 180)
                    } else {
                        ForEach(replyThreadItems) { reply in
                            VStack(alignment: .leading, spacing: 0) {
                                Button {
                                    replyTarget = reply
                                    showCommentComposerDialog = true
                                } label: {
                                    commentRow(reply)
                                }
                                .buttonStyle(CommentRowButtonStyle())
                                .focused($focused, equals: .reply(reply.id))
                                .onAppear {
                                    if reply.id == replyThreadItems.last?.id,
                                       replyThreadHasMore,
                                       !replyThreadLoading {
                                        Task { await loadReplyThread(reset: false) }
                                    }
                                }
                                .accessibilityLabel(
                                    "\(reply.name)的回复：\(emojiStore.spokenText(reply.text))。选择以回复"
                                )
                                .accessibilityIdentifier("doutv.comment.reply")

                                commentActions(reply)
                            }
                        }
                    }

                    if replyThreadLoading, !replyThreadItems.isEmpty {
                        ProgressView()
                            .controlSize(.large)
                            .padding(.vertical, 18)
                    } else if let replyThreadError, !replyThreadItems.isEmpty {
                        Text(replyThreadError)
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(.orange)
                            .padding(.vertical, 18)
                    }
                }
                .padding(
                    .horizontal,
                    TVDesign.panelContentInset + TVDesign.focusClearance
                )
                .padding(.vertical, TVDesign.panelSectionSpacing)
            }
            .scrollIndicators(.hidden)
            .focusSection()

            Divider().overlay(Color.white.opacity(0.12))

            Button {
                replyTarget = nil
                showCommentComposerDialog = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrowshape.turn.up.left")
                    Text("回复 @\(thread.name)")
                    Spacer()
                    Text("支持系统听写")
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .padding(.horizontal, TVDesign.panelContentInset)
                .frame(maxWidth: .infinity, minHeight: 68)
                .background(
                    .white.opacity(0.1),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
            }
            .buttonStyle(TVPanelWideButtonStyle())
            .focused($focused, equals: .replyRoot)
            .accessibilityIdentifier("doutv.comment.reply.root")
            .padding(
                .horizontal,
                TVDesign.panelContentInset + TVDesign.focusClearance
            )
            .padding(.vertical, 18)
        }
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
        if selectedTab == .comments {
            commentsContent
        } else {
            danmakuContent
        }
    }

    @ViewBuilder
    private var commentsContent: some View {
        if model.commentsLoading, model.comments.isEmpty {
            ProgressView("正在加载评论")
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.commentLoadError,
                  model.comments.isEmpty {
            VStack(spacing: 18) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 48, weight: .light))
                Text(error)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 470)
                Button("重新加载") {
                    Task { await model.loadComments() }
                }
                .buttonStyle(TVPanelWideButtonStyle())
                .focused($focused, equals: .commentsRetry)
                .accessibilityIdentifier("doutv.comments.retry")
            }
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
                LazyVStack(spacing: TVDesign.controlSpacing) {
                    ForEach(model.comments) { comment in
                        commentEntry(comment)
                            .onAppear {
                                if comment.id == model.comments.last?.id,
                                   model.commentHasMore,
                                   !model.commentsLoading {
                                    Task {
                                        await model.loadComments(reset: false)
                                    }
                                }
                            }
                    }

                    if model.commentsLoading {
                        ProgressView()
                            .controlSize(.large)
                            .padding(.vertical, 20)
                    } else if model.commentLoadError != nil {
                        Button {
                            Task {
                                await model.loadComments(reset: false)
                            }
                        } label: {
                            Text("评论加载失败，点按重试")
                                .font(
                                    .system(
                                        size: TVDesign.secondarySize,
                                        weight: .semibold
                                    )
                                )
                                .frame(maxWidth: .infinity, minHeight: 56)
                        }
                        .buttonStyle(TVPanelWideButtonStyle())
                        .focused($focused, equals: .commentsRetry)
                        .accessibilityIdentifier("doutv.comments.retry")
                    } else if !model.commentHasMore {
                        Text("到底了")
                            .font(
                                .system(
                                    size: TVDesign.secondarySize,
                                    weight: .medium
                                )
                            )
                            .foregroundStyle(TVDesign.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .accessibilityIdentifier(
                                "doutv.comments.complete"
                            )
                    }
                }
                .padding(
                    .horizontal,
                    TVDesign.panelContentInset + TVDesign.focusClearance
                )
                .padding(.top, 18)
                .padding(.bottom, TVDesign.panelBottomInset)
            }
            .clipped()
            .scrollIndicators(.hidden)
            .focusSection()
        }
    }

    @ViewBuilder
    private var danmakuContent: some View {
        if model.danmakuLoading, model.danmakuItems.isEmpty {
            ProgressView("正在加载弹幕")
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.danmakuError, model.danmakuItems.isEmpty {
            VStack(spacing: 18) {
                Text(error)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .multilineTextAlignment(.center)
                Button("重新加载") {
                    Task { await model.loadDanmaku(force: true) }
                }
                .buttonStyle(TVPanelWideButtonStyle())
                .focused($focused, equals: .danmaku("retry"))
                .accessibilityIdentifier("doutv.danmaku.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.danmakuItems.isEmpty {
            VStack(spacing: 18) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 48, weight: .light))
                Text("还没有弹幕")
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
            }
            .foregroundStyle(TVDesign.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(visibleDanmakuItems) { item in
                        Button {
                            model.playback.seek(to: item.offset)
                            model.playerProgressUserInteracted()
                        } label: {
                            HStack(spacing: 16) {
                                Text(FeedFormatting.duration(item.offset))
                                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                                    .foregroundStyle(TVDesign.secondaryText)
                                    .frame(width: 64, alignment: .leading)
                                Text(item.text)
                                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, TVDesign.panelContentInset)
                            .padding(.vertical, 16)
                        }
                        .buttonStyle(CommentRowButtonStyle())
                        .focused($focused, equals: .danmaku(item.id))
                        .accessibilityLabel(
                            "\(FeedFormatting.duration(item.offset)) 的弹幕：\(item.text)"
                        )
                        .accessibilityHint("跳转到弹幕出现的时间")
                        .accessibilityIdentifier("doutv.danmaku")
                    }
                }
                .padding(
                    .horizontal,
                    TVDesign.panelContentInset + TVDesign.focusClearance
                )
                .padding(.vertical, 18)
            }
            .clipped()
        }
    }

    private var visibleDanmakuItems: [DouyinDanmakuItem] {
        Array(
            model.danmakuItems.prefix(model.danmakuDensity.visibleLimit)
        )
    }

    private func commentEntry(_ comment: CommentItem) -> some View {
        let displayed = model.displayedComment(comment)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                replyTarget = displayed
                showCommentComposerDialog = true
            } label: {
                commentRow(displayed)
            }
            .buttonStyle(CommentRowButtonStyle())
            .focused($focused, equals: .comment(comment.id))
            .accessibilityLabel(
                "\(comment.name)的评论：\(emojiStore.spokenText(comment.text))。选择以回复"
            )
            .accessibilityIdentifier("doutv.comment")

            if let translated = model.translatedComment(comment.id) {
                TVEmojiText(text: translated)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, TVDesign.panelContentInset)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.black.opacity(0.18))
                    .accessibilityIdentifier("doutv.comment.translation")
            }

            if displayed.replies > 0, replyThread == nil {
                Button {
                    openReplyThread(displayed)
                } label: {
                    Label(
                        "查看 \(displayed.replies) 条回复",
                        systemImage: "arrowshape.turn.up.left.2"
                    )
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .padding(.horizontal, 16)
                    .frame(minHeight: 48)
                }
                .buttonStyle(TVCommentTranslateButtonStyle())
                .focused($focused, equals: .replies(comment.id))
                .accessibilityHint("打开回复列表")
                .accessibilityIdentifier("doutv.comment.replies")
                .padding(.horizontal, TVDesign.panelContentInset)
            }

            commentActions(comment)
        }
    }

    private func commentActions(_ comment: CommentItem) -> some View {
        let displayed = model.displayedComment(comment)
        return HStack(spacing: 12) {
            Button {
                Task { await model.toggleCommentLike(comment) }
            } label: {
                Label(
                    FeedFormatting.compactCount(displayed.digg),
                    systemImage: displayed.likedByViewer
                        ? "heart.fill"
                        : "heart"
                )
                .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
            }
            .buttonStyle(TVCommentTranslateButtonStyle())
            .focused($focused, equals: .like(comment.id))
            .disabled(model.isCommentActionLoading(comment.id))
            .accessibilityLabel(
                displayed.likedByViewer ? "取消赞评论" : "赞评论"
            )
            .accessibilityIdentifier("doutv.comment.like")

            Button {
                Task { await model.translateComment(comment) }
            } label: {
                HStack(spacing: 8) {
                    if model.isTranslatingComment(comment.id) {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "character.book.closed")
                    }
                    Text(
                        model.translatedComment(comment.id) == nil
                            ? "翻译"
                            : "收起翻译"
                    )
                }
                .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
            }
            .buttonStyle(TVCommentTranslateButtonStyle())
            .focused($focused, equals: .translate(comment.id))
            .disabled(model.isTranslatingComment(comment.id))
            .accessibilityIdentifier("doutv.comment.translate")

            if model.canDeleteComment(displayed) {
                Button {
                    deleteTarget = displayed
                } label: {
                    Label("删除", systemImage: "trash")
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .semibold
                            )
                        )
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                }
                .buttonStyle(TVCommentTranslateButtonStyle())
                .focused($focused, equals: .delete(comment.id))
                .disabled(model.isCommentActionLoading(comment.id))
                .accessibilityIdentifier("doutv.comment.delete")
            }

            if let error = model.translationError(for: comment.id)
                ?? model.commentActionError(for: comment.id) {
                Text(error)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, TVDesign.panelContentInset)
        .padding(.vertical, 10)
    }

    private func commentRow(_ comment: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 14) {
            TVRemoteImage(url: validatedHTTPURL(comment.avatar ?? "")) {
                Circle()
                    .fill(.white.opacity(0.14))
                    .overlay {
                        Text(String(comment.name.prefix(1)))
                            .font(.system(size: TVDesign.secondarySize, weight: .bold))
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
                        FeedFormatting.compactCount(
                            model.displayedComment(comment).digg
                        ),
                        systemImage: model.displayedComment(comment).likedByViewer
                            ? "heart.fill"
                            : "heart"
                    )
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                }
                TVEmojiText(text: comment.text)
                    .font(.system(size: TVDesign.bodySize, weight: .regular))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let images = comment.images, !images.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(Array(images.prefix(2).enumerated()), id: \.offset) {
                            _, raw in
                            TVRemoteImage(url: validatedHTTPURL(raw)) {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(.white.opacity(0.08))
                                    .overlay {
                                        Image(systemName: "photo")
                                            .font(.system(size: 24, weight: .medium))
                                            .foregroundStyle(TVDesign.secondaryText)
                                    }
                            }
                            .frame(width: 136, height: 102)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: 12,
                                    style: .continuous
                                )
                            )
                            .accessibilityLabel("评论图片")
                            .accessibilityIdentifier("doutv.comment.image")
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, TVDesign.panelContentInset)
        .padding(.vertical, 16)
    }

    private func openReplyThread(_ comment: CommentItem) {
        replyThread = comment
        replyThreadItems = []
        replyThreadCursor = 0
        replyThreadHasMore = false
        replyThreadError = nil
        Task { await loadReplyThread(reset: true) }
    }

    private func closeReplyThread() {
        guard let thread = replyThread else { return }
        menuGuardUntil =
            ProcessInfo.processInfo.systemUptime + 0.35
        withAnimation(.easeInOut(duration: 0.18)) {
            replyThread = nil
            replyThreadItems = []
            replyThreadError = nil
        }
        replyThreadFocusTask?.cancel()
        replyThreadFocusTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            focused = .replies(thread.id)
            resetFocus(in: panelFocusScope)
            replyThreadFocusTask = nil
        }
    }

    private func handleExit() {
        guard ProcessInfo.processInfo.systemUptime >= menuGuardUntil else {
            return
        }
        if replyThread != nil {
            closeReplyThread()
        } else {
            onClose()
        }
    }

    private func restoreFocus(to target: CommentFocus) async {
        preferredRestoreFocus = target
        await Task.yield()
        resetFocus(in: panelFocusScope)
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }
        focused = target
        try? await Task.sleep(for: .milliseconds(120))
        preferredRestoreFocus = nil
    }

    private func loadReplyThread(reset: Bool) async {
        guard let thread = replyThread else { return }
        guard reset || (!replyThreadLoading && replyThreadHasMore) else { return }
        if reset {
            guard !replyThreadLoading else { return }
            replyThreadItems = []
            replyThreadCursor = 0
            replyThreadHasMore = false
            replyThreadError = nil
        }
        replyThreadLoading = true
        defer { replyThreadLoading = false }
        do {
            let page = try await model.fetchCommentReplies(
                thread: thread,
                cursor: reset ? 0 : replyThreadCursor
            )
            guard replyThread?.id == thread.id else { return }
            var seen = Set(replyThreadItems.map(\.id))
            replyThreadItems.append(
                contentsOf: page.items.filter { seen.insert($0.id).inserted }
            )
            replyThreadCursor = page.cursor
            replyThreadHasMore = page.hasMore
            replyThreadError = nil
            if reset {
                await focusFirstReply()
            }
        } catch {
            guard replyThread?.id == thread.id else { return }
            replyThreadError = error.localizedDescription
            if reset {
                await focusReplyError()
            }
        }
    }

    private func focusFirstReply() async {
        try? await Task.sleep(for: .milliseconds(160))
        if let first = replyThreadItems.first {
            focused = .reply(first.id)
        } else if replyThreadError != nil {
            focused = .replyRetry
        } else {
            focused = .replyRoot
        }
        resetFocus(in: panelFocusScope)
    }

    private func focusReplyError() async {
        try? await Task.sleep(for: .milliseconds(120))
        focused = .replyRetry
        resetFocus(in: panelFocusScope)
    }

    private func validatedHTTPURL(_ raw: String) -> URL? {
        guard
            let url = URL(string: raw),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https"
        else {
            return nil
        }
        return url
    }

    private func loadCommentEmojiCatalog() async {
        await model.loadCommentEmojis()
        await emojiStore.load(catalog: model.commentEmojis)
    }
}

private struct TVDanmakuComposerDialog: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject private var emojiStore = TVCommentEmojiStore.shared
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case emoji(String)
        case send
    }

    var body: some View {
        TVDialogScaffold(width: 900) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("发送弹幕")
                        .font(.system(size: TVDesign.titleSize, weight: .bold))
                    Text("发送位置 \(FeedFormatting.duration(model.playback.currentTime))")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .padding(.bottom, TVDesign.moduleSpacing)

                TVShadowTextInput(
                    text: $draft,
                    prompt: "写一条弹幕…",
                    accessibilityIdentifier: "doutv.danmaku.input",
                    height: TVDesign.inputHeight,
                    multiline: false,
                    isExternallyFocused: focused == nil,
                    emojiImages: emojiStore.images,
                    emojiTokens: emojiStore.knownDisplayNames,
                    onSubmit: submit
                )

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
                .padding(.top, TVDesign.inputAdjacentContentSpacing)

                if let error = model.danmakuError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(.orange)
                        .padding(.top, TVDesign.moduleSpacing)
                }

                HStack(spacing: 16) {
                    Spacer()
                    Button {
                        submit()
                    } label: {
                        if model.danmakuPosting {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("发送", systemImage: "paperplane.fill")
                        }
                    }
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .padding(.horizontal, 28)
                    .frame(minHeight: 72)
                    .background(.white.opacity(0.12), in: Capsule())
                    .buttonStyle(TVPanelWideButtonStyle())
                    .focused($focused, equals: .send)
                    .disabled(
                        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || model.danmakuPosting
                    )
                    .accessibilityIdentifier("doutv.danmaku.send")
                }
                .padding(.top, TVDesign.moduleSpacing)
            }
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .topLeading
            )
        }
        .onExitCommand {
            dismiss()
        }
        .task {
            await model.loadCommentEmojis()
            await emojiStore.load(catalog: model.commentEmojis)
        }
        .onChange(of: model.commentEmojis) { _, emojis in
            Task { await emojiStore.load(catalog: emojis) }
        }
    }

    private func submit() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            if await model.publishDanmaku(text, offset: model.playback.currentTime) {
                isPresented = false
                dismiss()
            }
        }
    }

    private var focusedEmojiName: String? {
        if case .emoji(let displayName) = focused {
            return displayName
        }
        return nil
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
                    .tvStrokeInside(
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
            .focusEffectDisabled()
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
                    .tvStrokeInside(
                        isFocused ? Color.white.opacity(0.8) : Color.white.opacity(0.06),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.012 : 1)
            .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

private struct TVCommentTranslateButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVCommentTranslateButtonBody(configuration: configuration)
    }
}

private struct TVCommentTranslateButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                isFocused ? Color.white.opacity(0.2) : Color.white.opacity(0.06),
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.08),
                    lineWidth: isFocused ? 2 : 1
                )
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .shadow(color: isFocused ? .white.opacity(0.18) : .clear, radius: 8)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
