# Scoped tvOS testing

The default workflow is change-scoped. A small UI module change must not rebuild and replay the complete 56-test simulator regression.

## Non-negotiable scoped testing rule

- Change only the affected surface, then test only the direct state owner, remote mapping, focus path, and visible UI surface touched by that change.
- Do not run the complete simulator regression or `tv-unit` for routine incremental fixes, visual polish, copy changes, or a single page/panel adjustment.
- Use one or a few `-only-testing:` cases when they cover the changed behavior. Run a named scope only when several directly related cases share the same changed interaction contract.
- A complete regression requires an explicit release-qualification request or a documented change that genuinely spans every presentation layer. Record the reason when that exception is used.

## Selecting a scope

| Change | Command |
| --- | --- |
| Author works pager | `scripts/test-tv-scope.sh core-author` |
| Focus routing or formatting | `scripts/test-tv-scope.sh core-focus` |
| Feed/relation paging | `scripts/test-tv-scope.sh core-pages` |
| Player state or presentation stack | `scripts/test-tv-scope.sh core-player` |
| Author model integration | `scripts/test-tv-scope.sh tv-author-unit` |
| Author panel and inline playback | `scripts/test-tv-scope.sh tv-author-ui` |
| Unauthenticated/authenticated profile | `scripts/test-tv-scope.sh tv-profile-ui` |
| Feed remote and action rail | `scripts/test-tv-scope.sh tv-feed-ui` |
| Feed paging and playback-chrome visibility | `scripts/test-tv-scope.sh tv-feed-chrome-ui` |
| Search layout, keyboard flow, and hot results | `scripts/test-tv-scope.sh tv-search-ui` |
| Comments and live-chat panel geometry | `scripts/test-tv-scope.sh tv-shared-panel-ui` |
| Live browser/player/footer/chat | `scripts/test-tv-scope.sh tv-live-ui` |
| Shared frosted dialog shell | `scripts/test-tv-scope.sh tv-dialog-ui` |
| Login, comments, settings, About | `scripts/test-tv-scope.sh tv-modal-ui` |
| Login-specific UI | `scripts/test-tv-scope.sh tv-login-ui` |
| Safe live read-only API latency grid | `scripts/test-tv-scope.sh mac-api-latency` |
| tvOS layered icon dimensions, transparency, and scale | `scripts/test-tv-scope.sh icon-assets` |

`tv-unit` runs the complete tvOS unit target without UI tests. `all` is release qualification only.

For visual QA iterations, run the individual affected XCUITest with `xcodebuild -only-testing:` instead of replaying a whole scope. Whole-scope and complete-regression runs are reserved for release qualification or a change that genuinely spans every presentation layer.

`mac-api-latency` exercises every safe read endpoint with a real network session, records per-endpoint and per-transport latency, and excludes account-mutating writes. Run it after changing request construction, caching, pagination, bootstrap, or fallback order.

The script resolves the first available tvOS simulator automatically. Set `DOUTV_TEST_DESTINATION` to a full `xcodebuild` destination when a particular runtime is required.

## Minimum evidence

- Run the generic tvOS build after every SwiftUI or asset change.
- Run the narrowest unit scope that covers changed state, mapping, or pagination.
- Run the matching UI scope for changed focus, Menu behavior, panel geometry, or visible layout.
- Run all Core tests only when shared Core behavior changed across unrelated modules.
- Run macOS JavaScript and live tests only when the transport or request path changed.

Record the exact scope run in the release document. A skipped or manually verified visual item must state why automation cannot cover it.
