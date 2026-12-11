# DouDuo / DouTV interface parity report

**Date**: 2026-12-09

**DouTV**: v0.2.39

**Upstream baseline**: public `DouDuo` source snapshot reviewed for `docs/upstream-parity.md`; the reference iOS app is not retained in this repository.

## Result

DouTV and the reviewed DouDuo source snapshot were compared at the request-path and call-entry level. All tvOS-relevant read paths now share the reference Mac/Safari request identity and treat empty HTTP responses or non-zero business codes as failures before entering the private WebKit fallback.

The static extraction found 95 unique request paths in the upstream source and 52 in DouTV. The 45 path difference is listed below; it includes phone-only, management, notification, and IM endpoints rather than unexplained missing paths.

The complete JavaScript bridge suite passed, the safe live read grid passed, the broad tvOS WebKit read fallback passed, and the targeted real-network danmaku, comments, live-room, and live-chat checks passed. A real QR-scanned Douyin session was then used to execute the complete authenticated read grid without an operation failure.

The same real account was then used for the opt-in write matrix. Reversible actions were restored after verification, the published test comment was deleted immediately, and the unsupported cleanup cases were recorded explicitly.

A non-fixture tvOS UI journey was also run with the same real account: Recommendation, Following, Live Browser, Search, Messages, and My all rendered actual account/network content. This confirms that the authenticated data reads are reachable through the user-facing navigation rather than only through direct client tests.

## Verified live endpoints

| Interface | Result |
| --- | --- |
| `tab/feed` | Passed with playable results |
| `danmaku/get_v2` | Passed; 6/6 sampled feed videos returned non-empty 30-second windows |
| `hot/search/list` | Passed |
| `search/sug` | Passed |
| `aweme/related` + `related/recommend` | Passed |
| `user/profile/other` + legacy public profile fallback | Passed |
| `webcast/feed` | Passed |
| Live H.264 `webcast/room/web/enter` resolution | Passed; returned a playable HLS manifest |
| Live room DOM chat | Passed in the tvOS private-WebKit simulator test |
| Login QR generation | Passed |
| Comment list and comment/danmaku WebKit fallback | Passed on the tvOS simulator |
| Author posts through private WebKit | Passed on the tvOS simulator |
| Search, feed, comments, related and live WebKit read fallback | Passed in the broad tvOS WebKit test |

## Authenticated endpoints verified with scanned login

The interactive test generated a real login QR, waited for phone confirmation, persisted the resulting Cookie/ticket session, and immediately executed the following authenticated reads. All completed without `TV_API_FAIL`.

| Group | Endpoints |
| --- | --- |
| Profile and relations | `user/profile/self`, `user/following/list`, `user/follower/list` |
| Library | `aweme/post`, `private/aweme`, `aweme/favorite`, `aweme/listcollection`, `history/read`, `watchlater/list` |
| Collections | `mix/listcollection`, `mix/aweme`, `series/collections`, `series/aweme`, `music/listcollection`, `music/aweme` |
| Notices | `notice` and related-work detail navigation |
| Search and detail | `follow/feed`, `general/search/single`, `aweme/detail`, `aweme/related`, `related/recommend`, `comment/list`, `user/profile/other`, `aweme/post` |

The follower list initially returned an HTTP 200 empty body. DouTV treated that as a failed native read, entered the hidden WebKit fallback, and completed successfully after about 5.5 seconds.

The actual UI journey rendered Recommendation and Following video surfaces, a populated Live Browser without Retry, the authenticated Search landing page, ten Messages rows, and the signed-in My profile. The Following capture still showed “正在加载视频”, which is a remaining first-frame latency observation rather than an API failure.

## Write paths compared

These paths use the native Cookie + `bd-ticket-guard` path and never enter WebKit for writes. They should be exercised only with an agreed test account and reversible actions.

| Action | DouTV path | Comparison |
| --- | --- | --- |
| Like / undo | `commit/item/digg` | Query/body shape and CSRF downgrade match upstream |
| Collect / uncollect | `commit/item/collect`, fallback `aweme/collect` | Added upstream's alternate endpoint for stability |
| Not interested | `commit/dislike/item` | Matches |
| Follow / unfollow | `commit/follow/user` | Matches |
| Remove follower | `remove/follower` | Matches |
| Comment publish | `comment/publish` | Body, identity query, ticket headers and no automatic retry match the safety boundary |
| Comment like | `comment/digg` | Matches |
| Comment delete | `comment/delete` | Matches |
| Danmaku publish | `danmaku/post_v2` | Matches |
| Watch later | `watchlater/upsert`, `watchlater/remove` | Matches |
| History write | `history/write` | Matches |
| Live chat send | `webcast/room/chat` | Uses native ticket headers and explicit business confirmation |

## Real write verification

The `DouTVWriteTests` matrix directly exercised the following write behavior against the scanned account:

