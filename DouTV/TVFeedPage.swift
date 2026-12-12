import AVFoundation
import Combine
import DouTVCore
import SwiftUI
import UIKit

@MainActor
final class TVFeedUIState: ObservableObject {
    @Published var showComments = false
    @Published var showAuthor = false
    @Published var showMore = false
    @Published var showLogin = false
    @Published var authorPanelItem: FeedItem?
    @Published var authorPanelActivation = 0
    var authorPanelCache: TVAuthorPanelCache?

    func reset() {
        showComments = false
        showAuthor = false
        showMore = false
        showLogin = false
        authorPanelItem = nil
        authorPanelActivation = 0
        authorPanelCache = nil
    }
}

final class TVAuthorPanelMotionState: ObservableObject {
    @Published var offset: CGFloat

    init(offset: CGFloat) {
        self.offset = offset
    }
}

private struct TVAuthorPanelMotionModifier: ViewModifier {
    @ObservedObject var state: TVAuthorPanelMotionState

    func body(content: Content) -> some View {
        content.offset(x: state.offset)
    }
}

enum TVFeedPresentationMode {
    case feed
    case authorPlayback
    case queuePlayback
}

struct TVFeedPage: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject private var playback: PlaybackController
    @ObservedObject var uiState: TVFeedUIState
    let presentationMode: TVFeedPresentationMode
    let preferredFocusNamespace: Namespace.ID
    let prefersDefaultFocus: Bool
    let navigationVisible: Bool
    let onShowNavigation: () -> Void
    let onOpenRecommendations: () -> Void
    let onExitRoot: (() -> Void)?
    let handlesMenuCommands: Bool
    let externalMenuCommand: Int
    let routeIsActiveOverride: Bool?
    let onRouteFocusChanged: ((TVFocusTarget) -> Void)?
    let onAuthorPanelRouteFocusChanged: ((String) -> Void)?
    let onAuthorPanelDismissed: (() -> Void)?
    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: TVFocusTarget?
    @FocusState private var channelActionFocused: Bool
    @State private var lastActionRailTarget: TVFocusTarget?
    @State private var showBufferingIndicator = false
    @State private var bufferingIndicatorTask: Task<Void, Never>?
    @State private var pagingLocked = false
    @State private var seekFeedback: String?
    @State private var seekFeedbackTask: Task<Void, Never>?
    @State private var activeHoldDirection: FeedDirection?
    @State private var holdSpeed = HoldSeekSpeed()
    @State private var holdCycleTask: Task<Void, Never>?
    @State private var lastImmediateSeekAt: TimeInterval = 0
    @State private var lastImmediateSeekDirection: FeedDirection?
    @State private var progressTouchActive = false
    @State private var progressPanStartTime: Double?
    @State private var progressTrackWidth: CGFloat = 0
    @State private var navigationReopenBlockedUntil: TimeInterval = 0
    @State private var feedFocusRequestGeneration = 0
    @State private var playbackFocusSurfaceGeneration = 0
    @State private var actionRailGeneration = 0
    @State private var hasEstablishedInitialPlaybackFocus = false
    @State private var hasUserNavigatedPlaybackFocus = false
    @State private var playPauseRouter = ShortsPlayPauseRouter()
    @State private var playbackFeedback: PlaybackFeedback?
    @State private var playbackFeedbackTask: Task<Void, Never>?
    @State private var progressHint: String?
    @State private var progressHintTask: Task<Void, Never>?
    @State private var progressFocusTask: Task<Void, Never>?
    @State private var lastHandledExternalMenuCommand = 0
    @State private var lastStablePlaybackFocus: TVFocusTarget = .playback
    @State private var authorPanelInputActive = false
    @State private var authorPanelSwiping = false
    @State private var authorPanelEntrancePending = false
    @State private var authorPanelEntranceFallbackTask: Task<Void, Never>?
    @State private var authorPanelMotion = TVAuthorPanelMotionState(
        offset: TVDesign.trailingPanelWidth
            + TVDesign.trailingPanelScreenInset
    )
    @State private var authorPanelPrewarmedAuthorKey: String?
    @State private var authorPanInFlight = false
    @State private var authorSwipeItemID: String?
    @State private var leftSwipeAbsorbUntil: TimeInterval = 0
    @FocusState private var playbackRecoveryFocused: PlaybackRecoveryFocus?
    @FocusState private var feedErrorFocused: Bool
    private let trailingPanelWidth = TVDesign.trailingPanelWidth
    private let focusRouter = FocusRouter()

    private struct PlaybackFeedback: Equatable {
        let symbol: String
        let title: String
    }

    private enum PlaybackRecoveryFocus: Hashable {
        case retry
        case next
    }

    init(
        model: FeedViewModel,
        presentationMode: TVFeedPresentationMode = .feed,
        preferredFocusNamespace: Namespace.ID,
        prefersDefaultFocus: Bool,
        navigationVisible: Bool,
        onShowNavigation: @escaping () -> Void,
        onOpenRecommendations: @escaping () -> Void,
        onExitRoot: (() -> Void)? = nil,
        uiState: TVFeedUIState,
        handlesMenuCommands: Bool = true,
        externalMenuCommand: Int = 0,
        routeIsActiveOverride: Bool? = nil,
        onRouteFocusChanged: ((TVFocusTarget) -> Void)? = nil,
        onAuthorPanelRouteFocusChanged: ((String) -> Void)? = nil,
        onAuthorPanelDismissed: (() -> Void)? = nil
    ) {
        _model = ObservedObject(wrappedValue: model)
        _playback = ObservedObject(wrappedValue: model.playback)
        self.uiState = uiState
        self.presentationMode = presentationMode
        self.preferredFocusNamespace = preferredFocusNamespace
        self.prefersDefaultFocus = prefersDefaultFocus
        self.navigationVisible = navigationVisible
        self.onShowNavigation = onShowNavigation
        self.onOpenRecommendations = onOpenRecommendations
        self.onExitRoot = onExitRoot
        self.handlesMenuCommands = handlesMenuCommands
        self.externalMenuCommand = externalMenuCommand
        self.routeIsActiveOverride = routeIsActiveOverride
        self.onRouteFocusChanged = onRouteFocusChanged
        self.onAuthorPanelRouteFocusChanged =
            onAuthorPanelRouteFocusChanged
        self.onAuthorPanelDismissed = onAuthorPanelDismissed
        let startsWithAuthorPanel = uiState.showAuthor
        _authorPanelInputActive = State(
            initialValue: startsWithAuthorPanel
        )
        _authorPanelMotion = State(
            initialValue: TVAuthorPanelMotionState(
                offset: startsWithAuthorPanel
                    ? 0
                    : TVDesign.trailingPanelWidth
                        + TVDesign.trailingPanelScreenInset
            )
        )
    }

    private var showComments: Bool {
        get { uiState.showComments }
        nonmutating set { uiState.showComments = newValue }
    }

    private var showAuthor: Bool {
        get { uiState.showAuthor }
        nonmutating set { uiState.showAuthor = newValue }
    }

    private var showMore: Bool {
        get { uiState.showMore }
        nonmutating set { uiState.showMore = newValue }
    }

    private var showLogin: Bool {
        get { uiState.showLogin }
        nonmutating set { uiState.showLogin = newValue }
    }

    private var authorPanelItem: FeedItem? {
        get { uiState.authorPanelItem }
        nonmutating set { uiState.authorPanelItem = newValue }
    }

    private var authorPanelActivation: Int {
        get { uiState.authorPanelActivation }
        nonmutating set { uiState.authorPanelActivation = newValue }
    }

    @ViewBuilder
    var body: some View {
        if handlesMenuCommands {
            sidePanelLifecycle
                .onExitCommand(perform: handleMenuExit)
        } else {
            sidePanelLifecycle
        }
    }

    private var feedRoot: some View {
        ZStack {
            if showsStartupPage {
                TVStartupLoadingPage(
                    focus: $focused,
                    prefersDefaultFocus: prefersDefaultFocus && !showAuthor,
                    focusNamespace: preferredFocusNamespace
                )
                    .focusSection()
                    .transition(.opacity)
            } else {
                ambientBackdrop
                feedContentLayer
                playbackStatusLayer
                sidePanelLayer
                toastLayer
                progressHintLayer
                seekFeedbackLayer
                playbackFeedbackLayer
            }
            if !showsStartupPage {
                playbackLeadingIndicatorLayer
            }
        }
        // Playback overlays live in physical-screen coordinates. Applying the
        // 60 pt overscan margin explicitly here prevents SwiftUI's inherited
        // tvOS safe area from doubling top and bottom offsets.
        .ignoresSafeArea()
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Feed scope state")
                .accessibilityValue(
                    [
                        "scope:\(model.currentAccountCacheScope)",
                        "current:\(model.current?.id ?? "none")",
                        "loading:\(model.loading)",
                        "initial:\(model.initialLoadFinished)",
                        "author:\(showAuthor)",
                        "input:\(authorPanelInputActive)",
                        "pending:\(authorPanelEntrancePending)",
                        "prewarmed:\(authorPanelPrewarmedAuthorKey != nil)",
                        "offset:\(authorPanelMotion.offset)",
                        model.playbackRecoveryDebugValue
                    ].joined(separator: ",")
                )
                .accessibilityIdentifier("doutv.feed.scope.state")
                .allowsHitTesting(false)
        }
        #endif
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.18),
            value: showsStartupPage
        )
    }

    private var showsStartupPage: Bool {
        presentationMode == .feed && model.isWaitingForInitialFeed
    }

    private var ambientBackdrop: some View {
        TVAmbientBackdrop(coverURL: ambientCoverURL)
    }

    private var feedContentLayer: some View {
        ZStack {
            playbackLayer
            if !showAuthor {
                playbackScrim
                danmakuOverlay
                transientFeedContent
                    .animation(
                        reduceMotion
                            ? nil
                            : .easeOut(duration: 0.16),
                        value: model.current?.id
                    )
            }
        }
        .focusSection()
        .disabled(
            sidePanelVisible
                || navigationVisible
                || model.playback.playbackError != nil
        )
        .accessibilityHidden(
            sidePanelVisible
                || navigationVisible
                || model.playback.playbackError != nil
        )
    }

    @ViewBuilder
    private var playbackStatusLayer: some View {
        if !sidePanelVisible {
            if let error = model.playback.playbackError {
                playbackFailureView(error)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(3)
            } else if isInitialLoading {
                loadingView
                    .transition(.opacity)
                    .zIndex(2)
            } else if showBufferingIndicator, model.isFeedContentVisible {
                bufferingBadge
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(2)
            } else if presentationMode == .authorPlayback,
                      model.authorPlaybackLoadingMore {
                paginationBadge(
                    text: "正在加载该作者作品",
                    identifier: "doutv.author.player.loading-more"
                )
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(2)
            } else if presentationMode == .queuePlayback,
                      model.queuePlaybackLoadingMore {
                paginationBadge(
                    text: "正在加载后续作品",
                    identifier:
                        "\(queuePlaybackAccessibilityPrefix).player.loading-more"
                )
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(2)
            }
        }
    }

    private var playbackLayer: some View {
        ZStack {
            if model.isFeedContentVisible {
                TVPlayerSurface(
                    player: model.playback.player,
                    videoGravity: videoGravity
                )
                .ignoresSafeArea()
                .transaction { transaction in
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }

                playbackFocusSurface
            } else if isInitialLoading || presentationMode != .feed {
                startupFocusSurface
            }
        }
    }

    private var startupFocusSurface: some View {
        Color.clear
            .contentShape(Rectangle())
            .focusable(interactions: .activate)
            .focusEffectDisabled()
            .focused($focused, equals: .playback)
            .prefersDefaultFocus(
                prefersDefaultFocus && !showAuthor,
                in: preferredFocusNamespace
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(playbackLoadingAccessibilityLabel)
            .accessibilityHint(
                presentationMode == .queuePlayback
                    ? "使用菜单键返回来源页面"
                    : (presentationMode == .authorPlayback
                        ? "使用菜单键返回关系列表"
                        : "使用菜单键打开导航")
            )
            .accessibilityIdentifier(
                presentationMode == .queuePlayback
                    ? "\(queuePlaybackAccessibilityPrefix).player.loading"
                    : (presentationMode == .authorPlayback
                        ? "doutv.author.player.loading"
                        : "doutv.playback.loading")
            )
    }

    private var playbackScrim: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.42), location: 0),
                .init(color: .clear, location: 0.22),
                .init(color: .clear, location: 0.56),
                .init(color: .black.opacity(0.82), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var danmakuOverlay: some View {
        if model.shouldRenderDanmakuOverlay {
            TVDanmakuOverlay(
                items: model.danmakuItems,
                playback: model.playback,
                density: model.danmakuDensity,
                fontSize: model.danmakuFontSize,
                fontWeight: model.danmakuWeight,
                topMargin: model.danmakuTopMargin,
                playbackRate: Double(model.playbackRate),
                topInset: TVDesign.topInset
            )
            .id(model.current?.id)
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var playbackLeadingIndicatorLayer: some View {
        HStack {
            Image(
                systemName: presentationMode != .feed
                    ? "chevron.backward"
                    : "line.3.horizontal"
            )
            .font(
                .system(
                    size: presentationMode != .feed
                        ? 26
                        : TVDesign.bodySize,
                    weight: .semibold
                )
            )
            .foregroundStyle(.white)
            .frame(
                width: TVDesign.passiveMenuIndicatorSize,
                height: TVDesign.passiveMenuIndicatorSize
            )
            .background {
                TVAdaptiveGlassFill(shape: Circle())
            }
            .overlay {
                Circle().stroke(
                    Color.white.opacity(TVDesign.glassBorderOpacity),
                    lineWidth: 1
                )
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                presentationMode == .queuePlayback
                    ? "返回来源页面"
                    : (presentationMode == .authorPlayback
                        ? "返回作者详情"
                        : "导航菜单")
            )
            .accessibilityValue(
                presentationMode == .queuePlayback
                    ? "独立作品队列播放页"
                    : (presentationMode == .authorPlayback
                        ? "独立作者作品播放页"
                        : "使用遥控器菜单键打开")
            )
            .accessibilityHint(
                presentationMode == .queuePlayback
                    ? "使用菜单键关闭当前播放页"
                    : (presentationMode == .authorPlayback
                        ? "使用菜单键关闭当前播放页"
                        : "使用菜单键打开或关闭导航")
            )
            .accessibilityIdentifier(
                presentationMode == .queuePlayback
                    ? "\(queuePlaybackAccessibilityPrefix).player.back"
                    : (presentationMode == .authorPlayback
                        ? "doutv.author.player.back"
                        : "doutv.navigation.indicator")
            )
            Spacer(minLength: 0)
        }
        .padding(.leading, TVDesign.passiveMenuIndicatorInset)
        .padding(.top, TVDesign.passiveMenuIndicatorInset)
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .topLeading
        )
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var transientFeedContent: some View {
        if model.playback.playbackError != nil {
            EmptyView()
        } else if model.initialLoadFinished, model.isFeedContentVisible, let item = model.current {
            feedChrome(item)
                .id(item.id)
                .transition(.opacity)
        } else if let error = model.errorMessage {
            errorView(error)
        }

        if let message = model.channelMessage {
            channelMessageView(message)
        }

        if model.refreshing,
           model.initialLoadFinished,
           model.isFeedContentVisible {
            refreshStatusBadge
        } else if model.channelLoading {
            channelLoadingBadge
        }
    }

    private var isInitialLoading: Bool {
        if model.authorPlaybackInitialLoading {
            return true
        }
        if presentationMode == .feed {
            return model.isWaitingForInitialFeed
        }
        return model.current == nil && model.channelMessage == nil
    }

    private var playbackLoadingAccessibilityLabel: String {
        switch presentationMode {
        case .feed:
            "短视频播放加载状态"
        case .authorPlayback:
            "作者作品播放加载状态"
        case .queuePlayback:
            "作品队列播放加载状态"
        }
    }

    private var queuePlaybackAccessibilityPrefix: String {
        model.queuePlaybackContext?.source.accessibilityPrefix
            ?? "doutv.queue"
    }

    private var sidePanelLayer: some View {
        ZStack(alignment: .trailing) {
            if let item = authorPanelItem,
               let cache = uiState.authorPanelCache {
                authorPanelLayer(item, cache: cache)
            }
            if showComments {
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        TVCommentsPanel(
                            model: model,
                            onClose: closeCommentsPanel
                        )
                        .frame(
                            width: trailingPanelWidth,
                            height: TVDesign.trailingPanelHeight(
                                for: proxy.size.height
                            )
                        )
                        .clipShape(TVDesign.floatingPageShape)
                        .overlay {
                            Color.clear
                                .frame(
                                    width: trailingPanelWidth,
                                    height: TVDesign.trailingPanelHeight(
                                        for: proxy.size.height
                                    )
                                )
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("评论与弹幕边栏")
                                .accessibilityIdentifier(
                                    "doutv.comments.panel.frame"
                                )
                        }
                        .padding(TVDesign.trailingPanelScreenInset)
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .trailing
                    )
                }
                .ignoresSafeArea()
                .tvTrailingPanelEntrance()
                .transition(.identity)
                .zIndex(2)
            }
            if showMore {
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        TVPlaybackMorePanel(
                            model: model,
                            onClose: closeMorePanel
                        )
                        .frame(
                            width: trailingPanelWidth,
                            height: TVDesign.trailingPanelHeight(
                                for: proxy.size.height
                            )
                        )
                        .clipShape(TVDesign.floatingPageShape)
                        .padding(TVDesign.trailingPanelScreenInset)
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .trailing
                    )
                }
                .ignoresSafeArea()
                .tvTrailingPanelEntrance()
                .transition(.identity)
                .zIndex(3)
            }
        }
    }

    private func authorPanelLayer(
        _ item: FeedItem,
        cache: TVAuthorPanelCache
    ) -> some View {
        ZStack(alignment: .trailing) {
            GeometryReader { proxy in
                TVAuthorPanel(
                    model: model,
                    item: item,
                    onClose: closeAuthorPanel,
                    onDismissed: onAuthorPanelDismissed,
                    handlesMenuCommands: false,
                    cache: cache,
                    activationToken: authorPanelActivation,
                    isPresented: authorPanelInputActive,
                    isVisible: showAuthor,
                    isAuthorPlaybackPanel:
                        presentationMode == .authorPlayback,
                    positionsCurrentWorkOnOpen: false,
                    routeIsActiveOverride: routeIsActiveOverride,
                    onRouteFocusChanged: onAuthorPanelRouteFocusChanged,
                    onPositioningFinished:
                        authorPanelPositioningFinished,
                    isPrewarming:
                        !showAuthor
                        && !authorPanelInputActive
                        && !showComments
                        && !showMore
                        && !showLogin
                        && model.detachedAuthorPlaybackPresentationID == nil
                        && !model.isPresentationCovered
                        && routeIsActiveOverride != false,
                    onPrewarmPositioned: {
                        authorPanelPrewarmedAuthorKey = cache.authorKey
                    }
                )
                .id(cache.authorKey)
                .frame(
                    width: TVDesign.trailingPanelWidth,
                    height: TVDesign.trailingPanelHeight(
                        for: proxy.size.height
                    )
                )
                .padding(TVDesign.trailingPanelScreenInset)
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .trailing
                )
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .trailing
        )
        .ignoresSafeArea()
        .modifier(
            TVAuthorPanelMotionModifier(state: authorPanelMotion)
        )
        .allowsHitTesting(
            showAuthor
                && authorPanelInputActive
                && model.detachedAuthorPlaybackPresentationID == nil
        )
        .accessibilityHidden(
            !showAuthor
                || !authorPanelInputActive
                || model.detachedAuthorPlaybackPresentationID != nil
        )
        .opacity(showAuthor ? 1 : 0)
        .transition(.identity)
        .zIndex(1)
    }

    @ViewBuilder
    private var toastLayer: some View {
        if let toast = model.toast {
            toastView(toast)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var progressHintLayer: some View {
        if let progressHint,
           !sidePanelVisible,
           !isInitialLoading,
           !model.refreshing,
           !model.channelLoading,
           !showBufferingIndicator,
           model.playback.playbackError == nil {
            progressHintView(progressHint)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(4)
        }
    }

    @ViewBuilder
    private var seekFeedbackLayer: some View {
        if let seekFeedback {
            seekFeedbackView(seekFeedback)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
                .zIndex(4)
        }
    }

    private var feedShell: some View {
        feedRoot
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .defaultFocus($focused, showAuthor ? nil : .playback)
    }

    private var feedInteractionLifecycle: some View {
        feedShell
        .overlay {
            TVRemoteInputObserver(
                isActive: presentationMode == .authorPlayback
                    || model.authorPlaybackContext == nil,
                captureDirectionalPresses: {
                    model.progressVisible
                        && focused == .progress
                        && !progressTouchActive
                        && !showComments
                        && !showAuthor
                        && !showMore
                        && !showLogin
                        && model.playback.playbackError == nil
                },
                onDirectionBegan: handleDirectionalPressBegan,
                onHoldBegan: handleDirectionalHoldBegan,
                onDirectionEnded: handleDirectionalPressEnded,
                captureHorizontalPans: {
                    (
                        model.progressVisible
                            && focused == .progress
                            && !showComments
                            && !showAuthor
                            && !showMore
                            && !showLogin
                            && model.playback.playbackError == nil
                    ) || canStartAuthorSwipe
                },
                onHorizontalPanBegan: handleWindowPanBegan,
                onHorizontalPanChanged: handleWindowPanChanged,
                onHorizontalPanEnded: handleWindowPanEnded
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
        .onAppear {
            if showAuthor {
                focused = nil
            } else {
                requestFeedFocus()
            }
            if !handlesMenuCommands,
               externalMenuCommand != lastHandledExternalMenuCommand {
                lastHandledExternalMenuCommand = externalMenuCommand
                handleMenuExit()
            }
        }
        .task {
            guard
                presentationMode == .feed,
                prefersDefaultFocus
            else {
                return
            }
            try? await Task.sleep(for: .milliseconds(650))
            guard
                !Task.isCancelled,
                !hasUserNavigatedPlaybackFocus,
                model.isFeedContentVisible,
                !showsStartupPage,
                !sidePanelVisible,
                !navigationVisible,
                !showLogin,
                routeAllowsPlaybackFocus
            else {
                return
            }
            focused = .playback
            resetFocus(in: preferredFocusNamespace)
        }
        .task(id: showsStartupPage) {
            guard showsStartupPage else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard
                !Task.isCancelled,
                showsStartupPage,
                !sidePanelVisible,
                !navigationVisible
            else {
                return
            }
            channelActionFocused = false
            focused = .playback
            resetFocus(in: preferredFocusNamespace)
        }
        .onPlayPauseCommand {
            handlePlayPauseCommand()
        }
        .onChange(of: focused) { _, target in
            guard let target else {
                return
            }
            updateActiveRouteFocus(target)
            if isActionRailTarget(target) {
                lastActionRailTarget = target
                lastStablePlaybackFocus = target
            }
            if target == .playback {
                lastStablePlaybackFocus = .playback
            }
            guard target != .playback else { return }
            model.playerProgressUserInteracted()
        }
        .onChange(of: navigationVisible) { wasVisible, isVisible in
            guard wasVisible, !isVisible else { return }
            cancelScrubInteraction()
            model.hidePlayerProgress()
            focused = nil
            playbackFocusSurfaceGeneration &+= 1
            actionRailGeneration &+= 1
            requestFeedFocus(preferProgressWhenVisible: false)
        }
        .onChange(of: routeIsActiveOverride) { wasActive, isActive in
            guard wasActive != isActive else { return }
            authorPanelPrewarmedAuthorKey = nil
            if isActive == true {
                blockNavigationReopen()
                focused = nil
                playbackFocusSurfaceGeneration &+= 1
                restoreStableFocusAfterCover()
            } else {
                if let focused, focused != .progress {
                    lastStablePlaybackFocus = focused
                }
                focused = nil
                playbackFocusSurfaceGeneration &+= 1
            }
        }
        .onChange(of: model.progressVisible) { _, visible in
            if !visible, !showComments, !showAuthor, !showMore {
                progressFocusTask?.cancel()
                progressFocusTask = nil
                if focused == .progress {
                    focused = .playback
                }
            }
        }
        .onChange(of: model.progressAutoHideRequest) { _, _ in
            autoHideProgress()
        }
        .onChange(of: playback.transportPhase) { _, phase in
            guard phase == .focused || phase == .hidden else { return }
            guard
                activeHoldDirection == nil,
                !progressTouchActive
            else {
                return
            }
            model.playerProgressInteractionDidEnd()
            if model.progressVisible {
                model.playerProgressUserInteracted()
            }
        }
        .onChange(of: playback.isBuffering, initial: true) { _, buffering in
            scheduleBufferingIndicator(buffering)
        }
        .onChange(of: playback.playbackError) { _, error in
            handlePlaybackErrorChange(error)
        }
        .onChange(of: model.initialLoadFinished) { _, finished in
            if finished, model.current != nil, model.channelMessage == nil {
                requestFeedFocus()
            }
        }
        .onChange(of: model.isFeedContentVisible, initial: true) {
            _,
            visible in
            if visible, !showsStartupPage {
                requestFeedFocus()
            }
        }
        .onChange(of: model.activeRouteID) { _, _ in
            requestFeedFocus()
        }
        .onDisappear {
            bufferingIndicatorTask?.cancel()
            playbackFeedbackTask?.cancel()
            holdCycleTask?.cancel()
            progressFocusTask?.cancel()
            progressHintTask?.cancel()
            seekFeedbackTask?.cancel()
            authorPanelEntranceFallbackTask?.cancel()
            authorPanelEntranceFallbackTask = nil
            authorPanelEntrancePending = false
            cancelScrubInteraction()
        }
    }

    private var feedPresentationLifecycle: some View {
        feedInteractionLifecycle
        .task(id: model.current?.id) {
            guard
                let item = model.current,
                model.isFeedContentVisible,
                authorPanelPrefetchIsOwned
            else {
                return
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard
                !Task.isCancelled,
                model.current?.id == item.id,
                model.isFeedContentVisible
            else {
                return
            }
            prewarmAuthorPanelView(for: item)
        }
        .onChange(of: model.current?.id) { oldID, newID in
            if oldID != newID {
                cancelScrubInteraction()
                model.hidePlayerProgress()
                authorPanelPrewarmedAuthorKey = nil
            }
            guard
                !showAuthor,
                !showMore,
                model.isFeedContentVisible,
                model.playback.playbackError == nil
            else {
                return
            }
            DispatchQueue.main.async {
                requestFeedFocus()
            }
        }
        .onChange(of: model.currentAccountCacheScope) { previous, current in
            guard previous != current else { return }
            if model.accountScopeChangeInvalidatesPresentation {
                invalidatePanelStateForAccountChange()
            } else {
                uiState.authorPanelCache?.rebindAccountScope(current)
            }
            guard
                let item = model.current,
                model.isFeedContentVisible,
                authorPanelPrefetchIsOwned
            else {
                return
            }
            prewarmAuthorPanelView(for: item)
        }
        .onChange(of: model.detachedAuthorPlaybackPresentationID) {
            previous,
            current in
            authorPanelPrewarmedAuthorKey = nil
            guard
                presentationMode == .feed,
                previous != nil,
                current == nil,
                !showAuthor
            else {
                return
            }
            restoreStableFocusAfterCover()
        }
        .onChange(of: model.currentPreloadOwner) { _, _ in
            uiState.authorPanelCache?.worksPrefetchTask?.cancel()
            uiState.authorPanelCache?.profilePrefetchTask?.cancel()
            uiState.authorPanelCache?.imagePrefetchTask?.cancel()
            uiState.authorPanelCache?.worksPrefetchTask = nil
            uiState.authorPanelCache?.profilePrefetchTask = nil
            uiState.authorPanelCache?.imagePrefetchTask = nil
            guard
                let item = model.current,
                model.isFeedContentVisible,
                authorPanelPrefetchIsOwned
            else {
                return
            }
            prewarmAuthorPanelView(for: item)
        }
        .onChange(of: model.isPresentationCovered) { _, _ in
            uiState.authorPanelCache?.worksPrefetchTask?.cancel()
            uiState.authorPanelCache?.profilePrefetchTask?.cancel()
            uiState.authorPanelCache?.imagePrefetchTask?.cancel()
            uiState.authorPanelCache?.worksPrefetchTask = nil
            uiState.authorPanelCache?.profilePrefetchTask = nil
            uiState.authorPanelCache?.imagePrefetchTask = nil
            guard
                let item = model.current,
                model.isFeedContentVisible,
                authorPanelPrefetchIsOwned
            else {
                return
            }
            prewarmAuthorPanelView(for: item)
        }
        .onChange(of: model.playback.isBuffering) { _, buffering in
            guard
                !buffering,
                let item = model.current,
                model.isFeedContentVisible,
                authorPanelPrefetchIsOwned
            else {
                return
            }
            prewarmAuthorPanelView(for: item)
        }
        .onChange(of: model.playback.hasReadyMedia) { _, ready in
            guard
                ready,
                let item = model.current,
                model.isFeedContentVisible,
                authorPanelPrefetchIsOwned
            else {
                return
            }
            prewarmAuthorPanelView(for: item)
        }
        .onChange(of: model.loading) { _, loading in
            guard
                !loading,
                let item = model.current,
                model.isFeedContentVisible,
                authorPanelPrefetchIsOwned
            else {
                return
            }
            prewarmAuthorPanelView(for: item)
        }
        .onChange(of: model.channelMessage) { _, _ in
            requestFeedFocus()
        }
        .onChange(of: model.channelLoading) { _, loading in
            if !loading {
                requestFeedFocus()
            }
        }
        .onChange(of: showLogin) { _, shown in
            if shown {
                model.beginCover()
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { showLogin },
                set: { showLogin = $0 }
            ),
            onDismiss: {
                blockNavigationReopen()
                model.endCover()
                Task {
                    await model.reloadAfterLoginIfNeeded()
                    requestFeedFocus()
                }
            }
        ) {
            TVLoginDialog(model: model, login: model.login)
        }
        #if DEBUG
        .task {
            guard opensAuthorForUITestEnvironment else {
                return
            }
            for _ in 0..<30 {
                if model.current != nil { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled, model.current != nil else { return }
            if let current = model.current {
                openAuthorPanel(current)
            }
        }
        #endif
    }

    private var opensAuthorForUITestEnvironment: Bool {
        presentationMode == .feed
            && model.authorPlaybackContext == nil
            && ProcessInfo.processInfo.environment[
                "DOUTV_UI_OPEN_AUTHOR"
            ] == "1"
    }

    private var sidePanelLifecycle: some View {
        feedPresentationLifecycle
        .onChange(of: externalMenuCommand) { _, _ in
            guard
                !handlesMenuCommands,
                externalMenuCommand != lastHandledExternalMenuCommand
            else {
                return
            }
            lastHandledExternalMenuCommand = externalMenuCommand
            handleMenuExit()
        }
        .onChange(of: showComments) { _, shown in
            if shown {
                cancelScrubInteraction()
                model.hidePlayerProgress()
                focused = .playback
            } else {
                restorePlaybackFocus()
            }
        }
        .onChange(of: showAuthor, initial: true) { _, shown in
            if shown {
                cancelScrubInteraction()
                model.pauseForInactivity()
                model.hidePlayerProgress()
                focused = .playback
            } else {
                // Author playback temporarily covers this entire root view.
                // closeAuthorPanel owns the reintroduction of playback focus
                // after the covered root is interactive again.
                model.hidePlayerProgress()
            }
        }
        .onChange(of: showMore) { _, shown in
            if shown {
                cancelScrubInteraction()
                model.hidePlayerProgress()
                focused = .playback
            } else {
                restorePlaybackFocus()
            }
        }
    }

    private var ambientCoverURL: URL? {
        if model.selectedChannel == .live {
            return model.currentLiveRoom?.cover.flatMap(URL.init(string:))
        }
        guard model.isFeedContentVisible else { return nil }
        return model.current?.coverURL
    }

    private var videoGravity: AVLayerVideoGravity {
        switch ShortsVideoPresentationPolicy.presentation(
            authorDetailVisible: showAuthor
        ) {
        case .fitCompleteFrame:
            return .resizeAspect
        case .fillAuthorBackdrop:
            return .resizeAspectFill
        }
    }

    @ViewBuilder
    private func feedChrome(_ item: FeedItem) -> some View {
        ZStack {
            GeometryReader { proxy in
                ZStack {
                    VStack {
                        Spacer()
                        HStack {
                            metadata(item)
                                .frame(
                                    maxWidth: min(
                                        920,
                                        proxy.size.width * 0.60
                                    ),
                                    alignment: .leading
                                )
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, TVDesign.videoOverlayInset)
                        .padding(
                            .top,
                            TVPlaybackChromeMetrics.metadataTopPadding
                        )
                        .padding(.bottom, TVDesign.safeAreaInset)
                        .frame(
                            maxWidth: .infinity,
                            alignment: .leading
                        )
                        .offset(
                            y: model.progressVisible
                                ? -TVPlaybackChromeMetrics.metadataProgressLift
                                : 0
                        )
                        .animation(
                            reduceMotion
                                ? nil
                                : .easeInOut(duration: 0.2),
                            value: model.progressVisible
                        )
                    }

                    actionRail(item)
                        .id(actionRailGeneration)
                        .frame(width: TVDesign.actionRailWidth)
                        .padding(.trailing, TVDesign.videoOverlayInset)
                        .padding(.bottom, 178)
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity,
                            alignment: .bottomTrailing
                        )

                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if model.progressVisible {
                progressChrome(item)
                    .transition(
                        .opacity.combined(with: .scale(scale: 0.985))
                    )
            }
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.18),
            value: model.progressVisible
        )
    }

    private var playbackFocusSurface: some View {
        Button(action: activateCurrentContent) {
            Color.clear
                .contentShape(Rectangle())
        }
        .buttonStyle(TVPlaybackFocusButtonStyle())
        .focused($focused, equals: .playback)
        .id(playbackFocusSurfaceGeneration)
        .prefersDefaultFocus(
            prefersDefaultFocus && !showAuthor,
            in: preferredFocusNamespace
        )
        .onMoveCommand(perform: handlePlaybackSurfaceMove)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .accessibilityLabel("短视频画面")
        .accessibilityValue(
            [
                model.current?.desc,
                model.isPlaying ? "播放中" : "已暂停"
            ]
            .compactMap { $0 }
            .joined(separator: "，")
        )
        .accessibilityHint(playbackAccessibilityHint)
        .accessibilityIdentifier("doutv.playback")
    }

    private func metadata(_ item: FeedItem) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("@\(item.author.name)")
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .foregroundStyle(.white)

            Text(item.desc)
                .font(.system(size: TVDesign.itemTitleSize, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(3)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .shadow(color: .black.opacity(0.7), radius: 8, y: 3)
                .accessibilityIdentifier("doutv.title")

            HStack(spacing: 18) {
                Label(
                    item.music.isEmpty ? "原声" : item.music,
                    systemImage: "music.note"
                )
                    .lineLimit(1)
                    .accessibilityIdentifier("doutv.music")
                if item.isAd == true {
                    Text("广告")
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.16), in: Capsule())
                }
            }
            .font(.system(size: TVDesign.secondarySize, weight: .medium))
            .foregroundStyle(TVDesign.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 2)
        .shadow(color: .black.opacity(0.72), radius: 10, y: 4)
    }

    private func actionRail(_ item: FeedItem) -> some View {
        VStack(spacing: TVDesign.controlSpacing) {
            authorButton(item)

            actionButton(
                title: FeedFormatting.compactCount(item.stats.digg + (isLiked ? 1 : 0)),
                symbol: isLiked ? "heart.fill" : "heart",
                tint: isLiked ? TVDesign.accent : .white,
                identifier: "doutv.action.like",
                focusTarget: .like,
                accessibilityLabel: isLiked
                    ? "取消点赞，\(FeedFormatting.compactCount(item.stats.digg + 1)) 个赞"
                    : "点赞，\(FeedFormatting.compactCount(item.stats.digg)) 个赞"
            ) {
                if model.isLoggedIn {
                    model.toggleLike()
                } else {
                    showLogin = true
                }
            }

            actionButton(
                title: FeedFormatting.compactCount(item.stats.collect + (isCollected ? 1 : 0)),
                symbol: isCollected ? "bookmark.fill" : "bookmark",
                tint: isCollected ? Color.yellow : .white,
                identifier: "doutv.action.collect",
                focusTarget: .collect,
                accessibilityLabel: isCollected ? "取消收藏" : "收藏"
            ) {
                if model.isLoggedIn {
                    model.toggleCollect()
                } else {
                    showLogin = true
                }
            }

            actionButton(
                title: FeedFormatting.compactCount(item.stats.comment),
                symbol: "text.bubble.fill",
                tint: .white,
                identifier: "doutv.action.comments",
                focusTarget: .comments,
                accessibilityLabel: "评论，\(FeedFormatting.compactCount(item.stats.comment)) 条"
            ) {
                presentCommentsPanel()
                Task { await model.loadComments() }
            }

            actionButton(
                title: "更多",
                symbol: "ellipsis",
                tint: .white,
                identifier: "doutv.action.more",
                focusTarget: .more,
                accessibilityLabel: "更多播放操作"
            ) {
                presentMorePanel()
            }
        }
        .padding(.vertical, 8)
        .focusSection()
    }

    private func authorButton(_ item: FeedItem) -> some View {
        Button {
            openAuthorPanel(item)
        } label: {
            TVRemoteImage(
                url: item.author.avatar.flatMap(URL.init(string:)),
                loadedAccessibilityIdentifier: "doutv.action.author.image"
            ) {
                Circle()
                    .fill(.white.opacity(0.16))
                    .overlay {
                        Text(String(item.author.name.prefix(1)))
                            .font(.system(size: 26, weight: .bold))
                            .accessibilityIdentifier(
                                "doutv.action.author.initial"
                            )
                    }
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.white.opacity(0.72), lineWidth: 2)
            }
            .foregroundStyle(.white)
            .frame(width: TVDesign.actionRailWidth, alignment: .center)
            .frame(minHeight: TVDesign.actionRailTargetHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(TVRemoteLikeButtonStyle())
        .focused($focused, equals: .author)
        .onMoveCommand { direction in
            handleActionRailMove(from: .author, direction: direction)
        }
        .onExitCommand(perform: handleActionRailMenu)
        .accessibilityLabel("\(item.author.name) 的头像，按下查看作者详情")
        .accessibilityIdentifier("doutv.action.author")
    }

    private func actionButton(
        title: String,
        symbol: String,
        tint: Color,
        identifier: String,
        focusTarget: TVFocusTarget,
        accessibilityLabel: String,
        buttonWidth: CGFloat = TVDesign.actionRailWidth,
        minHeight: CGFloat = TVDesign.actionRailTargetHeight,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 56, height: 56)
                    .background(Color.black.opacity(0.34), in: Circle())
                    .overlay {
                        Circle().stroke(Color.white.opacity(0.16), lineWidth: 1)
                    }
                Text(title)
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(width: buttonWidth, alignment: .center)
            .frame(minHeight: minHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(TVRemoteLikeButtonStyle())
        .focused($focused, equals: focusTarget)
        .onMoveCommand { direction in
            handleActionRailMove(from: focusTarget, direction: direction)
        }
        .onExitCommand(perform: handleActionRailMenu)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }

    private func progressChrome(_ item: FeedItem) -> some View {
        let playbackDuration = model.playback.duration
        let total = playbackDuration.isFinite && playbackDuration > 0
            ? playbackDuration
            : item.duration
        let displayedTime = model.playback.displayTime
        let progress = total > 0
            ? min(max(displayedTime / total, 0), 1)
            : model.progress
        let bufferedProgress = total > 0
            ? min(
                max(
                    max(model.playback.bufferedTime, displayedTime) / total,
                    progress
                ),
                1
            )
            : progress
        let isProgressFocused = focused == .progress
        let transportPhase = model.playback.transportPhase
        let isSeeking = transportPhase == .seeking
            || transportPhase == .settling
        let statusText = isSeeking
            ? "定位中"
            : (model.isPlaying ? "播放中" : "已暂停")
        return VStack(spacing: 0) {
            Spacer(minLength: 0)

            VStack(spacing: TVProgressChromeMetrics.statusSpacing) {
                GeometryReader { proxy in
                    let trackWidth = max(
                        proxy.size.width
                            - TVProgressChromeMetrics.trackHorizontalInset * 2,
                        0
                    )
                    let trackHeight = isProgressFocused
                        ? TVProgressChromeMetrics.focusedTrackHeight
                        : TVProgressChromeMetrics.trackHeight
                    let thumbLeading = min(
                        max(
                            trackWidth * progress
                                - TVProgressChromeMetrics.thumbSize / 2,
                            0
                        ),
                        max(
                            trackWidth
                                - TVProgressChromeMetrics.thumbSize,
                            0
                        )
                    )

                    Button(action: {}) {
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(TVProgressChromeStyle.trackBackground)
                                .frame(width: trackWidth, height: trackHeight)
                            Capsule()
                                .fill(TVProgressChromeStyle.buffered)
                                .frame(
                                    width: trackWidth * bufferedProgress,
                                    height: trackHeight
                                )
                            Capsule()
                                .fill(TVProgressChromeStyle.elapsed)
                                .frame(
                                    width: trackWidth * progress,
                                    height: trackHeight
                                )
                            Circle()
                                .fill(TVProgressChromeStyle.thumb)
                                .frame(
                                    width: TVProgressChromeMetrics.thumbSize,
                                    height: TVProgressChromeMetrics.thumbSize
                                )
                                .offset(x: thumbLeading)
                                .shadow(
                                    color: .black.opacity(0.48),
                                    radius: 7,
                                    y: 2
                                )
                                .shadow(
                                    color: isProgressFocused
                                        ? .white.opacity(0.34)
                                        : .clear,
                                    radius: 8
                                )
                        }
                        .frame(
                            width: trackWidth,
                            height: TVProgressChromeMetrics.focusedTrackHeight
                        )
                        .padding(
                            .horizontal,
                            TVProgressChromeMetrics.trackHorizontalInset
                        )
                        .padding(
                            .vertical,
                            TVProgressChromeMetrics.trackVerticalInset
                        )
                        .frame(maxWidth: .infinity)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(TVProgressFocusButtonStyle())
                    .focused($focused, equals: .progress)
                    .onMoveCommand(perform: handleProgressMove)
                    .onAppear {
                        progressTrackWidth = trackWidth
                    }
                    .onChange(of: trackWidth) { _, width in
                        progressTrackWidth = width
                    }
                    .accessibilityLabel("播放进度 \(Int(progress * 100))%")
                    .accessibilityValue(
                        "\(FeedFormatting.duration(displayedTime))，" +
                        statusText
                    )
                    .accessibilityHint(
                        "左右立即快退或快进，长按连续加速定位；" +
                        "触摸面横向拖动并松手定位。上下键保持在进度条"
                    )
                    .accessibilityIdentifier("doutv.progress")
                }
                .padding(
                    .horizontal,
                    TVProgressChromeMetrics.trackContainerHorizontalInset
                )
                .frame(height: TVProgressChromeMetrics.frameHeight)

                HStack(spacing: 12) {
                    Image(
                        systemName: isSeeking
                            ? "arrow.left.arrow.right"
                            : (model.playback.playbackError != nil
                            ? "exclamationmark.triangle.fill"
                            : (model.isPlaying ? "pause.fill" : "play.fill"))
                    )
                    .font(.system(size: 23, weight: .semibold))
                    .frame(
                        width: TVProgressChromeMetrics.statusIconWidth,
                        alignment: .center
                    )
                    Text(statusText)
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .semibold
                            )
                        )
                        .lineLimit(1)
                        .frame(
                            width: TVProgressChromeMetrics.statusTextWidth,
                            alignment: .leading
                        )
                        .accessibilityIdentifier("doutv.progress.status")
                    Text(FeedFormatting.duration(displayedTime))
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(
                            width: TVProgressChromeMetrics.timeWidth,
                            alignment: .leading
                        )
                        .accessibilityIdentifier("doutv.progress.current-time")
                    Spacer()
                    Text(FeedFormatting.duration(total))
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(
                            width: TVProgressChromeMetrics.timeWidth,
                            alignment: .trailing
                        )
                }
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .monospacedDigit()
                .frame(height: TVProgressChromeMetrics.statusRowHeight)
                .padding(
                    .horizontal,
                    TVProgressChromeMetrics.statusHorizontalInset
                )
            }
            .padding(.bottom, TVProgressChromeMetrics.bottomPadding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(alignment: .bottom) {
            LinearGradient(
                colors: [.clear, .black.opacity(0.58)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 220)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }

    private var loadingView: some View {
        ProgressView()
            .controlSize(.large)
            .tint(.white)
            .accessibilityLabel("正在加载推荐")
            .accessibilityIdentifier("doutv.loading")
    }

    private var bufferingBadge: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(.white)
            Text("正在加载视频")
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
        }
        .padding(.horizontal, 34)
        .padding(.vertical, 26)
        .tvFrostedPanel(
            shape: AnyShape(
                RoundedRectangle(
                    cornerRadius: 26,
                    style: .continuous
                )
            ),
            elevated: true
        )
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在加载视频")
        .accessibilityIdentifier("doutv.playback.buffering")
    }

    private func playbackFailureView(_ message: String) -> some View {
        VStack(spacing: 22) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48, weight: .semibold))
                .foregroundStyle(.orange)
            Text("当前视频无法播放")
                .font(.system(size: TVDesign.titleSize, weight: .bold))
            Text(message)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .frame(maxWidth: 720)

            HStack(spacing: 16) {
                Button("重试") {
                    model.primaryPlaybackAction()
                    playbackRecoveryFocused = nil
                }
                .buttonStyle(TVFocusableCapsuleStyle())
                .focused($playbackRecoveryFocused, equals: .retry)
                .accessibilityIdentifier("doutv.playback.retry")

                Button("下一条") {
                    playbackRecoveryFocused = nil
                    advanceShort(.next)
                }
                .buttonStyle(TVFocusableCapsuleStyle())
                .focused($playbackRecoveryFocused, equals: .next)
                .accessibilityIdentifier("doutv.playback.next")
            }
        }
        .padding(44)
        .tvFrostedPanel(
            shape: TVDesign.floatingPageShape,
            elevated: true
        )
        .focusSection()
        .defaultFocus($playbackRecoveryFocused, .retry)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.playback.failure")
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 26) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(TVDesign.secondaryText)
            Text("暂时无法加载推荐")
                .font(.system(size: TVDesign.titleSize, weight: .bold))
            Text(message)
                .font(.system(size: TVDesign.bodySize, weight: .regular))
                .foregroundStyle(TVDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
            HStack(spacing: 18) {
                Button("重试") {
                    Task { await model.retry() }
                }
                .buttonStyle(TVFocusableCapsuleStyle())
                .focused($feedErrorFocused)
                .accessibilityIdentifier("doutv.retry")
            }
        }
        .padding(58)
        .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
        .onAppear {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(80))
                guard !sidePanelVisible, !navigationVisible else {
                    return
                }
                feedErrorFocused = true
            }
        }
    }

    private func channelMessageView(_ message: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: model.selectedChannel == .live ? "dot.radiowaves.left.and.right" : "person.2.fill")
                .font(.system(size: 42, weight: .light))
            Text(message)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(TVDesign.secondaryText)
                .frame(maxWidth: 700)
            HStack(spacing: 16) {
                if model.requiresFollowingLogin {
                    Button("登录抖音") {
                        showLogin = true
                    }
                    .buttonStyle(TVFocusableCapsuleStyle())
                    .focused($channelActionFocused)
                    .accessibilityIdentifier("doutv.channel.login")
                } else if model.selectedChannel == .following {
                    Button("重试") {
                        Task { await model.retryFollowing() }
                    }
                    .buttonStyle(TVFocusableCapsuleStyle())
                    .focused($channelActionFocused)
                    .accessibilityIdentifier("doutv.channel.retry")
                }

                if model.selectedChannel == .following {
                    Button("返回推荐") {
                        onOpenRecommendations()
                    }
                    .buttonStyle(TVFocusableCapsuleStyle())
                    .accessibilityIdentifier("doutv.channel.recommended")
                }
            }
        }
        .padding(52)
        .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
    }

    private func toastView(_ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background {
                    TVAdaptiveGlassFill(shape: Capsule())
                }
                .padding(.bottom, TVDesign.safeAreaInset)
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("doutv.toast")
    }

    private func progressHintView(_ text: String) -> some View {
        VStack {
            Text(text)
                .font(
                    .system(
                        size: TVDesign.secondarySize,
                        weight: .semibold
                    )
                )
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background {
                    TVAdaptiveGlassFill(shape: Capsule())
                }
                .padding(.top, TVDesign.topInset)
                .accessibilityLabel(text)
                .accessibilityIdentifier("doutv.progress.hint")
            Spacer()
        }
    }

    private func seekFeedbackView(_ text: String) -> some View {
        VStack(spacing: 10) {
            Image(
                systemName: text.hasPrefix("快退")
                    ? "gobackward"
                    : (text.hasPrefix("快进") ? "goforward" : "arrow.left.and.right")
            )
                .font(.system(size: 42, weight: .semibold))
            Text(text)
                .font(.system(size: 25, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 34)
        .padding(.vertical, 24)
        .tvFrostedPanel(
            shape: AnyShape(
                RoundedRectangle(
                    cornerRadius: 24,
                    style: .continuous
                )
            ),
            elevated: true
        )
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("doutv.seek.feedback")
    }

    private var channelLoadingBadge: some View {
        VStack {
            HStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                Text(model.selectedChannel == .live ? "正在进入直播" : "正在加载关注流")
            }
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background {
                TVAdaptiveGlassFill(shape: Capsule())
            }
            .padding(.top, 122)
            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("doutv.channel.loading")
    }

    private var refreshStatusBadge: some View {
        VStack {
            HStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                Text("正在刷新视频")
            }
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .tvFrostedPanel(
                shape: AnyShape(Capsule()),
                elevated: true
            )
            .padding(.top, TVDesign.topInset)
            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在刷新视频")
        .accessibilityIdentifier("doutv.refresh.status")
    }

    private func paginationBadge(
        text: String,
        identifier: String
    ) -> some View {
        VStack {
            HStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                Text(text)
            }
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .tvFrostedPanel(
                shape: AnyShape(Capsule()),
                elevated: true
            )
            .padding(.top, TVDesign.topInset)
            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private var playbackFeedbackLayer: some View {
        if let playbackFeedback, !sidePanelVisible {
            VStack(spacing: 12) {
                Image(systemName: playbackFeedback.symbol)
                    .font(.system(size: 46, weight: .semibold))
                Text(playbackFeedback.title)
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 38)
            .padding(.vertical, 26)
            .tvFrostedPanel(
                shape: AnyShape(
                    RoundedRectangle(
                        cornerRadius: 26,
                        style: .continuous
                    )
                ),
                elevated: true
            )
            .transition(.scale(scale: 0.94).combined(with: .opacity))
            .zIndex(5)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(playbackFeedback.title)
            .accessibilityIdentifier("doutv.playback.state")
        }
    }

    private var isLiked: Bool {
        model.current.map { model.liked.contains($0.id) } ?? false
    }

    private var isCollected: Bool {
        model.current.map { model.collected.contains($0.id) } ?? false
    }

    private var sidePanelVisible: Bool {
        showComments || showMore || (showAuthor && authorPanelInputActive)
    }

    private var canStartAuthorSwipe: Bool {
        !model.progressVisible
            && focused == .playback
            && !showComments
            && !showAuthor
            && !showMore
            && !showLogin
            && !navigationVisible
            && !isInitialLoading
            && model.current != nil
            && model.playback.playbackError == nil
    }

    private var hiddenAuthorPanelOffset: CGFloat {
        TVDesign.trailingPanelWidth
            + TVDesign.trailingPanelScreenInset
    }

    private var playbackAccessibilityHint: String {
        if presentationMode == .authorPlayback {
            return "上下只切换该作者的作品，左键打开作者页，右键进入右侧操作按钮；按选择键打开进度条。进度条左右立即定位、长按连续加速，上下键保持在进度条。菜单键先返回视频，再次按下返回作者详情"
        }
        if presentationMode == .queuePlayback {
            return "上下只切换当前来源队列中的作品，左键打开作者页，右键进入右侧操作按钮；按选择键打开进度条。菜单键先返回视频，再次按下返回来源页面"
        }
        return "上下切换视频，左键或向左滑动打开作者页，右键进入右侧操作按钮；按选择键打开进度条。进度条左右立即定位、长按连续加速，上下键保持在进度条。点按播放暂停键切换播放，快速双击刷新当前视频流，菜单键先返回视频"
    }

    private func restorePlaybackFocus() {
        if model.playback.playbackError != nil {
            requestPlaybackRecoveryFocus()
        } else {
            focused = nil
            model.hidePlayerProgress()
            playbackFocusSurfaceGeneration &+= 1
            requestFeedFocus(preferProgressWhenVisible: false)
        }
    }

    private func restoreStableFocusAfterCover() {
        feedFocusRequestGeneration &+= 1
        let generation = feedFocusRequestGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard
                generation == feedFocusRequestGeneration,
                routeAllowsPlaybackFocus,
                !sidePanelVisible,
                !showLogin,
                !navigationVisible
            else {
                return
            }
            guard model.isFeedContentVisible else {
                requestFeedFocus(preferProgressWhenVisible: false)
                return
            }
            let target = lastStablePlaybackFocus == .progress
                ? TVFocusTarget.playback
                : lastStablePlaybackFocus
            focused = target
            resetFocus(in: preferredFocusNamespace)
        }
    }

    private func requestFeedFocus(
        preferProgressWhenVisible: Bool = false
    ) {
        guard routeAllowsPlaybackFocus else { return }
        feedFocusRequestGeneration &+= 1
        let generation = feedFocusRequestGeneration
        if model.playback.playbackError != nil {
            requestPlaybackRecoveryFocus()
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            for _ in 0..<16
            where !routeAllowsPlaybackFocus
                || sidePanelVisible
                || showLogin
                || navigationVisible {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard
                generation == feedFocusRequestGeneration,
                routeAllowsPlaybackFocus,
                !sidePanelVisible,
                !showLogin,
                !navigationVisible,
                model.playback.playbackError == nil
            else {
                return
            }
            if showsStartupPage {
                channelActionFocused = false
                focused = .playback
                resetFocus(in: preferredFocusNamespace)
                return
            }
            if let focused, isActionRailTarget(focused) {
                return
            }
            if model.isFeedContentVisible {
                if !hasEstablishedInitialPlaybackFocus {
                    focused = nil
                    playbackFocusSurfaceGeneration &+= 1
                    try? await Task.sleep(for: .milliseconds(60))
                    guard
                        generation == feedFocusRequestGeneration,
                        routeAllowsPlaybackFocus,
                        !sidePanelVisible,
                        !showLogin,
                        !navigationVisible
                    else {
                        return
                    }
                    hasEstablishedInitialPlaybackFocus = true
                }
                focused = preferProgressWhenVisible && model.progressVisible
                    ? .progress
                    : .playback
                channelActionFocused = false
            } else if model.channelMessage != nil {
                focused = .playback
                channelActionFocused = true
            }
            resetFocus(in: preferredFocusNamespace)
        }
    }

    private var routeAllowsPlaybackFocus: Bool {
        switch presentationMode {
        case .authorPlayback:
            if let routeIsActiveOverride {
                return routeIsActiveOverride
            }
            guard let token = model.authorPlaybackContext?.routeToken else {
                return false
            }
            return model.isFocusRouteInstanceActive(token.instanceID)
        case .queuePlayback:
            if let routeIsActiveOverride {
                return routeIsActiveOverride
            }
            guard let token = model.queuePlaybackContext?.routeToken else {
                return false
            }
            return model.isFocusRouteInstanceActive(token.instanceID)
        case .feed:
            return model.activeRouteID?.hasPrefix("route.root.") == true
        }
    }

    private func updateActiveRouteFocus(_ target: TVFocusTarget) {
        guard routeIsActiveOverride == nil else {
            onRouteFocusChanged?(target)
            return
        }
        switch presentationMode {
        case .authorPlayback:
            guard let contextToken =
                    model.authorPlaybackContext?.routeToken,
                  let token = model.activeRouteToken(
                    for: contextToken.instanceID
                  )
            else {
                return
            }
            model.updateActiveRouteFocus(
                for: token,
                controlID: target == .playback
                    ? "video"
                    : String(describing: target)
            )
        case .queuePlayback:
            guard let contextToken =
                    model.queuePlaybackContext?.routeToken,
                  let token = model.activeRouteToken(
                    for: contextToken.instanceID
                  )
            else {
                return
            }
            model.updateActiveRouteFocus(
                for: token,
                controlID: target == .playback
                    ? "video"
                    : String(describing: target)
            )
        case .feed:
            onRouteFocusChanged?(target)
        }
    }

    private func scheduleBufferingIndicator(_ buffering: Bool) {
        bufferingIndicatorTask?.cancel()
        bufferingIndicatorTask = nil
        guard buffering, model.playback.playbackError == nil else {
            withAnimation(.easeOut(duration: 0.14)) {
                showBufferingIndicator = false
            }
            return
        }
        bufferingIndicatorTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard
                !Task.isCancelled,
                model.playback.isBuffering,
                model.playback.playbackError == nil
            else {
                return
            }
            withAnimation(.easeOut(duration: 0.14)) {
                showBufferingIndicator = true
            }
        }
    }

    private func handlePlaybackErrorChange(_ error: String?) {
        guard error != nil else {
            playbackRecoveryFocused = nil
            if !sidePanelVisible {
                requestFeedFocus()
            }
            return
        }
        bufferingIndicatorTask?.cancel()
        showBufferingIndicator = false
        focused = .playback
        model.hidePlayerProgress()
        requestPlaybackRecoveryFocus()
    }

    private func requestPlaybackRecoveryFocus() {
        guard
            model.playback.playbackError != nil,
            !sidePanelVisible,
            !showLogin,
            !navigationVisible
        else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard
                model.playback.playbackError != nil,
                !sidePanelVisible,
                !showLogin,
                !navigationVisible
            else {
                return
            }
            playbackRecoveryFocused = .retry
            resetFocus(in: preferredFocusNamespace)
        }
    }

    private func handlePlayPauseCommand() {
        guard
            model.current != nil,
            model.playback.playbackError == nil
        else {
            return
        }
        let action = playPauseRouter.action(
            forPressAt: ProcessInfo.processInfo.systemUptime
        )
        switch action {
        case .togglePlayback:
            model.togglePlayback()
            showPlaybackFeedback(
                model.isPlaying
                    ? PlaybackFeedback(
                        symbol: "play.fill",
                        title: "正在播放"
                    )
                    : PlaybackFeedback(
                        symbol: "pause.fill",
                        title: "已暂停"
                    )
            )
        case .refreshRecommendations:
            // The first press already toggled playback. Restore it before a
            // double press is interpreted as refresh rather than play/pause.
            model.togglePlayback()
            clearPlaybackFeedback()
            Task {
                await model.refreshCurrentPlaybackPage()
            }
        }
    }

    private func clearPlaybackFeedback() {
        playbackFeedbackTask?.cancel()
        playbackFeedbackTask = nil
        withAnimation(.easeIn(duration: 0.12)) {
            playbackFeedback = nil
        }
    }

    private func showPlaybackFeedback(_ feedback: PlaybackFeedback) {
        playbackFeedbackTask?.cancel()
        withAnimation(.easeOut(duration: 0.12)) {
            playbackFeedback = feedback
        }
        playbackFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(2_400))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.16)) {
                playbackFeedback = nil
            }
        }
    }

    private func activateCurrentContent() {
        guard model.current != nil else { return }
        revealPlaybackControls()
    }

    private func revealPlaybackControls() {
        guard !model.progressVisible else { return }
        clearProgressHint()
        model.showPlayerProgress(pausingPlayback: true)
        focused = .progress
        progressFocusTask?.cancel()
        progressFocusTask = Task { @MainActor in
            await Task.yield()
            guard
                !Task.isCancelled,
                model.progressVisible,
                !sidePanelVisible,
                !showLogin,
                !navigationVisible,
                focused == nil
                    || focused == .playback
                    || focused == .progress
            else {
                return
            }
            focused = .progress
            progressFocusTask = nil
        }
    }

    private func returnToVideo(showHint: Bool) {
        progressFocusTask?.cancel()
        progressFocusTask = nil
        cancelScrubInteraction()
        model.hidePlayerProgress()
        focused = .playback
        if showHint {
            showProgressHint()
        }
    }

    private func handleActionRailMenu() {
        blockNavigationReopen()
        returnToVideo(showHint: true)
    }

    private func autoHideProgress() {
        guard
            model.progressVisible,
            model.playback.isPlaying,
            focused == .progress || focused == .playback,
            !progressTouchActive,
            activeHoldDirection == nil,
            !model.playback.isTransportBusy,
            !sidePanelVisible,
            !showLogin,
            !navigationVisible
        else {
            return
        }
        cancelScrubInteraction()
        progressFocusTask?.cancel()
        progressFocusTask = nil
        focused = .playback
        Task { @MainActor in
            await Task.yield()
            guard
                model.progressVisible,
                model.playback.isPlaying
            else {
                return
            }
            model.hidePlayerProgress()
            showProgressHint()
        }
    }

    private func showProgressHint() {
        progressHintTask?.cancel()
        withAnimation(.easeOut(duration: 0.12)) {
            progressHint = "上下键切换视频"
        }
        progressHintTask = Task { @MainActor in
            let milliseconds = Int(
                ShortsProgressTiming.hintSeconds * 1_000
            )
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled else { return }
            clearProgressHint()
        }
    }

    private func clearProgressHint() {
        progressHintTask?.cancel()
        progressHintTask = nil
        withAnimation(.easeIn(duration: 0.14)) {
            progressHint = nil
        }
    }

    private func handleProgressMove(_ direction: MoveCommandDirection) {
        guard !progressTouchActive else { return }
        switch direction {
        case .left:
            focused = .progress
            seekImmediately(.previous)
        case .right:
            focused = .progress
            seekImmediately(.next)
        case .up, .down:
            // Explicit product exception: the timeline consumes vertical
            // presses so it cannot page the video or route into the rail.
            focused = .progress
        @unknown default:
            break
        }
    }

    private func handleWindowPanBegan() {
        if model.progressVisible,
           focused == .progress,
           !progressTouchActive,
           !showComments,
           !showAuthor,
           !showMore,
           !showLogin,
           model.playback.playbackError == nil {
            handleProgressPanBegan()
        } else if canStartAuthorSwipe {
            authorPanInFlight = true
        }
    }

    private func handleWindowPanChanged(_ translation: CGPoint) {
        if progressTouchActive {
            handleProgressPanChanged(translation.x)
            return
        }
        guard authorPanInFlight else { return }
        authorSwipeChanged(to: translation)
    }

    private func handleWindowPanEnded(
        _ commit: Bool,
        _ translation: CGPoint,
        _ velocity: CGPoint
    ) {
        if progressTouchActive {
            handleProgressPanEnded(commit: commit)
            return
        }
        guard authorPanInFlight else { return }
        authorPanInFlight = false
        guard authorPanelSwiping else { return }
        let decision = commit
            ? TVAuthorSwipePolicy.end(
                translationX: Double(translation.x),
                translationY: Double(translation.y),
                velocityX: Double(velocity.x),
                velocityY: Double(velocity.y)
            )
            : .cancel
        if decision == .commit {
            finishAuthorSwipe()
        } else {
            cancelAuthorSwipe()
        }
    }

    private func authorSwipeChanged(to translation: CGPoint) {
        let decision = TVAuthorSwipePolicy.update(
            isTracking: authorPanelSwiping,
            translationX: Double(translation.x),
            translationY: Double(translation.y)
        )
        switch decision {
        case .ignore:
            return
        case .preview:
            if !authorPanelSwiping {
                guard let item = model.current else { return }
                model.hidePlayerProgress()
                prepareAuthorPanel(item)
                authorSwipeItemID = item.id
                authorPanelInputActive = false
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    showAuthor = true
                }
                beginAuthorPanelEntranceWait()
                authorPanelSwiping = true
            }
            authorPanelMotion.offset = max(
                0,
                hiddenAuthorPanelOffset + min(0, translation.x)
            )
        case .cancel:
            authorPanelMotion.offset = hiddenAuthorPanelOffset
        case .commit:
            break
        }
    }

    private func finishAuthorSwipe() {
        leftSwipeAbsorbUntil = ProcessInfo.processInfo.systemUptime + 0.45
        authorPanelSwiping = false
        authorPanelInputActive = true
        guard !authorPanelEntrancePending else { return }
        if reduceMotion {
            authorPanelMotion.offset = 0
        } else {
            withAnimation(.easeOut(duration: 0.24)) {
                authorPanelMotion.offset = 0
            }
        }
    }

    private func cancelAuthorSwipe() {
        authorPanelSwiping = false
        authorPanelInputActive = false
        authorPanelEntrancePending = false
        authorPanelEntranceFallbackTask?.cancel()
        authorPanelEntranceFallbackTask = nil
        let generationID = authorSwipeItemID
        if reduceMotion {
            authorPanelMotion.offset = hiddenAuthorPanelOffset
            showAuthor = false
            authorSwipeItemID = nil
            return
        }
        withAnimation(.easeOut(duration: 0.18)) {
            authorPanelMotion.offset = hiddenAuthorPanelOffset
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(190))
            guard
                !authorPanelInputActive,
                !authorPanelSwiping,
                authorSwipeItemID == generationID
            else {
                return
            }
            showAuthor = false
            authorSwipeItemID = nil
            focused = .playback
        }
    }

    private func handleProgressPanBegan() {
        guard model.progressVisible, focused == .progress else { return }
        // Match QvPlayer's web transport: dragging previews the value and
        // commits one absolute seek only after the gesture ends. Preview
        // seeks are coalesced by PlaybackController.
        progressTouchActive = true
        progressPanStartTime = model.playback.displayTime
        holdCycleTask?.cancel()
        activeHoldDirection = nil
        seekFeedbackTask?.cancel()
        seekFeedbackTask = nil
        seekFeedback = "拖动定位"
        model.playerProgressInteractionDidBegin()
        model.beginInteractiveProgressScrub()
    }

    private func handleProgressPanChanged(_ translation: CGFloat) {
        guard
            progressTouchActive,
            model.progressVisible,
            focused == .progress,
            progressTrackWidth > 0
        else {
            return
        }
        let playbackDuration = model.playback.duration
        let duration = playbackDuration.isFinite && playbackDuration > 0
            ? playbackDuration
            : (model.current?.duration ?? 0)
        guard duration.isFinite, duration > 0, let progressPanStartTime else {
            return
        }
        let targetTime = PlaybackScrubber.seekTarget(
            startTime: progressPanStartTime,
            horizontalTranslation: Double(translation),
            trackWidth: Double(progressTrackWidth),
            duration: duration
        )
        model.playback.updateInteractiveScrub(to: targetTime)
        model.previewProgressSeek(to: targetTime)
        focused = .progress
        let prefix = targetTime < progressPanStartTime
            ? "快退"
            : "快进"
        seekFeedback = "\(prefix) · \(FeedFormatting.duration(targetTime))"
    }

    private func handleProgressPanEnded(commit: Bool) {
        guard progressTouchActive else { return }
        let targetTime = model.playback.displayTime
        let startTime = progressPanStartTime
        progressTouchActive = false
        progressPanStartTime = nil
        focused = .progress
        guard
            commit,
            let startTime,
            PlaybackScrubber.shouldCommit(
                startTime: startTime,
                targetTime: targetTime
            )
        else {
            model.cancelInteractiveProgressScrub()
            model.playerProgressInteractionDidEnd()
            scheduleSeekFeedbackClear(after: 0.25)
            return
        }
        model.commitInteractiveProgressScrub(to: targetTime)
        scheduleSeekFeedbackClear(after: 0.75)
    }

    private func handleMenuExit() {
        if showsStartupPage {
            focused = .playback
            blockNavigationReopen()
            return
        }
        if showMore {
            closeMorePanel()
            return
        }
        if showComments {
            blockNavigationReopen()
            closeCommentsPanel()
            return
        }
        if showAuthor {
            closeAuthorPanel()
            return
        }
        if model.progressVisible {
            blockNavigationReopen()
            returnToVideo(showHint: true)
            return
        }
        if focused == .author
            || focused == .like
            || focused == .collect
            || focused == .comments
            || focused == .more {
            blockNavigationReopen()
            returnToVideo(showHint: true)
            return
        }
        if presentationMode == .authorPlayback
            || presentationMode == .queuePlayback {
            guard ProcessInfo.processInfo.systemUptime
                >= navigationReopenBlockedUntil
            else {
                return
            }
            onExitRoot?()
            return
        }
        if model.playback.playbackError != nil {
            onShowNavigation()
            return
        }
        guard ProcessInfo.processInfo.systemUptime >= navigationReopenBlockedUntil else {
            return
        }
        onShowNavigation()
    }

    private func blockNavigationReopen(
        for duration: TimeInterval = TVDesign.menuCloseGuardDuration
    ) {
        navigationReopenBlockedUntil =
            ProcessInfo.processInfo.systemUptime + duration
    }

    private func openAuthorPanel(_ item: FeedItem) {
        model.pauseForInactivity()
        model.hidePlayerProgress()
        prepareAuthorPanel(item)
        let prewarmed = uiState.authorPanelCache.map {
            $0.authorKey == authorPanelPrewarmedAuthorKey
        } ?? false
        leftSwipeAbsorbUntil = ProcessInfo.processInfo.systemUptime + 0.45
        authorSwipeItemID = item.id
        authorPanelSwiping = false
        authorPanInFlight = false
        authorPanelMotion.offset = hiddenAuthorPanelOffset
        authorPanelInputActive = true
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            showAuthor = true
        }
        beginAuthorPanelEntranceWait()
        if prewarmed {
            DispatchQueue.main.async {
                authorPanelPositioningFinished()
            }
        }
    }

    private func authorPanelPositioningFinished() {
        guard authorPanelEntrancePending else { return }
        authorPanelEntrancePending = false
        authorPanelEntranceFallbackTask?.cancel()
        authorPanelEntranceFallbackTask = nil
        guard !authorPanelSwiping else { return }
        if reduceMotion {
            authorPanelMotion.offset = 0
        } else {
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.24)) {
                    authorPanelMotion.offset = 0
                }
            }
        }
    }

    private func beginAuthorPanelEntranceWait() {
        authorPanelEntrancePending = true
        authorPanelEntranceFallbackTask?.cancel()
        authorPanelEntranceFallbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_200))
            guard
                !Task.isCancelled,
                authorPanelEntrancePending,
                showAuthor
            else {
                return
            }
            authorPanelPositioningFinished()
        }
    }

    private func prepareAuthorPanel(_ item: FeedItem) {
        let wasPrewarmed = uiState.authorPanelCache.map {
            $0.matches(
                item,
                accountScope: model.currentAccountCacheScope
            ) && $0.authorKey == authorPanelPrewarmedAuthorKey
        } ?? false
        if !wasPrewarmed {
            prefetchAuthorPanelData(for: item, force: true)
            if let cache = uiState.authorPanelCache {
                prefetchAuthorPanelImages(
                    cache: cache,
                    item: item,
                    force: true
                )
            }
        }
        if uiState.authorPanelCache?.matches(
            item,
            accountScope: model.currentAccountCacheScope
        ) != true {
            let seed = model.authorPanelSeed(for: item)
            uiState.authorPanelCache = TVAuthorPanelCache(
                item: item,
                initialWorks: seed?.items ?? [],
                initialCursor: seed?.cursor ?? "0",
                initialHasMore: seed?.hasMore ?? false,
                profile: item.author.hasExtendedProfile
                    ? item.author.profile()
                    : nil,
                accountScope: model.currentAccountCacheScope,
                initialWorksComplete: presentationMode == .authorPlayback
            )
        } else if let cache = uiState.authorPanelCache,
                  let seed = model.authorPanelSeed(for: item) {
            cache.pager.merge(seed.items)
            if presentationMode == .authorPlayback {
                cache.pager.merge(
                    [],
                    cursor: seed.cursor,
                    hasMore: seed.hasMore
                )
            }
            cache.notifyChanged()
        }
        if authorPanelItem?.id != item.id {
            authorPanelItem = item
        }
        authorPanelActivation &+= 1
    }

    private func prewarmAuthorPanelView(for item: FeedItem) {
        guard
            !showAuthor,
            !showComments,
            !showMore,
            authorPanelPrefetchIsOwned
        else {
            return
        }
        prefetchAuthorPanelData(for: item)
        guard
            let cache = uiState.authorPanelCache,
            cache.matches(
                item,
                accountScope: model.currentAccountCacheScope
            )
        else {
            return
        }
        prefetchAuthorPanelImages(cache: cache, item: item)
        if let readyKey = authorPanelPrewarmedAuthorKey,
           readyKey != cache.authorKey {
            authorPanelPrewarmedAuthorKey = nil
        }
        if authorPanelItem?.id != item.id {
            authorPanelPrewarmedAuthorKey = nil
            authorPanelItem = item
        }
    }

    private func prefetchAuthorPanelData(
        for item: FeedItem,
        force: Bool = false
    ) {
        guard authorPanelPrefetchIsOwned else { return }
        guard
            force
                || (
                    !model.loading
                        && !(
                            model.playback.isPlaying
                                && model.playback.playbackError == nil
                                && (
                                    !model.playback.hasReadyMedia
                                        || model.playback.isBuffering
                                )
                        )
                )
        else {
            return
        }
        let cache: TVAuthorPanelCache
        if let existing = uiState.authorPanelCache,
           existing.matches(
               item,
               accountScope: model.currentAccountCacheScope
           ) {
            cache = existing
            if let seed = model.authorPanelSeed(for: item) {
                cache.pager.merge(seed.items)
                if presentationMode == .authorPlayback {
                    cache.pager.merge(
                        [],
                        cursor: seed.cursor,
                        hasMore: seed.hasMore
                    )
                }
                cache.notifyChanged()
            }
        } else {
            uiState.authorPanelCache?.worksPrefetchTask?.cancel()
            uiState.authorPanelCache?.profilePrefetchTask?.cancel()
            uiState.authorPanelCache?.imagePrefetchTask?.cancel()
            let seed = model.authorPanelSeed(for: item)
            cache = TVAuthorPanelCache(
                item: item,
                initialWorks: seed?.items ?? [],
                initialCursor: seed?.cursor ?? "0",
                initialHasMore: seed?.hasMore ?? false,
                profile: item.author.hasExtendedProfile
                    ? item.author.profile()
                    : nil,
                accountScope: model.currentAccountCacheScope,
                initialWorksComplete: presentationMode == .authorPlayback
            )
            uiState.authorPanelCache = cache
        }

        let now = Date()
        let worksCooldownElapsed =
            cache.worksRetryAfter.map { $0 <= now } ?? true
        if !cache.worksLoaded,
           cache.worksPrefetchTask == nil,
           force || worksCooldownElapsed {
            let requestedOwner = model.currentPreloadOwner
            cache.worksPrefetchGeneration &+= 1
            let worksGeneration = cache.worksPrefetchGeneration
            cache.worksPrefetchTask = Task { @MainActor [weak model, weak cache] in
                guard let model, let cache else { return }
                let page = try? await model.fetchAuthorWorks(
                    for: item,
                    cursor: "0"
                )
                guard
                    !Task.isCancelled,
                    worksGeneration == cache.worksPrefetchGeneration,
                    uiState.authorPanelCache === cache,
                    model.currentAccountCacheScope == cache.accountScope,
                    model.currentPreloadOwner == requestedOwner
                else {
                    if worksGeneration == cache.worksPrefetchGeneration {
                        cache.worksPrefetchTask = nil
                    }
                    return
                }
                guard let page else {
                    cache.worksRetryAfter =
                        Date().addingTimeInterval(30)
                    if worksGeneration == cache.worksPrefetchGeneration {
                        cache.worksPrefetchTask = nil
                    }
                    cache.notifyChanged()
                    return
                }
                cache.pager.accept(
                    FeedPage(
                        status: page.status,
                        items: page.items.filter {
                            item.author.matchesAuthor(of: $0)
                        },
                        hasMore: page.hasMore,
                        message: page.message,
                        cursor: page.cursor
                    )
                )
                cache.worksLoaded =
                    !cache.pager.items.isEmpty || !cache.pager.hasMore
                cache.worksRetryAfter = nil
                if cache.pager.items.isEmpty, !cache.pager.hasMore {
                    cache.errorMessage = "该作者暂时没有可播放作品"
                } else {
                    cache.errorMessage = nil
                }
                if worksGeneration == cache.worksPrefetchGeneration {
                    cache.worksPrefetchTask = nil
                }
                cache.notifyChanged()
                prefetchAuthorPanelImages(
                    cache: cache,
                    item: item,
                    force: force
                )
            }
        }

        let profileCooldownElapsed =
            cache.profileRetryAfter.map { $0 <= now } ?? true
        if !cache.profileLoaded,
           cache.profilePrefetchTask == nil,
           force || profileCooldownElapsed {
            let requestedOwner = model.currentPreloadOwner
            cache.profilePrefetchGeneration &+= 1
            let profileGeneration = cache.profilePrefetchGeneration
            cache.profilePrefetchTask = Task { @MainActor [weak model, weak cache] in
                guard let model, let cache else { return }
                let profile = try? await model.fetchAuthorProfile(for: item)
                guard
                    !Task.isCancelled,
                    profileGeneration == cache.profilePrefetchGeneration,
                    uiState.authorPanelCache === cache,
                    model.currentAccountCacheScope == cache.accountScope,
                    model.currentPreloadOwner == requestedOwner
                else {
                    if profileGeneration == cache.profilePrefetchGeneration {
                        cache.profilePrefetchTask = nil
                    }
                    return
                }
                if let profile {
                    cache.profile = profile.mergingFallback(item.author)
                    cache.profileLoaded = true
                    cache.profileRetryAfter = nil
                } else {
                    cache.profileRetryAfter =
                        Date().addingTimeInterval(30)
                }
                if profileGeneration == cache.profilePrefetchGeneration {
                    cache.profilePrefetchTask = nil
                }
                cache.notifyChanged()
                prefetchAuthorPanelImages(
                    cache: cache,
                    item: item,
                    force: force
                )
            }
        }
    }

    private func prefetchAuthorPanelImages(
        cache: TVAuthorPanelCache,
        item: FeedItem,
        force: Bool = false
    ) {
        guard authorPanelPrefetchIsOwned else { return }
        guard cache.accountScope == model.currentAccountCacheScope else {
            return
        }
        guard
            force
                || (
                    !model.loading
                        && !(
                            model.playback.isPlaying
                                && model.playback.playbackError == nil
                                && (
                                    !model.playback.hasReadyMedia
                                        || model.playback.isBuffering
                                )
                        )
                )
        else {
            return
        }
        cache.imagePrefetchTask?.cancel()
        cache.imagePrefetchGeneration &+= 1
        let imageGeneration = cache.imagePrefetchGeneration
        let requestedScope = model.currentAccountCacheScope
        let requestedOwner = model.currentPreloadOwner
        var requests: [(url: URL, maxPixel: Int)] = []
        var seen = Set<String>()
        func add(_ raw: String?, maxPixel: Int) {
            guard
                let raw,
                let url = URL(string: raw),
                ["http", "https"].contains(
                    url.scheme?.lowercased() ?? ""
                ),
                seen.insert(url.absoluteString).inserted
            else {
                return
            }
            requests.append((url, maxPixel))
        }
        add(
            cache.profile?.avatar,
            maxPixel: TVDesign.authorAvatarImageMaxPixel
        )
        add(
            cache.profile?.cover,
            maxPixel: TVDesign.authorCoverImageMaxPixel
        )
        add(
            item.author.avatar,
            maxPixel: TVDesign.authorAvatarImageMaxPixel
        )
        for work in cache.pager.items.prefix(8) {
            add(
                work.cover,
                maxPixel: TVDesign.authorWorkCoverImageMaxPixel
            )
        }
        guard !requests.isEmpty else {
            cache.imagePrefetchTask = nil
            return
        }
        cache.imagePrefetchTask = Task { @MainActor [weak cache] in
            guard let cache else { return }
            for request in requests {
                if !force {
                    while model.playback.isPlaying,
                          model.playback.playbackError == nil,
                          (
                              !model.playback.hasReadyMedia
                                  || model.playback.isBuffering
                          ) {
                        do {
                            try await Task.sleep(
                                for: .milliseconds(100)
                            )
                        } catch {
                            cache.imagePrefetchTask = nil
                            return
                        }
                    }
                }
                guard
                    !Task.isCancelled,
                    imageGeneration == cache.imagePrefetchGeneration,
                    uiState.authorPanelCache === cache,
                    cache.accountScope == requestedScope,
                    model.currentAccountCacheScope == requestedScope,
                    model.currentPreloadOwner == requestedOwner,
                    authorPanelPrefetchIsOwned
                else {
                    if imageGeneration == cache.imagePrefetchGeneration {
                        cache.imagePrefetchTask = nil
                    }
                    return
                }
                _ = await TVImageCache.shared.load(
                    request.url,
                    maxPixel: request.maxPixel
                )
            }
            if !Task.isCancelled,
               imageGeneration == cache.imagePrefetchGeneration {
                cache.imagePrefetchTask = nil
            }
        }
    }

    private var authorPanelPrefetchIsOwned: Bool {
        guard !model.isPresentationCovered else { return false }
        switch presentationMode {
        case .feed:
            return model.isRootFeedPresentationOwner
        case .authorPlayback:
            return model.authorPlaybackContext != nil
        case .queuePlayback:
            return model.queuePlaybackContext != nil
        }
    }

    private func closeAuthorPanel() {
        blockNavigationReopen(
            for: TVDesign.authorPanelMenuGuardDuration
        )
        onAuthorPanelDismissed?()
        if presentationMode == .feed {
            model.endAuthorPlayback()
        }
        focused = nil
        authorPanelInputActive = false
        authorPanelSwiping = false
        authorPanelEntrancePending = false
        authorPanelEntranceFallbackTask?.cancel()
        authorPanelEntranceFallbackTask = nil
        authorPanInFlight = false
        showAuthor = false
        authorPanelMotion.offset = hiddenAuthorPanelOffset
        authorSwipeItemID = nil
        Task { @MainActor in
            await Task.yield()
            guard
                !showAuthor,
                !sidePanelVisible,
                !navigationVisible,
                !showLogin,
                routeAllowsPlaybackFocus
            else {
                return
            }
            model.hidePlayerProgress()
            playbackFocusSurfaceGeneration &+= 1
            try? await Task.sleep(for: .milliseconds(60))
            guard
                !showAuthor,
                !sidePanelVisible,
                !navigationVisible,
                !showLogin
            else {
                return
            }
            focused = .playback
            resetFocus(in: preferredFocusNamespace)
        }
    }

    private func invalidatePanelStateForAccountChange() {
        uiState.authorPanelCache?.worksPrefetchTask?.cancel()
        uiState.authorPanelCache?.profilePrefetchTask?.cancel()
        uiState.authorPanelCache?.imagePrefetchTask?.cancel()
        uiState.authorPanelCache?.worksPrefetchTask = nil
        uiState.authorPanelCache?.profilePrefetchTask = nil
        uiState.authorPanelCache?.imagePrefetchTask = nil
        if showAuthor {
            closeAuthorPanel()
        }
        if showComments {
            closeCommentsPanel()
        }
        if showMore {
            closeMorePanel()
        }
        uiState.authorPanelItem = nil
        uiState.authorPanelCache = nil
        uiState.authorPanelActivation &+= 1
    }

    private func closeMorePanel() {
        blockNavigationReopen()
        focused = nil
        model.hidePlayerProgress()
        playbackFocusSurfaceGeneration &+= 1
        showMore = false
        Task { @MainActor in
            await Task.yield()
            guard
                !showMore,
                !showComments,
                !showAuthor,
                !showLogin,
                !navigationVisible
            else {
                return
            }
            model.hidePlayerProgress()
            focused = .playback
            resetFocus(in: preferredFocusNamespace)
        }
    }

    private func presentCommentsPanel() {
        cancelScrubInteraction()
        model.hidePlayerProgress()
        showComments = true
    }

    private func closeCommentsPanel() {
        blockNavigationReopen()
        focused = nil
        model.hidePlayerProgress()
        playbackFocusSurfaceGeneration &+= 1
        showComments = false
    }

    private func presentMorePanel() {
        cancelScrubInteraction()
        model.hidePlayerProgress()
        showMore = true
    }

    private func handleDirectionalPressBegan(_ type: UIPress.PressType) {
        guard
            model.progressVisible,
            focused == .progress,
            !progressTouchActive
        else {
            return
        }
        switch type {
        case .leftArrow:
            seekImmediately(.previous)
        case .rightArrow:
            seekImmediately(.next)
        default:
            break
        }
    }

    private func handleDirectionalHoldBegan(_ type: UIPress.PressType) {
        guard
            model.progressVisible,
            focused == .progress,
            !progressTouchActive
        else {
            return
        }
        switch type {
        case .leftArrow:
            beginHorizontalHold(.previous)
        case .rightArrow:
            beginHorizontalHold(.next)
        default:
            break
        }
    }

    private func handleDirectionalPressEnded(_ type: UIPress.PressType, didHold: Bool) {
        if didHold {
            endHorizontalHold()
            return
        }
    }

    private func handleActionRailMove(
        from source: TVFocusTarget,
        direction: MoveCommandDirection
    ) {
        hasUserNavigatedPlaybackFocus = true
        let routeDirection: TVMoveDirection
        switch direction {
        case .up:
            routeDirection = .up
        case .down:
            routeDirection = .down
        case .left:
            routeDirection = .left
        case .right:
            pinActionRailFocus(source)
            return
        default:
            pinActionRailFocus(source)
            return
        }

        guard let target = focusRouter.move(
            from: source,
            direction: routeDirection,
            progressVisible: model.progressVisible
        ) else {
            pinActionRailFocus(source)
            return
        }
        if target == .playback {
            returnToVideo(showHint: false)
        } else {
            focused = target
        }
    }

    private func applyExplicitFocus(_ target: TVFocusTarget) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            guard
                !showComments,
                !showAuthor,
                !showMore,
                !showLogin,
                !navigationVisible
            else {
                return
            }
            if isActionRailTarget(target) {
                lastActionRailTarget = target
            }
            focused = target
            resetFocus(in: preferredFocusNamespace)
        }
    }

    private func pinActionRailFocus(_ target: TVFocusTarget) {
        DispatchQueue.main.async {
            guard
                !showComments,
                !showAuthor,
                !showMore,
                !showLogin,
                !navigationVisible
            else {
                return
            }
            focused = target
        }
    }

    private func isActionRailTarget(_ target: TVFocusTarget) -> Bool {
        switch target {
        case .author, .like, .collect, .comments, .more:
            return true
        default:
            return false
        }
    }

    private func beginHorizontalHold(_ direction: FeedDirection) {
        guard model.progressVisible, focused == .progress else { return }
        focused = .progress
        activeHoldDirection = direction
        holdSpeed = HoldSeekSpeed()
        model.playerProgressInteractionDidBegin()
        model.beginInteractiveProgressScrub()
        advanceHoldScrub(direction: direction)
        holdCycleTask?.cancel()
        holdCycleTask = Task { @MainActor in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(160))
                guard !Task.isCancelled, activeHoldDirection == direction else { return }
                tick += 1
                if tick.isMultiple(of: 5) {
                    holdSpeed.advance()
                }
                advanceHoldScrub(direction: direction)
            }
        }
    }

    private func advanceHoldScrub(direction: FeedDirection) {
        guard activeHoldDirection == direction, model.progressVisible else {
            return
        }
        let increment = max(
            model.progressSeekStep
                * Double(holdSpeed.value)
                * TVProgressSeekTiming.holdIncrementScale,
            0.25
        )
        let delta = direction == .next ? increment : -increment
        let duration = model.playback.duration
        let upperBound = duration.isFinite && duration > 0
            ? duration
            : .greatestFiniteMagnitude
        let target = min(
            max(model.playback.displayTime + delta, 0),
            upperBound
        )
        model.playback.updateInteractiveScrub(to: target)
        model.previewProgressSeek(to: target)
        showHoldFeedback(
            direction: direction,
            speed: holdSpeed.value,
            target: target
        )
    }

    private func endHorizontalHold() {
        guard activeHoldDirection != nil else { return }
        let target = model.playback.displayTime
        holdCycleTask?.cancel()
        holdCycleTask = nil
        activeHoldDirection = nil
        focused = .progress
        model.commitInteractiveProgressScrub(to: target)
        scheduleSeekFeedbackClear(after: 1.8)
    }

    private func handlePlaybackSurfaceMove(
        _ direction: MoveCommandDirection
    ) {
        hasUserNavigatedPlaybackFocus = true
        guard !model.progressVisible else { return }
        switch direction {
        case .up:
            advanceShort(.next)
        case .down:
            advanceShort(.previous)
        case .left, .right:
            if direction == .left,
               authorPanInFlight
                || ProcessInfo.processInfo.systemUptime
                    < leftSwipeAbsorbUntil {
                return
            }
            let routeDirection: TVMoveDirection = direction == .left
                ? .left
                : .right
            guard let destination = ShortsVideoFocusRouter.destination(
                for: routeDirection,
                scope: presentationMode == .authorPlayback
                    ? .authorOnly
                    : .standard,
                lastActionRailTarget: lastActionRailTarget
            ) else {
                return
            }
            switch destination {
            case .openAuthor:
                guard let item = model.current else { return }
                openAuthorPanel(item)
            case .focus(let target):
                if isActionRailTarget(target) {
                    lastActionRailTarget = target
                }
                applyExplicitFocus(target)
            }
        @unknown default:
            focused = .playback
        }
    }

    private func seekImmediately(_ direction: FeedDirection) {
        guard model.progressVisible, focused == .progress else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if lastImmediateSeekDirection == direction,
           now - lastImmediateSeekAt < 0.06 {
            return
        }
        lastImmediateSeekAt = now
        lastImmediateSeekDirection = direction

        let step = model.progressSeekStep
        let delta = direction == .next ? step : -step
        let duration = model.playback.duration
        let upperBound = duration.isFinite && duration > 0
            ? duration
            : .greatestFiniteMagnitude
        let target = min(
            max(model.playback.displayTime + delta, 0),
            upperBound
        )
        model.playerProgressInteractionDidBegin()
        model.seek(by: delta)
        focused = .progress
        showStepFeedback(
            direction: direction,
            step: abs(delta),
            target: target
        )
        scheduleSeekFeedbackClear(after: 2.2)
    }

    private func showStepFeedback(
        direction: FeedDirection,
        step: TimeInterval,
        target: TimeInterval
    ) {
        let prefix = direction == .next ? "快进" : "快退"
        withAnimation(.easeOut(duration: 0.1)) {
            seekFeedback =
                "\(prefix) \(Int(step.rounded())) 秒 · " +
                FeedFormatting.duration(target)
        }
    }

    private func showHoldFeedback(
        direction: FeedDirection,
        speed: Float,
        target: TimeInterval
    ) {
        let prefix = direction == .next ? "快进" : "快退"
        seekFeedback =
            "\(prefix) \(Int(speed))× · " +
            FeedFormatting.duration(target)
    }

    private func scheduleSeekFeedbackClear(after seconds: Double) {
        seekFeedbackTask?.cancel()
        seekFeedbackTask = Task { @MainActor in
            let milliseconds = Int(seconds * 1_000)
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.14)) {
                seekFeedback = nil
            }
        }
    }

    private func cancelScrubInteraction() {
        holdCycleTask?.cancel()
        holdCycleTask = nil
        activeHoldDirection = nil
        progressTouchActive = false
        progressPanStartTime = nil
        lastImmediateSeekDirection = nil
        lastImmediateSeekAt = 0
        model.cancelInteractiveProgressScrub()
        seekFeedbackTask?.cancel()
        seekFeedbackTask = nil
        seekFeedback = nil
    }

    private func advanceShort(_ direction: FeedDirection) {
        guard !pagingLocked else { return }
        pagingLocked = true
        cancelScrubInteraction()
        model.hidePlayerProgress()
        model.advance(direction)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            focused = .playback
            pagingLocked = false
        }
    }

}

