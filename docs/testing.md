# Scoped tvOS testing

The default workflow is change-scoped. A small UI module change must not rebuild and replay the complete 56-test simulator regression.

## Non-negotiable scoped testing rule

- Change only the affected surface, then test only the direct state owner, remote mapping, focus path, and visible UI surface touched by that change.
- Do not run the complete simulator regression, `tv-unit`, or `all`. These commands remain only as explicitly requested diagnostic tools and are not part of routine delivery or release qualification.
- Use one or a few `-only-testing:` cases when they cover the changed behavior. Run a named scope only when several directly related cases share the same changed interaction contract.
- Release qualification does not justify a complete regression. Reuse the narrow tests selected for the changed surfaces and run a generic/Release build.

## Selecting a scope

| Change | Command |
| --- | --- |
| Author works pager | `scripts/test-tv-scope.sh core-author` |
| Focus routing or formatting | `scripts/test-tv-scope.sh core-focus` |
| Feed/relation paging | `scripts/test-tv-scope.sh core-pages` |
| Player state or presentation stack | `scripts/test-tv-scope.sh core-player` |
| Application root route identity and follow-author launch context | `scripts/test-tv-scope.sh core-route` |
| Author model integration | `scripts/test-tv-scope.sh tv-author-unit` |
| Author panel and scoped work playback | `scripts/test-tv-scope.sh tv-author-ui` |
| Unauthenticated/authenticated profile | `scripts/test-tv-scope.sh tv-profile-ui` |
| Following/follower user to author playback, expanded panel, and layered Menu return | `scripts/test-tv-scope.sh tv-profile-route-ui` |
| Feed remote and action rail | `scripts/test-tv-scope.sh tv-feed-ui` |
| Feed progress Select, drag, hold, and focus | `scripts/test-tv-scope.sh tv-feed-seek-ui` |
| Feed paging, persistent chrome, and progress visibility | `scripts/test-tv-scope.sh tv-feed-chrome-ui` |
| Search layout, keyboard flow, and hot results | `scripts/test-tv-scope.sh tv-search-ui` |
| Comments and live-chat panel geometry | `scripts/test-tv-scope.sh tv-shared-panel-ui` |
| Messages empty-state recovery focus | `scripts/test-tv-scope.sh tv-messages-ui` |
| Live browser/player/footer/chat | `scripts/test-tv-scope.sh tv-live-ui` |
| Shared frosted dialog shell | `scripts/test-tv-scope.sh tv-dialog-ui` |
| Login, comments, settings, About | `scripts/test-tv-scope.sh tv-task-dialog-ui` |
| Login-specific UI | `scripts/test-tv-scope.sh tv-login-ui` |
| Safe live read-only API latency grid | `scripts/test-tv-scope.sh mac-api-latency` |
| Interactive QR login plus authenticated read-only grid | `scripts/test-tv-scope.sh tv-api-latency-auth` |
| Real-network authenticated UI journey | `TEST_RUNNER_DOUTV_UI_LIVE_E2E=1 xcodebuild ... -only-testing:DouTVUITests/DouTVUITests/testLiveAuthenticatedJourneyWithRealNetworkWhenEnabled test` |
| tvOS layered icon dimensions, transparency, and scale | `scripts/test-tv-scope.sh icon-assets` |

Never use `tv-unit` or `all` as an automatic or release-qualification step. Run only named scopes or individual `-only-testing:` cases.

For visual QA iterations, run the individual affected XCUITest with `xcodebuild -only-testing:` instead of replaying a whole scope.

## Runtime and context hygiene

- Run one baseline invocation and one final verification invocation. Do not call `scripts/test-tv-scope.sh` after every edit or after every assertion change.
- Put all directly affected cases in a single `xcodebuild ... -only-testing:` command so the simulator boots and the project builds once.
- UI fixtures should launch directly into the target surface with `DOUTV_UI_START_SECTION` instead of replaying unrelated feed, sidebar, and remote-navigation setup in every test.
- Prefer `waitForExistence`, `hasFocus`, `value`, and count predicates over repeated fixed pauses. Keep an explicit delay only for a real debounce, animation guard, or network arrival window that has no observable predicate.
- Reuse one UI flow when several assertions describe the same user journey. Split tests only when setup, destructive state, or failure isolation requires a separate app launch.
- Do not export or attach screenshots, recordings, accessibility hierarchies, or result bundles unless they are needed for the current failure or visual review. Inspect the current artifact only; do not reload earlier images into the working context.
- Delete superseded temporary review and result-bundle directories after extracting the one current artifact.
- Unit tests should cover pure state and request-order logic. Reserve XCUITest time for remote focus, visibility, geometry, and rendered interaction that unit tests cannot prove.
- Search and playback UI fixture passes are not real-network proof. For search changes, run at least one non-fixture simulator session and record both the native script status/business code and whether the WebKit fallback returned real content. Also distinguish a genuine empty result from `search_nil_type=verify_check`; only the latter should enter the verification retry/error path.

`mac-api-latency` exercises every safe read endpoint with a real network session, records per-endpoint and per-transport latency, and excludes account-mutating writes. Run it after changing request construction, caching, pagination, bootstrap, or fallback order.

`tv-api-latency-auth` generates a real login QR in the simulator, writes it to the app Documents directory, waits for phone confirmation, then runs the authenticated read-only grid. It also supports writing `doutv-login-mfa.txt` to the same Documents directory when Douyin requests SMS verification. The command never sends account-mutating writes.

`DouTVWriteTests` is the separate opt-in suite for real account writes. Run the complete matrix only with an agreed test account:

```sh
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTVWriteTests \
  -destination 'platform=tvOS Simulator,id=<UDID>' \
  -only-testing:DouTVTests/FeedViewModelTests/testLiveAuthenticatedWritesAfterInteractiveLoginWhenEnabled \
  test
```

The matrix attempts to restore likes, collections, follows, comment likes and watch-later state after checking them. If Douyin blocks the immediate like undo with another empty packet, the run logs `TV_API_WRITE_CLEANUP_PENDING` instead of pretending the state was restored. It publishes a uniquely marked comment and deletes it immediately. Danmaku, watch history, live chat and “not interested” cannot be removed through the currently supported APIs and should be announced before a run. Successful removal of a real follower is intentionally not automated because the relation cannot be restored from this account.

Douyin can return an empty HTTP 200 for rapid like/undo cycles. The client must not treat that packet as success; it polls the Likes library for confirmation and reports an unconfirmed failure when the library is also blocked by the same temporary threshold.

The real-network UI journey starts without fixtures and removes the `DOUTV_UI_FIXTURE` launch variable. It enters Recommendation, Following, Live Browser, Search, Messages, and My. If the app shows its login gate, the test waits up to five minutes for a QR scan before continuing.

The script resolves the first available tvOS simulator automatically. Set `DOUTV_TEST_DESTINATION` to a full `xcodebuild` destination when a particular runtime is required.

## Minimum evidence

- Run the generic tvOS build after every SwiftUI or asset change.
- Run the narrowest unit scope that covers changed state, mapping, or pagination.
- Run the matching UI scope for changed focus, Menu behavior, panel geometry, or visible layout.
- Do not run all Core tests; use the affected Core test filter even when shared Core behavior changes.
- Run macOS JavaScript and live tests only when the transport or request path changed.
- Record wall-clock duration for UI verification. A search interaction case that still needs more than about 20 seconds should first be checked for repeated navigation, fixed waits, or redundant app launches.

Record the exact scope run in the release document. A skipped or manually verified visual item must state why automation cannot cover it.