| Action | Real result |
| --- | --- |
| Like / undo | The first real like passed. Rapid follow-up undo/relike attempts returned empty HTTP 200 receipts, and the Likes library also returned empty packets while Douyin's temporary threshold was active; the app now reports those as unconfirmed instead of success |
| Collect / uncollect | Primary endpoint returned HTTP 404; `aweme/collect` completed both directions and the original state was restored |
| Watch later add / remove | Both directions passed and the original state was restored |
| Follow / unfollow | Both directions passed and the original state was restored |
| Comment like / undo | Like and cancel-like passed; `digg_type=2` is used as a compatibility fallback for cancel |
| Comment publish / delete | A unique comment was published, its 64-bit numeric `cid` was recovered from the nested receipt, and `comment/delete` returned HTTP 200 |
| Danmaku publish | HTTP 200; no delete path is exposed by the current tvOS feature set |
| History write | HTTP 200 through the validated `writeWatchHistory` path; no supported cleanup path |
| Live chat send | HTTP 200 with a real room receipt; no supported delete path |
| Not interested | HTTP 200; recommendation reset is not exposed |
| Remove follower | The endpoint reached HTTP 200 and explicitly rejected an invalid target; successful removal was not run because this account cannot recreate the follower relation |

## Upstream-only interfaces

The following upstream paths are not present in DouTV because they belong to unsupported phone-shaped or out-of-scope capabilities. They are recorded here so the comparison is complete rather than silently omitted.

- Comment image upload: `comment/upload/auth`.
- Comment/user text translation beyond comment translation: `text/translate`.
- Collection folders: `collects/list`, `collects/video/list`, `collects/maintain`, `collects/video/move`.
- Challenges: `challenge/detail`, `challenge/aweme`.
- Music/mix detail and management: `music/detail`, `music/collect`, `mix/detail`, `mix/list`, `mix/collect`, `mix/cancel/collect/multi`.
- Favorites list and multi-item management: `favorite/list`, `aweme/delete/multi`, `cancel/item/digg/multi`, `aweme/cancel/collect/multi`, `series/cancel/collect/multi`.
- Friends/recommendation/visited features: `familiar/feed`, `familiar/atlist`, `user/recommend`, `view/user/visited/list`.
- Hot-topic video aggregation: `hot/search/video/list`, `api/suggest_words`.
- User management: `user/block`, `get/user/settings`, `notice/count`, `notice/del`, `commit/follow/request/approve`, `history/clear`.
- Social and shortening utilities: `social/count`, `web_shorten`, `multi/aweme/detail`.
- Legacy feed/search variants: `search/item`, `aweme/v2/web/module/feed`, `aweme/v2/web/aweme/stats`.
- IM and notification management: `im/user/info`, `im/user/active/status`, `im/resource/list/aggregation`, plus the native protobuf IM suite.
- Live category/partition browsing: `webcast/web/partition/detail/room/v2`.
- Danmaku management not exposed by the tvOS UI: `danmaku/conf/get`, `danmaku/delete_v2`.

## Verification commands

The following tests were run directly; no complete UI regression or `test-tv-scope.sh` invocation was used.

The path inventory was generated by extracting `/aweme/v*/web/...`, `/webcast/...`, and `live.douyin.com` string literals from both source trees, stripping quotes and duplicate paths, then comparing the sorted sets with `comm`.

- `DouTVJavaScriptTests/JavaScriptBridgeTests` with `DOUTV_LIVE_TEST=1`: passed.
- `DouyinAPILatencyTests/testLiveReadEndpointLatencyGridWhenEnabled`: passed; comments were explicitly marked as requiring tvOS WebKit, and login-only calls were recorded as skipped/fail-until-login rather than misreported as successful.
- `FeedViewModelTests/testWebKitFallbackCoversReadEndpointsWhenEnabled`: passed on tvOS 27.2 simulator.
- `FeedViewModelTests/testWebKitCommentsAndDanmakuWhenEnabled`: passed.
- `FeedViewModelTests/testLiveChatWebKitPollWhenEnabled`: passed.
- `FeedViewModelTests/testLiveAuthenticatedReadsAfterInteractiveLoginWhenEnabled`: passed with a real scanned login session; every authenticated operation completed without `TV_API_FAIL`.
- `DouTVUITests/testLiveAuthenticatedJourneyWithRealNetworkWhenEnabled`: passed in 137.656 seconds with no fixtures and real network; Recommendation, Following, Live Browser, Search, Messages, and My all appeared.
- `DouTVUITests/testProgressAndActionRailOwnDirectionsWithoutPaging`: passed.
- `DouTVWriteTests/FeedViewModelTests/testLiveAuthenticatedCommentWritesWhenEnabled`: passed with a real persisted session; comment like/undo and publish/delete completed.
- `DouTVWriteTests/FeedViewModelTests/testLiveAuthenticatedLikeWriteWhenEnabled`: verifies the empty-receipt state-confirmation path.
- `DouTVWriteTests/FeedViewModelTests/testLiveAuthenticatedWritesAfterInteractiveLoginWhenEnabled`: complete opt-in matrix; see the release notes for the individually observed results and the remaining follower-removal boundary.