private enum TVPlaybackChromeMetrics {
    static let metadataTopPadding: CGFloat = 26
    static let metadataProgressLift: CGFloat = 95
}

private enum TVProgressChromeMetrics {
    static let trackHeight: CGFloat = 4
    static let focusedTrackHeight: CGFloat = 8
    static let trackContainerHorizontalInset: CGFloat = 72
    static let statusHorizontalInset: CGFloat = 84
    static let trackHorizontalInset: CGFloat = 12
    static let trackVerticalInset: CGFloat = 10
    static let frameHeight: CGFloat = 28
    static let thumbSize: CGFloat = 14
    static let statusSpacing: CGFloat = 14
    static let bottomPadding: CGFloat = 60
    static let statusRowHeight: CGFloat = 28
    static let statusIconWidth: CGFloat = 28
    static let statusTextWidth: CGFloat = 86
    static let timeWidth: CGFloat = 92
}

private enum TVProgressChromeStyle {
    static let trackBackground = Color.white.opacity(0.18)
    static let buffered = Color.white.opacity(0.42)
    static let elapsed = Color.white.opacity(0.94)
    static let thumb = Color.white
}

private enum TVProgressSeekTiming {
    static let holdIncrementScale = 0.22
}

private struct TVProgressFocusButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProgressFocusButtonBody(configuration: configuration)
    }
}

