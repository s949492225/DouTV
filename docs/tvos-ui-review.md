# tvOS UI and Interaction Review

> This is an implementation review, not the design authority. The canonical executable contract is [`tvos-design-spec.md`](tvos-design-spec.md); it must be read completely before any UI or interaction change. If this review conflicts with the specification, the specification wins.

## Interaction contract

The target is a TV short-video surface rather than an iPhone page translated to a large screen.

| Input | Main video focus | Channel/action focus |
| --- | --- | --- |
| Up | Previous short | Move within the focused group |
| Down | Next short | Move within the focused group |
| Left | Seek backward about 10 seconds; retain video focus | Return toward video |
| Right | Seek forward about 10 seconds; retain video focus | Continue within utility group |
| Select | Reveal controls and focus the progress track | Activate focused control |
| Play/Pause | Tap toggles playback with visible state; double press refreshes the current feed | Tap toggles playback with visible state; double press refreshes the current feed |
| Menu | Close the topmost application layer, then reach navigation only when the stack is empty | Close one panel layer or return toward video |

The video retains a full-screen stable focus target during paging and horizontal seeking. The former feed-position ornament is removed because the native TabView navigation surface no longer exists.

On shorts screens, a single Play/Pause press toggles playback and shows an accessible “播放中” or “已暂停” badge. A second press within 0.38 seconds restores the prior play state and refreshes recommendations or the following feed. The transient state badge is cleared first, leaving only one top refresh badge to confirm network progress. Live playback retains its separate play/pause semantic.

## Visual hierarchy

1. Video remains the primary layer. Portrait content uses a blurred ambient background instead of crop-to-fill.
2. Top-level navigation is a controlled leading-anchored overlay, not a native `TabView` chrome bar. It follows the TV app's rounded smoky-glass hierarchy, 34 pt circular symbol badges, and complete white-capsule focus treatment, with a 320 pt `ultraThinMaterial` panel, 40 pt outer spacing on every side, 18 pt inner horizontal inset, 64 pt actions, and 10 pt action spacing; it is fully hidden from the active playback surface, and Menu closes any topmost layer first.
3. Playback state, buffering, retry guidance, and remote hints are centered as transient floating overlays. Startup connection owns the loading surface first; while it is visible, the refresh and buffering badges are suppressed. Once content has appeared, Shorts expose a delayed “正在加载视频” badge after 350 ms and an actionable retry/next failure page that owns focus.
4. Author, title, and music are anchored bottom-left; interaction actions are anchored bottom-right.
5. An 8 pt timeline and elapsed/duration labels appear only while controls are visible, with their content kept at least 60 pt above the bottom screen edge while only the gradient continues to the edge. Focus belongs only to the timeline: the track grows to 10 pt, gains a focused thumb, and sits inside a 2 pt white capsule with 12 pt horizontal/vertical track inset and a restrained glow, following the Apple TV player treatment. The status/time row remains outside the focus target with 16 pt separation. The music/original-audio line keeps at least 28 pt of visual clearance above the focused progress frame.
6. Comments use a floating right panel with 40 pt clearance on every side while the full-size video stays fixed and continues playing beneath it. Search is a full-width frosted page inside the 60 pt safe area. Its leading search field and submit button share one rounded smoky-glass control that fills the available page width rather than stopping at a 1,420 pt cap. The normal page uses a dark shadow-input trigger, and recent searches use a content-sized functional panel while result cards stay in the content layer. The title and search bar stay fixed while recent searches and hot-search results scroll independently; the first nine hot topics are shown before a full-width “查看完整热榜” action.
7. Live playback uses an isolated full-screen surface; its browser and horizontal content footer never reuse shorts paging. Footer cards allow two-line titles, and the footer header mirrors the currently focused channel name.
8. Focus on a transparent playback surface has no visible system focus card. Focus feedback belongs only to real action and transport controls.
9. Author detail follows the web profile hierarchy in the same 560 pt trailing-panel width used by comments and live chat, with 40 pt screen clearance on every side, an avatar, name/IP, a single-row text metric band, a two-line left-aligned bio, and a two-column works grid. The narrower panel scales both columns down so two complete work rows remain visible above the bottom safe boundary. Avatar-to-metrics, metrics-to-bio, mode-to-grid, and card-to-card boundaries are tested explicitly. Its container uses the same `ultraThinMaterial`, corners, border, highlight, and shadow treatment as the leading navigation panel, with no cover atmosphere or page-wide scrim.
10. Opening author detail keeps the live video full-screen with aspect-fill, hides the playback scrim and all transient feed chrome, and overlays the narrow page directly on the real video frame. The author page does not shrink the player, blur the video, or sample a cover background.
11. Profile keeps its identity header fixed while the selected library tab scrolls. Entering “My” while signed out does not auto-open a sheet or render a second login button; the complete identity header is the single focusable login entry. The scroll region starts below the metric row with explicit clearance. Messages is a top-level page; collected music, mixes, and series remain a secondary collections page.
12. The signed-in sidebar identity and login-success surface use the network account avatar and nickname. In the sidebar, the avatar sits leading and the single-line username is vertically centered beside it at the 21 pt secondary tier; login state remains available to accessibility without adding a second visible line. Following and followers are single-purpose list pages matching the replicated app: title with loaded/total count, avatar/name/signature rows, automatic paging, and a final “到底了” marker. Messages starts with the same friend-avatar strip as the reference: each avatar-plus-name card is one focus target that opens the existing author page, and the strip disappears when the signed-in following list is empty.
13. Search, Profile, Live Browser, Settings, About, and Messages render as independent full-screen destinations. Login, comment input, and search keyboard remain task modals. Task modals use regular material plus a 30% black backdrop and a 76% dark panel surface, while Settings and About never inherit modal sizing or a centered dialog frame. Content modules are left-aligned inside the page safe area. Comments, author detail, playback “More,” and live chat remain 40 pt inset trailing panels. Menu is the sole dismissal path.
    Full-page glass destinations are centered in the physical screen coordinate space with exactly 60 pt clearance on all four edges. The surface cannot derive a smaller or one-sided horizontal margin from an already-expanded safe area.
