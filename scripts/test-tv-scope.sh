#!/bin/zsh

set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root_dir"

usage() {
    cat <<'EOF'
Usage: scripts/test-tv-scope.sh <scope>

Scopes:
  core-author         Author works pager
  core-focus          Focus routing and formatting
  core-pages          Following/follower lists and feed pagination
  core-player         Playback and presentation state
  core-route          App-root route identity and follow-author launch context
  core-all            All DouTVCore tests
  tv-author-unit      Author model and restore behavior
  tv-author-panel-ui  Author page geometry and two-row work grid
  tv-author-ui        Author panel and scoped work playback
  tv-profile-guest-ui Signed-out profile login entry and continue watching
  tv-profile-ui       Signed-out, signed-in, Following, and Followers flows
  tv-profile-route-ui Follow user to author playback and layered Menu return
  tv-feed-ui          Feed remote, menus, seeking, and action rail
  tv-feed-seek-ui     Feed progress tap, drag, hold, and focus behavior
  tv-feed-chrome-ui   Feed paging, sidebar, and playback-chrome visibility
  tv-search-ui        Search page layout, keyboard flow, and hot results
  tv-shared-panel-ui  Comments and live-chat trailing panel geometry
  tv-messages-ui      Messages empty-state recovery focus
  tv-live-ui          Live browser, player, footer, and chat
  tv-dialog-ui        Shared frosted dialog shell
  tv-task-dialog-ui   Login, comments, settings, and About task presentations
  tv-login-ui         Login-specific UI flow
  tv-unit             All tvOS unit tests, excluding UI tests
  mac-api-latency     Safe live read-only API latency grid on macOS
  tv-api-latency-auth Authenticated live read latency grid on tvOS
  icon-assets         Layered tvOS icon dimensions, alpha, and scale
  all                 Complete unit and UI regression (release-only)

Set DOUTV_TEST_DESTINATION to override automatic tvOS simulator selection.
EOF
}

resolve_destination() {
    if [[ -n "${DOUTV_TEST_DESTINATION:-}" ]]; then
        print -r -- "$DOUTV_TEST_DESTINATION"
        return
    fi

    python3 - <<'PY'
import json
import subprocess

payload = json.loads(subprocess.check_output([
    "xcrun", "simctl", "list", "devices", "available", "-j"
]))
devices = [
    device
    for runtime, runtime_devices in payload["devices"].items()
    if ".tvOS-" in runtime
    for device in runtime_devices
    if device.get("isAvailable")
]
devices.sort(key=lambda device: device["name"], reverse=True)
if not devices:
    raise SystemExit("No available tvOS simulator found")
print(f"platform=tvOS Simulator,id={devices[0]['udid']}")
PY
}

run_core_tests() {
    swift test --package-path Packages/DouTVCore "$@"
}

run_tv_tests() {
    local destination
    destination="$(resolve_destination)"
    local -a only_testing
    only_testing=()
    for identifier in "$@"; do
        only_testing+=("-only-testing:$identifier")
    done

    xcodebuild \
        -project DouTV.xcodeproj \
        -scheme DouTV \
        -configuration Debug \
        -destination "$destination" \
        "${only_testing[@]}" \
        test
}

scope="${1:-}"