private struct TVProgressFocusButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background {
                Capsule()
                    .fill(
                        isFocused
                            ? Color.white.opacity(0.055)
                            : Color.clear
                    )
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        Color.white.opacity(isFocused ? 0.82 : 0),
                        lineWidth: 1.5
                    )
            }
            .scaleEffect(
                isFocused ? 1.004 : 1,
                anchor: .center
            )
            .shadow(
                color: isFocused ? .white.opacity(0.20) : .clear,
                radius: 7
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.92 : 1)
    }
}

private struct TVPlaybackFocusButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.clear)
            .focusEffectDisabled()
            .opacity(configuration.isPressed ? 0.999 : 1)
    }
}

private struct TVFocusableCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVFocusableCapsuleBody(configuration: configuration)
    }
}

private struct TVFocusableCapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 32)
            .frame(minWidth: 210, minHeight: 72)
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
            .scaleEffect(isFocused ? 1.06 : 1)
            .shadow(color: isFocused ? .white.opacity(0.28) : .clear, radius: 14)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

private struct TVStartupLoadingPage: View {
    @FocusState.Binding var focus: TVFocusTarget?
    let prefersDefaultFocus: Bool
    let focusNamespace: Namespace.ID

    init(
        focus: FocusState<TVFocusTarget?>.Binding,
        prefersDefaultFocus: Bool,
        focusNamespace: Namespace.ID
    ) {
        _focus = focus
        self.prefersDefaultFocus = prefersDefaultFocus
        self.focusNamespace = focusNamespace
    }