14. The compact playback Menu control is a 60×60 pt icon-only circular glass button. It has no visible “菜单” label and retains the full focus treatment and accessibility name.
15. Centered profile pages render directly over the profile content without an extra full-screen black scrim. Their glass samples the real underlying surface, while the covered profile remains disabled for directional input. Empty relation lists explicitly move focus to the retry control instead of leaving the panel without a focused element.
16. Relation pages replace the covered author/profile content instead of stacking another glass surface over it. Opening a relation user hides the covered relation page while the nested author page is visible; closing that author restores the same relation page and paging state.
17. Presentation ownership is executable in `DouTVCore`: global modal, side panels by depth, page overlays, playback controls, and playback are ranked explicitly. Only the highest layer owns focus and directional input; Menu dismisses one layer. All trailing panels share a 560 pt width, 40 pt screen clearance, 34 pt continuous glass corners, 24 pt content inset, and 12 pt focus clearance, and they float over an unchanged full-size playback surface. Adjacent focus targets use 16 pt spacing so the restrained 1.05–1.06 scale cannot cover neighboring surfaces. The author page's `作品 / 相关` choice is one 260×56 pt focus target whose border covers the complete button shape and toggles on Select.

## Author request verification

The native signature path remains the fast path: the app derives the page challenge cookie in Swift, captures the session `webid`, signs the browser-order 46-field author-post query, and applies SecSDK. When Douyin rejects that read, the app creates a hidden private-WebKit crawler through the MIT-licensed `AppleTVWebViewKit`; the crawler runs the same bundled author-post script inside the real Douyin page context so the page security SDK can supply dynamic `UIFID` and request signatures. Following DouDuo's page bridge, the internal request page uses a 1200×800 desktop environment and remains warm for two minutes; it waits for the XHR request hook and retries transient page results with short backoff. The view lives in a hidden, non-interactive host and never participates in focus or presentation. Real scanned login verification completed successfully: author page 1 returned 21 works at cursor `1787390277000`; page 2 returned 18 works at cursor `1776931200000`; cross-page IDs were disjoint. Signed-out second-page requests can still return an empty body, which is a platform session limitation rather than a native-signature or tvOS UI issue.

Relation fallback stays inside the author/profile context and retries after re-synchronizing cookies, the page security SDK, and the request bridge. Reuse is URL-specific, and a captcha intermediate page is reported as a verification requirement instead of waiting until a generic page timeout.

## Convenience decisions