case "$scope" in
    core-author)
        run_core_tests --filter AuthorWorksPagerTests
        ;;
    core-focus)
        run_core_tests --filter FocusAndFormattingTests
        ;;
    core-pages)
        run_core_tests --filter FeedSequencerTests
        run_core_tests --filter RelationModelsTests
        ;;
    core-player)
        run_core_tests --filter PlayerStateTests
        run_core_tests --filter TVPresentationStackTests
        ;;
    core-route)
        run_core_tests --filter TVRouteFocusStackTests
        run_core_tests --filter AuthorPlaybackLaunchTests
        ;;
    core-all)
        run_core_tests
        ;;
    tv-author-unit)
        run_tv_tests \
            "DouTVTests/FeedViewModelTests/testFixtureAuthorWorksArePlayableAndUnique" \
            "DouTVTests/FeedViewModelTests/testAuthorPlaybackRestoresUnderlyingFeed" \
            "DouTVTests/FeedViewModelTests/testPlayPausePreservesShortsProgressVisibility" \
            "DouTVTests/FeedViewModelTests/testPagingAndPlaybackReloadDoNotRevealProgress" \
            "DouTVTests/FeedViewModelTests/testAuthorPanelCacheSeedsCurrentQueueAndPagination"
        ;;
    tv-author-panel-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testAuthorPanelUsesWorkGridAndMenuReturnsToVideo"
        ;;
    tv-author-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testAuthorPanelPrewarmsBeforeSelection" \
            "DouTVUITests/DouTVUITests/testAuthorPanelUsesWorkGridAndMenuReturnsToVideo" \
            "DouTVUITests/DouTVUITests/testAuthorPanelReopensOnUpdatedAuthorWithoutCurrentWorkPositioning" \
            "DouTVUITests/DouTVUITests/testSecondaryAuthorPanelCloseReopenPreservesFocusedWorkPosition" \
            "DouTVUITests/DouTVUITests/testSecondaryAuthorSelectionKeepsHomePanelFocusAndPosition" \
            "DouTVUITests/DouTVUITests/testAuthorMetricsAreStaticAndWorksOnlySurfaceRemainsIndependent" \
            "DouTVUITests/DouTVUITests/testAuthorPanelScrollHandlesDirectionalBoundaries" \
            "DouTVUITests/DouTVUITests/testAuthorPanelMenuClosesWithoutLeavingApp" \
            "DouTVUITests/DouTVUITests/testAuthorPanelOpensAtFirstWorkAndSwitchesInsideAuthorPlayer" \
            "DouTVUITests/DouTVUITests/testAuthorWorkOpensScopedPlayerWithoutMenuAndMenuRestoresAuthorPage"
        ;;
    tv-profile-guest-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testUnauthenticatedProfileHeaderIsTheOnlyLoginEntry" \
            "DouTVUITests/DouTVUITests/testProfileContinueReturnsToThePlayingFeed"
        ;;
    tv-profile-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testUnauthenticatedProfileHeaderIsTheOnlyLoginEntry" \
            "DouTVUITests/DouTVUITests/testProfileContinueReturnsToThePlayingFeed" \
            "DouTVUITests/DouTVUITests/testAuthenticatedProfileExposesNetworkLibraryAndUtilityPages" \
            "DouTVUITests/DouTVUITests/testAuthenticatedSidebarShowsAccountAvatarAndNickname" \
            "DouTVUITests/DouTVUITests/testAuthenticatedProfileExposesLogoutConfirmation" \
            "DouTVUITests/DouTVUITests/testProfileFollowersPageClosesWithMenuBeforeNavigation" \
            "DouTVUITests/DouTVUITests/testFollowLoadingOwnsFocusAndMenuClosesBeforeUsersLoad" \
            "DouTVUITests/DouTVUITests/testEmptyFollowPageFocusesRetryAndClosesWithMenu"
        ;;
    tv-profile-route-ui)
        run_tv_tests \
            "DouTVTests/FeedViewModelTests/testFollowAuthorOpensScopedPlaybackWithExpandedSeed" \
            "DouTVTests/FeedViewModelTests/testCollectionPlaybackUsesNestedRootPageAndRestoresSnapshot" \
            "DouTVTests/FeedViewModelTests/testRootFollowPagesAndAuthorPlaybackRoutesPreserveInstances" \
            "DouTVTests/FeedViewModelTests/testRootRouterRejectsLayerSkippingPops" \
            "DouTVTests/FeedViewModelTests/testRootRouterRejectsNestedFollowPagePush" \
            "DouTVTests/FeedViewModelTests/testRootRouterOnlyTopPageCanOwnFocus" \
            "DouTVTests/FeedViewModelTests/testRootRouterOwnsStandalonePlaybackOverBasePage" \
            "DouTVTests/FeedViewModelTests/testRootRouterRestoresSourcePlaybackAfterDetachedAuthorPage" \
            "DouTVUITests/DouTVUITests/testFollowPageUserOpensAuthorPlaybackWithPanelVisible" \
            "DouTVUITests/DouTVUITests/testFollowerPageUserOpensAuthorPlaybackWithPanelVisible" \
            "DouTVUITests/DouTVUITests/testAuthorPlaybackWithoutWorksKeepsPanelAndRetryFocus" \
            "DouTVUITests/DouTVUITests/testDelayedAuthorWorksCannotFocusPoppedRoute"
        ;;
    tv-feed-ui)
        run_tv_tests \
            "DouTVTests/DanmakuLayoutTests" \
            "DouTVUITests/DouTVUITests/testDefaultFeedExposesSidebarContentAndActions" \
            "DouTVUITests/DouTVUITests/testActiveFeedIsImmersiveFullScreen" \
            "DouTVUITests/DouTVUITests/testVerticalDirectionsSwitchVideos" \
            "DouTVUITests/DouTVUITests/testVerticalPagingStillWorksWhenControlsAreHidden" \
            "DouTVUITests/DouTVUITests/testMenuSectionRoundTripResumesTheSameShortAtItsStoredTime" \
            "DouTVUITests/DouTVUITests/testRemotePlayTogglesPlaybackAndShowsState" \
            "DouTVUITests/DouTVUITests/testRemotePlayDoublePressRefreshesCurrentFeed" \
            "DouTVUITests/DouTVUITests/testVideoLeftOpensAuthorAndRightRestoresActionRail" \
            "DouTVUITests/DouTVUITests/testVideoSelectFocusesProgressWithoutChangingPlayback" \
            "DouTVUITests/DouTVUITests/testProgressAutoHidesAfterFiveSecondsAndRestoresVideoFocus" \
            "DouTVUITests/DouTVUITests/testProgressConsumesVerticalInputAndActionRailRemainsSeparate" \
            "DouTVUITests/DouTVUITests/testLongHorizontalPressOnVideoDoesNotSeek"
        ;;
    tv-feed-seek-ui)
        run_core_tests --filter FocusAndFormattingTests
        run_core_tests --filter PlayerStateTests
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testRepeatedHorizontalPressUpdatesTargetImmediately" \
            "DouTVUITests/DouTVUITests/testLongHorizontalPressOnVideoDoesNotSeek" \
            "DouTVUITests/DouTVUITests/testVideoSelectFocusesProgressWithoutChangingPlayback" \
            "DouTVUITests/DouTVUITests/testProgressConsumesVerticalInputAndActionRailRemainsSeparate"
        ;;
    tv-feed-chrome-ui)
        run_tv_tests \
            "DouTVTests/FeedViewModelTests/testAdvanceDoesNotRevealHiddenPlaybackChrome" \
            "DouTVTests/FeedViewModelTests/testAdjacentPlaybackIsPreparedAndReused" \
            "DouTVTests/FeedViewModelTests/testMemoryWarningCancelsPreloadedPlayers" \
            "DouTVUITests/DouTVUITests/testVerticalDirectionsSwitchVideos" \
            "DouTVUITests/DouTVUITests/testVerticalPagingStillWorksWhenControlsAreHidden" \
            "DouTVUITests/DouTVUITests/testOpeningSidebarKeepsPlaybackChromeHidden"
        ;;
    tv-shared-panel-ui)
        run_tv_tests \
            "DouTVTests/CommentEmojiStoreTests" \
            "DouTVUITests/DouTVUITests/testCommentsUseFocusableTVPanel" \
            "DouTVUITests/DouTVUITests/testLiveBrowserPlayerAndContentFooterUseSeparateFocus"
        ;;
    tv-messages-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testMessagesRetryOwnsFocusWhenGuest"
        ;;
    tv-search-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testSearchOpensNativeInputFlow" \
            "DouTVUITests/DouTVUITests/testSearchScopesSelectOnFocusWithoutConfirmation" \
            "DouTVUITests/DouTVUITests/testSearchHotTopicSubmissionShowsResults" \
            "DouTVUITests/DouTVUITests/testSearchFieldOpensKeyboardDialog" \
            "DouTVUITests/DouTVUITests/testSearchLongHotListKeepsHeaderAndNavigationOnScreen" \
            "DouTVUITests/DouTVUITests/testMenuOpensSidebarFromSearchWithoutLeavingApp"
        ;;
    tv-live-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testLiveBrowserPlayerAndContentFooterUseSeparateFocus" \
            "DouTVUITests/DouTVUITests/testLivePlaybackFailureHidesChatActionAndFocusesRetry" \
            "DouTVUITests/DouTVUITests/testLiveReadyBufferingDoesNotShowInitialLoader" \
            "DouTVUITests/DouTVUITests/testLiveControlStateSurvivesFollowAndPlayPauseCommands" \
            "DouTVUITests/DouTVUITests/testLiveDuplicateMenuDoesNotEscapeCurrentLayer" \
            "DouTVUITests/DouTVUITests/testLiveBrowserKeepsHeaderAndCanReachLongGridBottom"
        ;;
    tv-dialog-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testAboutPageClosesWithMenuAndRestoresSidebarFocus" \
            "DouTVUITests/DouTVUITests/testSettingsPageOpensFromSidebar" \
            "DouTVUITests/DouTVUITests/testLoginShowsPhoneScannableQRCode"
        ;;
    tv-task-dialog-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testAboutPageClosesWithMenuAndRestoresSidebarFocus" \
            "DouTVUITests/DouTVUITests/testSettingsPageOpensFromSidebar" \
            "DouTVUITests/DouTVUITests/testCommentsUseFocusableTVPanel" \
            "DouTVUITests/DouTVUITests/testCommentRepliesUseNestedMenuLayerWithoutVisibleBackButton" \
            "DouTVUITests/DouTVUITests/testSearchFieldOpensKeyboardDialog"
        ;;
    tv-login-ui)
        run_tv_tests \
            "DouTVUITests/DouTVUITests/testLoginShowsPhoneScannableQRCode" \
            "DouTVUITests/DouTVUITests/testLoginSuccessShowsPromptAndAutoReturns" \
            "DouTVUITests/DouTVUITests/testUnauthenticatedProfileHeaderIsTheOnlyLoginEntry"
        ;;
    tv-unit)
        run_tv_tests "DouTVTests"
        ;;
    mac-api-latency)
        DOUTV_LIVE_TEST=1 xcodebuild \
            -project DouTV.xcodeproj \
            -scheme DouTVLiveTests \
            -destination "platform=macOS" \
            -only-testing:DouTVJavaScriptTests/DouyinAPILatencyTests/testLiveReadEndpointLatencyGridWhenEnabled \
            test
        ;;
    tv-api-latency-auth)
        destination="$(resolve_destination)"
        xcodebuild \
            -project DouTV.xcodeproj \
            -scheme DouTVAuthenticatedTests \
            -configuration Debug \
            -destination "$destination" \
            -only-testing:DouTVTests/FeedViewModelTests/testLiveAuthenticatedReadsAfterInteractiveLoginWhenEnabled \
            test
        ;;
    icon-assets)
        swift scripts/test-icon-assets.swift
        ;;
    all)
        run_core_tests
        run_tv_tests "DouTVTests" "DouTVUITests"
        ;;
    ""|-h|--help)
        usage
        ;;
    *)
        print -u2 -- "Unknown test scope: $scope"
        usage >&2
        exit 2
        ;;
esac