    var body: some View {
        Button(action: {}) {
            ZStack {
                Color.black
                LinearGradient(
                    stops: [
                        .init(
                            color: Color(
                                red: 0.07,
                                green: 0.09,
                                blue: 0.12
                            ),
                            location: 0
                        ),
                        .init(color: Color.black.opacity(0.92), location: 0.62),
                        .init(color: .black, location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [
                        Color.white.opacity(0.10),
                        Color.white.opacity(0.025),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: 540
                )

                VStack(spacing: 38) {
                    Group {
                        if let logo = UIImage(named: "DouTVLogo") {
                            Image(uiImage: logo)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 72, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 420, height: 229)
                    .shadow(
                        color: .black.opacity(0.42),
                        radius: 22,
                        y: 10
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("DouTV")
                    .accessibilityIdentifier("doutv.startup.icon")

                    ProgressView()
                        .controlSize(.regular)
                        .tint(.white.opacity(0.86))
                        .accessibilityLabel("正在加载推荐")
                        .accessibilityIdentifier("doutv.loading")
                }
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(TVPlaybackFocusButtonStyle())
        .focused($focus, equals: .playback)
        .prefersDefaultFocus(
            prefersDefaultFocus,
            in: focusNamespace
        )
        .ignoresSafeArea()
        .accessibilityLabel("启动加载页")
        .accessibilityIdentifier("doutv.startup.page")
    }
}