- Search is a top-level leading-navigation destination and retains recent queries.
- Authentication is requested at the point of a like/collect action instead of after an optimistic failure.
- Search history is persisted on-device and offered before the keyboard flow.
- Comment rows open a reply composer; reply counts open a focus-isolated, paged thread where a specific reply can be targeted. The header “写评论” opens a top-level comment.
- Comment rows expose image thumbnails and a separate focusable translation action. Danmaku remains in the second tab and selecting a timed item seeks within the current video.
- Author profile uses the following/followers statistics themselves as relation-list entries, avoiding a second count display. Each user row can open another author page without replacing the video surface.
- Following and follower pages are single-purpose lists with a loaded/total title, avatar/name/signature rows, automatic paging, and a final “到底了” marker. The user’s own follower rows expose a separate focusable Remove action rather than relying on an unavailable long-press context menu; removal updates the list and total only after the native write succeeds.
- Author content switches between the required two-column works grid and network related recommendations inside the same panel. The profile shows only likes, following, and followers; it no longer displays a works count or grid-header count. The bio has explicit vertical clearance from the metric row.
- My follows the reference page structure: a fixed identity area with left-aligned single-row metrics “Likes, Following, Followers, Works,” followed by the library tabs “Works, Private Works, Likes, Collections, History, Watch Later.” One tab is visible at a time and the TV grid uses six columns.
- Library snapshots are keyed by a non-reversible account scope. Cache is shown first and then refreshed; cache never crosses login sessions.
- Sidebar > Settings opens a standalone full-screen page for quality, playback preferences, recommendation filters, and data/storage. Current-video playback controls and feedback actions are absent from Settings.
- Sidebar > About opens a standalone full-screen page. Version and project links precede release highlights so default focus keeps the top of the page visible. Menu returns to the sidebar.
- The short-video action rail is ordered Author, Like, Collect, Comments, More. More opens a 560 pt trailing panel containing current-video controls, refresh, watch later, and not-interested. Sharing is intentionally absent.
- Opening search or the comment input cover pauses the short feed and resumes only if it was playing; opening the read-only comments panel does not pause playback.
- Comment and live-chat input prioritize quick reactions and system dictation while retaining the complete tvOS keyboard flow. Each composer also exposes a QR-code “在手机上继续” path for the current short or live room.
- The top-level comment composer uses a compact 96 pt multi-line field for short comments instead of a large empty text well; the surrounding controls retain the standard 16–20 pt grouping rhythm.
- Closing any panel restores focus to the layer below it; only closing the final side panel returns focus to the video surface.
- Menu closes the topmost system sheet or app panel before it can close the leading navigation layer or reach the system.
- Whenever playback controls or the action rail are visible, that chrome is the topmost app surface for Menu, even when video focus is still active. One Menu collapses the controls and restores video focus; a short reopen guard absorbs duplicate Menu events. The sidebar opens only on a later Menu press after the controls are hidden.
- Selecting the video reveals controls and focuses the progress track. Up/down never page while controls are visible: Up moves to Author, Down moves to More, and the action rail returns to progress from its left edge or vertical boundary. The progress track owns horizontal seeking and remains focused.
- Focused progress supports Siri Remote touch-surface horizontal panning through a horizontal-only `UIPanGestureRecognizer` attached to the window input bridge. Translation maps proportionally to the video duration against the effective track width; the pending 10-second tap seek and directional paging are suppressed for the duration of the drag. Directional hold seeking remains available.
- Drag behavior mirrors QvPlayer's `startDrag` / `drag` / `endDrag`: during movement only the bar, thumb, and current-time preview change. No `AVPlayer.seek` is issued until release, at which point the final preview time is committed once as an absolute seek.
- `AVPlayerViewController` remains the playback surface reference but not the control implementation: its transport bar has native remote scrubbing, yet AVKit exposes no public API to extract only the timeline, choose the timeline as its first focus target, or preserve the Shorts paging, control-loop focus, Menu stack, and hold-speed semantics.
- Comment, search, login, relation, messages, collection, author, playback More, and live-chat surfaces have no visible dismissal controls. Live chat message rows are focusable static content, not empty buttons.
- Every side panel is an explicit input gate. Comments, playback More, author detail, relations, notices, collections, and live chat set their own focus immediately on appearance and disable the underlying video or covered panel for directional input while leaving the video's frame and layout unchanged. A declared covered relation page is also removed from the focus and accessibility trees. Arrow presses cannot page or seek until the panel closes; shorts Play/Pause refreshes the current feed while live playback keeps play/pause. Menu dismisses exactly one app layer per press, including a relation author stacked over a relation page.

## Accessibility

- Every action exposes a spoken label and current value.
- Focus states use scale, outline, shadow, and foreground contrast rather than color alone.
- Progress exposes a percentage label.
- Menu dismissal, search submit, login refresh, comment input, and live room cards have stable identifiers for automation.
- Playback state, double-press refresh, profile logout, settings groups, live failure recovery, and About project links have stable identifiers for automation.

## Automated verification

- Core unit tests cover feed paging, focus routing, presentation-layer priority, single-layer dismissal, playback directional gating, remote mapping, controls, completion policy, and formatting.
- macOS integration tests cover JavaScriptCore, request mapping, live Douyin feed/media, login QR generation, and live room discovery.
- tvOS unit tests cover fixture feed, HTTP(S)-only cover/avatar URL contracts, login QR, search, likes, script execution, and crypto vectors.
- Tests are selected by the directly changed surface. Relevant cases cover the five-item action rail and right-side More panel, full-screen Settings/About pages, My metric alignment and six-column library tabs, top-level Messages, search scopes, comment actions, search, live surfaces, and presentation ordering. Routine incremental work does not replay the complete regression.
- `testVideoSelectFocusesProgressWithoutChangingPlayback` verifies the timeline-only focus target, progress-to-status separation, bottom safe margin, and the focused visual capture. `testProgressAndActionRailOwnDirectionsWithoutPaging` verifies the progress/action-rail loop and horizontal seek without changing videos. `PlaybackScrubber` has Core tests for translation-to-duration mapping and clamped absolute target time.
- tvOS XCTest exposes `XCUIRemote` but no coordinate-drag API for the Siri Remote touch surface, so the proportional mapping is unit-tested and the live gesture path must still be manually checked on a physical Apple TV remote. The simulator's Device Hub currently exposes only directional remote buttons, not a draggable touch-surface control.
- Run `scripts/test-tv-scope.sh` with the affected Core, tvOS unit, and tvOS UI scopes after a navigation or focus change. Reserve the complete regression for cross-layer or release qualification; see [`testing.md`](testing.md).
