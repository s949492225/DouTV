# tvOS UI and Interaction Review

> This is an implementation review, not the design authority. The canonical executable contract is [`tvos-design-spec.md`](tvos-design-spec.md); it must be read completely before any UI or interaction change. If this review conflicts with the specification, the specification wins.

## Interaction contract

The target is a TV short-video surface rather than an iPhone page translated to a large screen.

| Input | Main video focus | Channel/action focus |
| --- | --- | --- |
| Up | Next short | Move within the focused group |
| Down | Previous short | Move within the focused group |
| Left | Open current author panel; a horizontal-dominant left swipe previews and commits the same panel | Return to video |
| Right | Focus the last-used action-rail button, default Author | Stay pinned at the right boundary |
| Select | Pause the current short, reveal the progress track, and focus it | Activate focused control; on the progress track, toggle playback |
| Play/Pause | Tap toggles playback with visible state; double press refreshes the current feed | Tap toggles playback with visible state; double press refreshes the current feed |
| Menu | Return progress/navigation/action focus to video; a later Menu opens navigation | Return to video; a later Menu opens navigation or exits author playback |

The video remains a full-screen stable focus target for paging. Left opens the current author panel on both the home feed and author playback; Right enters the persistent action rail's last-used target. Select pauses the current short before revealing and focusing the progress track. Once the track owns focus, Select toggles playback while keeping the track visible and focused. The former feed-position ornament is removed because the native TabView navigation surface no longer exists.

While the progress track owns focus, Up and Down are an explicit focus-trap exception: both presses are consumed and focus stays on the track. The action rail is entered from video-focus Right, never from the timeline. Left and Right update the target immediately with a duration-aware step; holding creates a continuous accelerated scrub without changing playback rate. The window press recognizer is the sole short/hold seek source, while SwiftUI directional handling only consumes focus movement, so one physical press cannot advance two steps. One seek may be in flight, newer targets supersede pending targets, and generation checks discard callbacks after paging or source replacement.

On shorts screens, a single Play/Pause press toggles playback and shows an accessible “播放中” or “已暂停” badge. A second press within 0.38 seconds restores the prior play state and refreshes recommendations or the following feed. The transient state badge is cleared first, leaving only one top refresh badge to confirm network progress. Live playback retains its separate play/pause semantic.

## Visual hierarchy

1. Video remains the primary layer. Active shorts and author-work playback preserve the complete original frame with aspect-fit at every width-to-height ratio; a blurred ambient background fills only the unused edges. The author-detail browsing backdrop is the explicit aspect-fill exception because all active-video chrome is already hidden.
2. Top-level navigation is a controlled leading-anchored overlay, not a native `TabView` chrome bar. It follows the TV app's rounded smoky-glass hierarchy, 34 pt circular symbol badges, and complete white-capsule focus treatment, with a 320 pt `ultraThinMaterial` panel, 40 pt outer spacing on every side, 30 pt inner horizontal inset, 64 pt actions, and 10 pt action spacing; it is fully hidden from the active playback surface, and Menu closes any topmost layer first. Insertion uses a 0.24-second fade, at most 36 pt leading travel, and a 1.5% leading-anchored scale rather than a full-width drawer; removal fades over 0.18 seconds, and Reduce Motion resolves directly.
    Functional glass adds a clipped 22%–30% neutral smoke gradient over the system material so bright red, white, and high-detail video frames cannot wash out inactive labels. The layer remains translucent and stays below the 35% bright-media guidance.
3. Playback state, buffering, retry guidance, and remote hints are centered as transient floating overlays. Startup is cache-first: a ten-minute, stable-account-scoped snapshot restores only unseen recommendation items before the signed network refresh completes, so a relaunch cannot replay the previous queue. With no usable unseen snapshot, the app presents a separate edge-to-edge startup page using the complete transparent project lockup extracted directly from the App Icon, preserving the original graphic-to-`tv` proportion, with a system progress indicator below. The lockup has no white, dark, or rounded card background and is intentionally larger than a standard tvOS icon. It also has no menu or navigation surface; the focusable page keeps remote input inside the app, and Menu is consumed without opening navigation or escaping to the system until startup resolves to content or an explicit error. Refresh and buffering badges stay suppressed until the first content exists. Once content has appeared, Shorts expose a delayed “正在加载视频” badge after 350 ms and an actionable retry/next failure page that owns focus.
4. Passive leading navigation/back glyphs, the author/title/music band, and the right action rail are persistent. Neither leading glyph enters the focus tree. They do not disappear with the timeline; only a higher panel or author-detail cover hides them.
5. A neutral-white timeline and elapsed/duration labels exist only after Select reveals the progress layer. The 4 pt resting track and 8 pt focused track layer translucent background, buffered progress, and elapsed progress in white; the 14 pt thumb is also white, with no transport blue. The track container uses 72 pt side insets, the track adds another 12 pt, and the status row uses an 84 pt inset. The focus target sits inside a 1.5 pt white capsule and a restrained halo. The status/time row remains outside the focus target and its bottom edge lands directly on the 60 pt safe line. The metadata container has no additive bottom padding because its root already lies inside the 60 pt vertical safe area; the final music line therefore meets the safe-area edge. A 95 pt visual offset keeps the music-line accessibility edge at least 24 pt above the progress focus frame, matching the roughly 24 pt visual gap below the track. When progress hides, no timeline, status row, thumb, target overlay, or layout spacer remains, and the offset animates back to zero so persistent metadata returns exactly to the lower position.
6. Comments use a floating right panel with 40 pt clearance on every side while the full-size video stays fixed and continues playing beneath it. Search is a plain page inside the 60 pt screen boundary with no page-sized glass card. Its “搜索” title begins 36 pt after the passive menu glyph and is vertically centered with it. The leading search field and submit button share one rounded smoky-glass control that fills the available page width rather than stopping at a 1,420 pt cap. Search history and hot-search blocks remain local functional surfaces. Focus entering a scope tab selects it immediately; tabs are text-and-underline controls with 26 pt spacing, no card background, and no confirmation press. Results follow the reference app: one plain user row above a divider in General, two-column plain user rows in Users, a fixed six-column 3:4 video grid, and 3:4 covers for live rooms. User rows and result cards never change width when focused; inset borders, brightness, and shadow stay inside the scroll content.
7. Live playback is a separate app-root playback route, not a `fullScreenCover` owned by the browser or Search page. The browser or Search surface remains the source return context but leaves the active focus tree while `route.live.playback.page` owns input; Menu closes the playback page, restores the source surface, and then re-enables that page's retained card focus. Its persistent header starts with the same passive 60 pt back glyph used by other independent players, followed by a 64 pt host avatar, host name, room title, and audience metrics; the former `LIVE` capsule is removed from the player header while browser cards retain the live badge. Its browser and horizontal content footer never reuse shorts paging. Live chat is a trailing overlay rather than a split column, so opening it keeps the player edge-to-edge and visually unchanged beneath the same 600 pt, 40 pt-inset glass panel used by short-video panels. Footer cards allow two-line titles, and the footer header mirrors the currently focused channel name. Live playback is real-time only: Left/Right are inert and no timeshift or “Return to live” action exists. When a room exposes multiple HLS qualities, the control rail includes a single-line `清晰度` entry with the active quality inline; a focus-isolated trailing panel switches between auto and the normalized original/blue-ray/super-clear/high-clear/standard keys. The preference persists across rooms, falls back to auto when absent, and reselects the quality control after a successful switch.
8. Focus on a transparent playback surface has no visible system focus card. Focus feedback belongs only to real action and transport controls.
9. Author detail and every other trailing panel use the same 600 pt width. The author panel keeps 40 pt screen clearance and a fixed 24 pt content inset on all four sides. Its 552 pt-wide profile cover maintains the 3:1 ratio (`552÷3=184 pt`), uses one 24 pt continuous corner treatment, and contains the 128 pt avatar, a two-line name reservation, Douyin ID, and follow action inset another 20 pt from the cover edge. The multiline bio and IP follow below; the panel then shows a transparent metric band and a works-only two-column grid with 0.90 cards. There are no works/related mode tabs. A short profile fully displays the first two rows; a multiline bio may push the grid down and scroll. The focused card, growth, outline, and glow remain inside the same 24 pt content boundary. Selecting a work opens the separate author player. Its panel cache and the source panel cache are independent instances; returning restores the source instance's exact queue, cursor, focus, scroll position, and “刚刚看过” state.
10. Opening author detail keeps the live video full-screen with aspect-fill, hides the playback scrim and all transient feed chrome, and overlays the narrow page directly on the real video frame. The author page does not shrink the player, blur the video, or sample a cover background.
11. Profile keeps its identity header fixed while the selected library tab scrolls. Entering “My” while signed out does not auto-open a sheet or render a second login button; the complete identity header is the single focusable login entry. The scroll region starts below the metric row with explicit clearance. Messages is a top-level page; collected music, mixes, and series remain a secondary collections page.
12. The signed-in sidebar identity and login-success surface use the network account avatar and nickname. In the sidebar, the avatar sits leading and the single-line username is vertically centered beside it at the 21 pt secondary tier; login state remains available to accessibility without adding a second visible line. Following and followers are single-purpose list pages matching the replicated app: title with loaded/total count, avatar/name/signature rows, automatic paging, and a final “到底了” marker. Messages starts with the same friend-avatar strip as the reference: each avatar-plus-name card is one focus target that opens the existing author page, and the strip disappears when the signed-in following list is empty.
13. Search, Profile, Live Browser, Settings, About, and Messages render as section content inside the same persistent `TVRootPage`; switching sections changes content without pushing another route node. Login, comment input, and search keyboard remain task dialogs. Task dialogs use regular material plus a 30% black backdrop and a 76% dark panel surface, while Settings and About never inherit dialog sizing or a centered dialog frame. Content modules are left-aligned inside the page safe area. Comments, author detail, playback “More,” and live chat remain 40 pt inset trailing panels. Menu is the sole dismissal path.
    Every non-playback navigation root uses the same plain-page coordinate system with exactly 60 pt clearance on all four edges. Its 32 pt title shares the menu glyph's horizontal band, begins 36 pt to the right of the glyph, and is never exceeded by section, card, or state text. No page-title subtitle is rendered.
14. Each playback route keeps a 60×60 pt passive leading glyph: a navigation symbol on the main player and a back symbol on author playback. Both use `.allowsHitTesting(false)`, neither is a focus target, and neither responds to Select. Physical Menu is the only navigation opener and final back action.
    Playback chrome uses physical-screen coordinates. The feed root ignores inherited container safe-area insets, then applies the canonical 60 pt overscan margin exactly once to the leading glyph, top status layers, metadata, toast, and progress. This prevents a 60 pt system inset and a 60 pt padding from stacking into roughly 120 pt.
15. Centered profile pages render directly over the profile content without an extra full-screen black scrim. Their glass samples the real underlying surface, while the covered profile remains disabled for directional input. Empty relation lists explicitly move focus to the retry control instead of leaving the panel without a focused element.
16. Following and followers are independent application-root page routes. The shared list implementation does not create a `RelationsRoute` or `profileRoot` concept: `route.following.page` and `route.followers.page` are ordinary root-stack entries over the still-mounted My section. Opening a listed user pushes the author-playback page route with its author panel already visible; the source list page remains mounted but leaves input and accessibility ownership. The first Menu closes only the author panel, the second Menu restores the same list page, pager, scroll position, and user-row focus, and the third returns to the originating Following or Followers metric.
17. Presentation ownership is executable in `DouTVCore`: global modal, side panels by depth, page overlays, playback controls, and playback are ranked explicitly. Only the highest layer owns focus and directional input; Menu dismisses one layer. All trailing panels share a 600 pt width, 40 pt screen clearance, 34 pt continuous glass corners, a fixed 24 pt content inset, and 12 pt focus clearance, and they float over an unchanged full-size playback surface. Adjacent focus targets use 16 pt spacing so the restrained 1.05–1.06 scale cannot cover neighboring surfaces. The author page is works-only and has no mode-row focus target.
18. Short-video playback uses a bounded three-item preload window without recreating every feed row's player. The pool remains at three entries regardless of low-power, network, or thermal state; the immediate successor uses the system low-latency forward-buffer target and runs `preroll`, while farther entries retain a 15-second buffer. Recently useful adjacent entries are preserved to avoid A–B–A churn. Backgrounding, leaving the short-video feed, and memory warnings release the pool, then normal content presentation rebuilds it. Recommendation and Following retain the current work and actual time per channel; a Menu round trip through another root section restores the same frame paused rather than loading from zero or auto-playing. Paging, Play/Pause, likes, collects, pagination, login return, and normal interactions preserve hidden progress; the persistent chrome remains rendered.
19. The Live Browser keeps its menu-adjacent title and refresh action in a fixed header outside the vertical scroll surface. Loading uses a stable shelf/grid skeleton, and the refresh button owns focus while no channel is available. Card shelves reserve 32 pt horizontal and 24 pt vertical focus clearance so the 1.055 scale, rounded outline, and shadow never consume the page boundary. The vertical `ScrollView` adds 60 pt trailing content clearance and uses unique `followed:<id>`, `featured:<id>`, and `grid:<id>` anchors so a current or retained card is scrolled into view before focus restoration.
20. Live focus restoration prefers the current channel, then the retained logical ID, then a same-container fallback, then the first available shelf. Data changes while the full-screen player is presented do not reset the covered browser, and focus requests are generation-guarded so stale delayed tasks cannot focus a removed card.
21. Action-rail movement uses `FocusRouter` with the focused button's own identity as the source. Every vertical press resolves exactly one adjacent target and pins at Author or More; left returns to video, right stays pinned. Video left opens the current author panel on both the home player and author playback, video right restores the last action target, and no video-focus direction invokes Seek.
22. Author work cards use a 0.90 width-to-height ratio inside the 600 pt author panel. A short profile fully shows the first two rows; a multiline bio may scroll the grid. Focused cards keep at least 10 pt visual separation from adjacent rows and preserve the same 24 pt scroll-viewport inset above and below.
23. Guest message failures disable the category tabs from focus and make Retry the only focus owner. Closing comments, author details, or More removes the panel without an exit animation, revokes the input gate, rebuilds the video focus surface when needed, and returns focus to video with playback chrome hidden.
24. Author playback is a separate full-screen route with a persistent passive back glyph and no focusable navigation control. Up/down remain one-step movements inside a queue filtered to the source author; Left opens the author panel, Right enters the action rail, and near the tail pagination filters non-author or unplayable records, deduplicates by work ID, and appends without changing the current item. Author, Comments, and More panels open inside this route rather than falling back to the home feed. Opening any author panel immediately pauses the current video while preserving its frame and time; closing the panel keeps it paused. The page owns a separate author-panel cache that seeds its grid from the active player queue and reuses its own profile, works, pagination, focus, and “刚刚看过” state. Playback-page author panels start at the first available work instead of relocating to the current video. Closing and reopening restores the user's retained work and position. Selecting another work from this panel performs one in-place page switch and closes the panel; it never pushes a nested player or creates a second session. On dismissal, no queue, cursor, focus, or “刚刚看过” state is merged into the source panel; the source instance returns exactly as it was before author playback opened.

## Author request verification

The native signature path remains the fast path: the app derives the page challenge cookie in Swift, captures the session `webid`, signs the browser-order 46-field author-post query, and applies SecSDK. When Douyin rejects that read, the app creates a hidden private-WebKit crawler through the MIT-licensed `AppleTVWebViewKit`; the crawler runs the same bundled author-post script inside the real Douyin page context so the page security SDK can supply dynamic `UIFID` and request signatures. Following DouDuo's page bridge, the internal request page uses a 1200×800 desktop environment and remains warm for two minutes; it waits for the XHR request hook and retries transient page results with short backoff. The view lives in a hidden, non-interactive host and never participates in focus or presentation. Real scanned login verification completed successfully: author page 1 returned 21 works at cursor `1787390277000`; page 2 returned 18 works at cursor `1776931200000`; cross-page IDs were disjoint. Signed-out second-page requests can still return an empty body, which is a platform session limitation rather than a native-signature or tvOS UI issue.

Relation fallback stays inside the author/profile context and retries after re-synchronizing cookies, the page security SDK, and the request bridge. Reuse is URL-specific, and a captcha intermediate page is reported as a verification requirement instead of waiting until a generic page timeout.

## Convenience decisions

- Search is a top-level leading-navigation destination and retains recent queries.
- Search scope selection follows focus without a second Select press. Requests are generation-guarded so a stale tab cannot overwrite the current results or clear the active loading state.
- Search submission uses the focused tab and the trimmed keyword. The keyboard presents a Search return action; its full-width in-app submit control remains reachable from every suggestion row without geometric focus gaps.
- Search validates HTTP 200 business responses as well as transport status. Douyin code `2483` is treated as a login requirement, allowing the hidden WebKit context to retry instead of accepting an empty native page.
- Search follows the replicated app's anti-risk-control policy without bypassing verification: requests are serialized with 1.2 second spacing in the warm hidden `/jingxuan` page, execute search in the page's own security environment instead of first sending a page-only request through JavaScriptCore, and retry `search_nil_type=verify_check` after 3 and 6 seconds. A 24-second whole-operation timer prevents the page SDK or retry loop from hanging the app. If verification still fails, the scoped error state focuses Retry.
- Search routing explicitly preserves scope ownership: Down from the field enters the current tab, Up from a result restores that tab, and Down from the General user row enters the first video.
- Authentication is requested at the point of a like/collect action instead of after an optimistic failure.
- Search history is persisted on-device and offered before the keyboard flow.
- Comment rows open a reply composer; reply counts open a focus-isolated, paged thread where a specific reply can be targeted. The header “写评论” opens a top-level comment.
- Comment rows expose image thumbnails and a separate focusable translation action. Danmaku remains in the second tab and selecting a timed item seeks within the current video.
- Author profile uses the following/followers statistics themselves as list entries, avoiding a second count display. Each statistic pushes its dedicated application-root follow-list page; each user row then pushes the existing full-screen author-playback page instead of opening an in-panel nested author surface.
- Following and follower pages are single-purpose lists with a loaded/total title, avatar/name/signature rows, automatic paging, and a final “到底了” marker. The user’s own follower rows expose a separate focusable Remove action rather than relying on an unavailable long-press context menu; removal updates the list and total only after the native write succeeds.
- Author content is a works-only two-column grid. Removed mode tabs do not leave a hidden related-mode request or focus state. The profile shows only likes, following, and followers and does not display a works count. The bio has explicit vertical clearance from the metric row.
- My follows the reference page structure: a fixed identity area with left-aligned single-row metrics “Likes, Following, Followers, Works,” followed by the library tabs “Works, Private Works, Likes, Collections, History, Watch Later.” One tab is visible at a time and the TV grid uses six columns.
- Library snapshots are keyed by a non-reversible account scope. Cache is shown first and then refreshed; cache never crosses login sessions.
- Sidebar > Settings opens a standalone full-screen page for quality, playback preferences, recommendation filters, and data/storage. Current-video playback controls and feedback actions are absent from Settings.
- Sidebar > About opens a standalone full-screen page. Version and project links precede release highlights so default focus keeps the top of the page visible. Menu returns to the sidebar.
- The short-video action rail is ordered Author, Like, Collect, Comments, More. More opens a 600 pt trailing panel containing current-video controls, refresh, watch later, and not-interested. Sharing is intentionally absent.
- Opening a non-video root section or an author panel pauses the short feed. Returning through Menu restores the same work and time but leaves it paused until Play/Pause; opening the read-only comments panel does not pause playback.
- Live playback starts with controls hidden and the player surface focused. Selecting it reveals a focus-isolated action rail: optional Follow, optional Quality, Chat, and Browse. The first available action owns focus. Play/Pause remains the only playback-toggle input and is not a focusable button; the control layer shows a passive playback-state capsule. Up/down move through the action rail without relying on geometry across containers.
- Live item readiness is tracked separately from buffering. The central loading surface appears only before the current player has ready media; a ready stream that temporarily waits continues to show its play state without a blocking loader. A better HLS URL discovered while playback is already ready is retained for a future reconnect instead of interrupting the active stream.
- Live footer opening scrolls the current channel into view before focusing it. Footer/channel switches preserve footer ownership, and focus tasks are cancelled or invalidated when a layer closes.
- Live controls, footer, and chat share a 350 ms Menu burst guard. One Menu closes one layer; a duplicate Menu event cannot immediately return from the player to the browser. Play/Pause changes playback without changing the currently visible control or footer layer.
- Comment and live-chat input prioritize quick reactions and system dictation while retaining the complete tvOS keyboard flow. Each composer also exposes a QR-code “在手机上继续” path for the current short or live room.
- Comment, search, live-chat, danmaku, login-code, and blocked-keyword inputs share one full-width (or intentionally fixed-width), 72 pt high, 20 pt continuous-corner surface with 20 pt horizontal inset. The visible 3 pt focus outline is drawn inside the complete container, not around the hidden TextField content box; horizontal stacks no longer collapse the surface to intrinsic text width. The main Search trigger and submit button remain one continuous control with an inset `strokeBorder`. The real TextField remains interactive but visually suppressed so tvOS keeps its keyboard activation without drawing a second white pill. The input shell combines its internal editing state with the owning panel's focus state, so moving to an emoji or action immediately removes the input outline and halo.
- Comment, reply, danmaku, and live-chat input previews all subscribe to the same official emoji catalog. Official images remain preferred; common official tokens have local Unicode fallbacks when an image is still loading or unavailable. Every input preserves 44 pt from adjacent emoji, suggestion, error, or action content, including the blocked-keyword add row.
- Liquid Glass audit: the project contains no manual `glassEffect`, `GlassEffectContainer`, or `.buttonStyle(.glass)` calls. Glass is limited to functional navigation, trailing panels, input/task surfaces, media controls, badges, and passive navigation glyphs. Every direct `ultraThinMaterial` control now routes through `TVAdaptiveGlassFill`, which switches to a near-opaque panel fill under Reduce Transparency. Content-layer buttons, cards, settings choices, library tabs, and search scope tabs intentionally use monochrome white fills, underline/inset outlines, scale, white focus glow, and shadow rather than glass, matching `liquid-glass.md > Layer discipline` and the canonical tvOS focus contract. Every custom focus style includes a white glow except the intentionally invisible full-screen video focus surface.
- Horizontal focus audit: search suggestions/results, comment and danmaku rows, comment emoji, author works and mode tabs, profile library grids/tabs, settings groups, collections tabs/grid, notices rows/tabs/friend strips, and live browser shelves/grids reserve explicit edge gutters sized for scale, outline, and glow. Focused content cannot touch or be clipped by a scroll viewport or rounded panel boundary.
- Closing any panel restores focus to the layer below it; only closing the final side panel returns focus to the video surface.
- Menu closes the topmost system sheet or app panel before it can close the leading navigation layer or reach the system.
- When progress, navigation, or an action-rail button owns focus, one Menu returns focus to video and shows “上下键切换视频”; a short reopen guard absorbs duplicate events. The sidebar opens only on a later Menu from video. Author playback exits to author detail on that later Menu.
- Selecting the video pauses the current short, reveals only the progress layer, and focuses the track. Up and Down are both consumed on the track and cannot page the feed or enter More. Progress left/right owns an immediate duration-aware seek, continuous accelerated hold scrubbing, and touch-surface panning. Select on the focused track toggles playback without hiding the track or moving focus.
- Five seconds without interaction while playing first restores video focus, then removes the progress layer, then shows a non-focusable 1.8-second “上下键切换视频” hint. Paused progress never starts auto-hide; drags, holds, panels, login covers, and system overlays cancel or suspend it.
- Focused progress supports Siri Remote touch-surface horizontal panning through a horizontal-only `UIPanGestureRecognizer` attached to the window input bridge. Translation maps through a nonlinear acceleration curve against the effective track width, with a 90-second maximum span and no fixed 50% factor. Tap seeking and directional paging are suppressed for the duration of the drag.
- Horizontal taps update the preview target and current-time label immediately. The duration tiers are 1, 2, 3, 5, 10, and 15 seconds; there is no 310 ms first-response wait. Holding continuously advances the target, while the seek queue keeps only one AVPlayer seek in flight and retains the latest pending target.
- Drag behavior keeps the service's existing `startDrag` / `drag` / `endDrag` staging while adding bounded preview seeks: movement always updates the bar, thumb, current-time and central target first. PlaybackController may issue low-frequency preview seeks, but never more than one at a time; release discards the pending preview and commits the latest absolute target. Player periodic-time callbacks cannot overwrite scrubbing, seeking, or settling targets. Cancelled gestures and zero-displacement pans clear the preview without a final seek.
- `AVPlayerViewController` remains the playback surface reference but not the control implementation: its transport bar has native remote scrubbing, yet AVKit exposes no public API to extract only the timeline, choose the timeline as its first focus target, or preserve the Shorts paging, control-loop focus, Menu stack, and hold-speed semantics.
- Comment, search, login, relation, messages, collection, author, playback More, and live-chat surfaces have no visible dismissal controls. Live chat message rows are focusable static content, not empty buttons.
- Every side panel is an explicit input gate. Comments, playback More, author detail, and live chat set their own focus immediately on appearance and disable the underlying video or covered panel for directional input while leaving the video's frame and layout unchanged. Root pages such as Following, Followers, Collections, and playback use the application route stack instead. The same navigation gate removes covered content from accessibility focus. Arrow presses cannot page or seek until the top layer closes; a shorts Play/Pause press toggles playback, a second press within 0.38 seconds refreshes the current feed, and live playback keeps play/pause. Menu dismisses exactly one app layer per press.

## Accessibility

- Every action exposes a spoken label and current value.
- Focus states use scale, outline, shadow, and foreground contrast rather than color alone.
- Progress exposes a percentage label.
- Menu dismissal, search submit, login refresh, comment input, and live room cards have stable identifiers for automation.
- Playback state, double-press refresh, profile logout, settings groups, live failure recovery, and About project links have stable identifiers for automation.

## Automated verification

- Core unit tests cover feed paging, focus routing, presentation-layer priority, single-layer dismissal, playback directional gating, remote mapping, controls, completion policy, formatting, and the orientation-independent complete-frame presentation policy.
- macOS integration tests cover JavaScriptCore, request mapping, live Douyin feed/media, login QR generation, and live room discovery.
- tvOS unit tests cover fixture feed, HTTP(S)-only cover/avatar URL contracts, login QR, search, likes, script execution, and crypto vectors.
- Tests are selected by the directly changed surface. Relevant cases cover the five-item action rail and right-side More panel, full-screen Settings/About pages, My metric alignment and six-column library tabs, top-level Messages, search scopes, comment actions, search, live surfaces, and presentation ordering. Routine incremental work does not replay the complete regression.
- `testVideoSelectFocusesProgressAndPausesPlayback` verifies progress is hidden initially, Select pauses the current short without changing content, the timeline owns focus, paused progress does not auto-hide, Play/Pause resumes before the 5-second hide, Menu returns metadata exactly to its lower anchor, and Up preserves a full-screen focused player surface without revealing progress. `testProgressAutoHidesAfterFiveSecondsAndRestoresVideoFocus` verifies paused progress remains visible indefinitely until Play/Pause resumes, then the 5-second timer, video-focus restoration, hidden layout, and 1.8-second hint run. `testProgressConsumesVerticalInputAndActionRailRemainsSeparate` proves Up and Down remain on the timeline; Select toggles playback while keeping the track visible and focused; one Right press advances exactly one five-second fixture step; and the separate action rail still returns to video with one Menu. `testProgressHoldScrubsWithoutLeavingTimeline` and `testRepeatedHorizontalPressUpdatesTargetImmediately` preserve hold and independent repeated-press accumulation. `PlaybackTransportState` and `PlaybackSeekQueue` tests cover frozen preview time, settling, latest-target supersession, and stale-preview rejection.
- `testLiveRoomOrdersDistinctHLSFallbacks` verifies preferred ordering and de-duplicates backup HLS URLs.
- `testDanmakuScriptMapsTimedItems` verifies the 30-second window parameters; `testLiveDanmakuWindowsReadWhenEnabled` accepted and returned non-empty danmaku for all six sampled real feed items.
- `testWebKitCommentsAndDanmakuWhenEnabled` verifies the private WebKit page context returns a successful comment JSON response and non-empty danmaku for a real feed item on the tvOS simulator.
- `testLiveChatWebKitPollWhenEnabled` verifies the hidden live-room page exposes rendered chat rows without participating in app focus.
- `testLiveAuthenticatedJourneyWithRealNetworkWhenEnabled` runs without UI fixtures, waits for a real QR login when necessary, and verified actual Recommendation, Following, Live Browser, Search, Messages, and My surfaces. The run passed in 137.656 seconds; the Following capture still showed a transient video-loading state, tracked as a performance follow-up rather than an interface failure.
- `testMessagesRetryOwnsFocusWhenGuest` verifies the failed message page exposes only Retry as the actionable focus target and Menu restores the leading navigation.
- `FocusAndFormattingTests` verifies inert live Left/Right input, Follow→Quality→Chat→Browse rail movement with pinned boundaries, initial-only live loading, current-channel browser preference across shelves, and retained logical focus fallback.
- `testAuthorWorkOpensScopedPlayerWithoutMenuAndMenuRestoresAuthorPage` verifies the separate author player, persistent title/action chrome, absence of the navigation Menu button and progress-at-launch, Select pause, Play/Pause resume followed by 5-second auto-hide and hint, left/right action-rail focus, author-only Up/Down paging, paused author-panel entry and dismissal, first-work author-panel focus without current-work relocation, cached repeated author-panel presentation, Comments/More staying inside the route, single-layer Menu return, and exact source-panel restoration. `testAuthorPanelOpensAtFirstWorkAndSwitchesInsideAuthorPlayer` verifies that selecting another work from an author-playback panel keeps the same route/session and changes only the current video. `testSecondaryAuthorPanelCloseReopenPreservesFocusedWorkPosition` verifies that closing and reopening a secondary panel restores the same work and frame. `AuthorWorksPagerTests` verifies page merging, duplicate filtering, and cursor progression.
- `testLiveBrowserPlayerAndContentFooterUseSeparateFocus` verifies player launch focus, inert live Left/Right, footer/chat isolation, first-action focus, Menu restoration, and the live-chat overlay geometry. Its retained `live-chat-floating-panel` capture confirms the panel remains a 600 pt floating surface with 40 pt screen clearance while the live image continues behind it instead of being split or compressed. `testLiveReadyBufferingDoesNotShowInitialLoader` proves a ready stream in a waiting state does not regain the central loader.
- `testLiveBrowserKeepsHeaderAndCanReachLongGridBottom` uses a delayed 18-channel fixture, verifies loading focus on Refresh, a fixed page header, focused-card side clearance, vertical navigation into the long grid, and the final grid card fully above the 60 pt bottom safe boundary.
- `testSearchScopesSelectOnFocusWithoutConfirmation` verifies all four tabs change selection from directional focus alone, with no Select press, while staying inside the plain page's symmetric 60 pt screen boundary.
- `testSearchHotTopicSubmissionShowsResults` verifies a submission replaces the landing panels with results, the General user row receives focus and stays within the scroll content, Down reaches the first video, and Up restores the General tab.
- `testSearchFieldOpensShadowKeyboardComposer` enters text in the native keyboard flow, dismisses the system keyboard, reaches the full-width in-app submit control, and verifies result rendering.
- Initial result autofocus is limited to a submitted query or a completed scope load. Pagination completion cannot reacquire focus, and an empty verification/error result explicitly owns focus on Retry.
- Search UI fixtures start directly on the search destination through `DOUTV_UI_START_SECTION`, so scoped cases do not repeat unrelated feed and sidebar setup. The three final cases ran in 14.8, 15.5, and 15.9 seconds.
- `testLiveControlStateSurvivesFollowAndPlayPauseCommands` verifies hidden controls stay hidden after Play/Pause, Follow state and action-rail focus survive, and the passive playback-state label changes while no focusable playback button exists.
- `testLiveDuplicateMenuDoesNotEscapeCurrentLayer` verifies duplicate Menu events close only Controls or Footer, restore player focus, and never return the player to the browser.
- `tv-feed-chrome-ui` now covers persistent chrome with hidden progress, directional paging in both directions, progress preservation, sidebar focus isolation, and the active/next/previous playback handoff. `PlayerStateTests` verifies progress defaults hidden and paging/playback reload cannot reveal it.
- tvOS XCTest exposes `XCUIRemote` but no coordinate-drag API for the Siri Remote touch surface, so the proportional mapping is unit-tested and the live gesture path must still be manually checked on a physical Apple TV remote. The simulator's Device Hub currently exposes only directional remote buttons, not a draggable touch-surface control.

### v0.2.43 focused conformance

- `PlayerStateTests` (12) and `FocusAndFormattingTests` (15) pass, covering hidden-by-default progress, persistent state separation, video horizontal focus navigation, action-rail boundaries, author playback routing, and the five-second policy.
- Seven tvOS unit cases pass for fixture launch, paging, Play/Pause, seek without presentation, login-cover round trip, author entry/exit, and playback reload.
- Focused UI journeys pass for persistent main-player chrome, Select focus/layout, five-second auto-hide and hint, progress/action-rail/More traversal, single-layer Menu then sidebar, sidebar focus isolation, inert video Left, video Right focus navigation, video hold without Seek, progress double-tap accumulation, More panel, Play/Pause preservation, and the full author-playback journey.
- Captures at 1920×1080 confirm the timeline is absent at launch and after auto-hide, metadata uses the lower no-progress position, Select raises metadata while adding the timeline, the focus ring wraps only the track, no large white video focus card appears, the author player retains persistent chrome without a navigation glyph, and the sidebar/More panel own the focused white capsule while underlying video remains visible but input-disabled.
- Reduce Transparency was enabled in tvOS 27.2 simulator system preferences and the simulator was rebooted. The sidebar and More panel rendered their near-opaque dark fallback with unchanged focus borders and text hierarchy.
- The tvOS 27.2 simulator runtime reports that Increase Contrast is unsupported and rejects `simctl ui … increase_contrast enabled`. The implementation uses semantic white/black opacity plus scale/outline/shadow feedback; actual Increase Contrast remains a physical-device or newer-runtime manual check rather than claimed simulator evidence.

Section 10 was reviewed item by item. Playback-specific and affected cross-layer entries were re-verified by the cases above. Profile, search, messages, relation, and live implementations were not changed by this release; their existing focused evidence remains applicable and the scoped workflow intentionally did not replay their full suites.
- Run `scripts/test-tv-scope.sh` with the affected Core, tvOS unit, and tvOS UI scopes after a navigation or focus change. Reserve the complete regression for cross-layer or release qualification; see [`testing.md`](testing.md).

### v0.2.44 playback stability conformance

- v0.2.44 fixes the real-use layout regression where hiding progress left metadata at the raised position. The metadata container now stays at its 60 pt layout anchor and uses only a reversible 136 pt visual offset.
- Active playback is aspect-fit for every orientation and aspect ratio. The previous orientation-dependent `resizeAspectFill` path is removed, so wide content is no longer edge-cropped. The author-detail browsing backdrop remains the one deliberate aspect-fill context.
- `PlayerLayerView` applies player and gravity changes inside a disabled Core Animation transaction, and the feed-level animation no longer wraps the `AVPlayerLayer` during current-item changes. This prevents stale geometry, stretching and one-frame distortion during adjacent-video handoff.
- Real HLS buffering can publish a transient not-playing state. The progress timer now cancels on that transition and restarts when playback resumes while progress is still visible, instead of depending on a single deadline snapshot.
- Verification is limited to the directly affected Core, tvOS unit, and focused playback UI cases plus generic tvOS builds; unrelated suites are not replayed for this patch.
- The focused UI case passed in 22.215 seconds and checks both Menu-driven and five-second automatic progress hides against the exact lower metadata anchor before switching videos. Generic Debug test build and Release build both succeeded.
- A real-network tvOS 27.2 run loaded an actual portrait short at 608×1080 inside a 1920×1080 frame, with only ambient background in the side fields. The same content still had all 1080 rows visible after adjacent-video handoff and player updates. Select exposed progress; after seven seconds the real HLS stream remained playing, progress disappeared, and metadata returned to the lower 60 pt-anchored position.

### v0.2.45 playback, feed, danmaku, and author-cache conformance

- v0.2.45 removes the duplicate bottom inset from the hidden metadata state. The chrome root already respects tvOS's approximately 60 pt vertical safe area, so the prior additional 60 pt bottom padding plus 26 pt internal bottom padding produced an excessive roughly 146 pt gap.
- The metadata now has top padding only in the hidden state. The final music line reaches the system safe-area boundary instead of adding another safe-area-sized inset.
- The progress-visible offset remains 136 pt. With the duplicate hidden-state inset removed, this brings the visible metadata down 86 pt so the music line and progress track read as one transport module instead of leaving over 100 pt of empty space.
- The focused playback UI case measures the hidden music-line bottom margin at 48–78 pt and the visible music-to-progress gap at 24–64 pt, then preserves the existing Menu/auto-hide round-trip and adjacent-video checks.
- Recommendation filtering now follows the reference app's account-scoped seen history: up to 5000 IDs, guest/account isolation, current-queue exclusion, page-ID deduplication, and a bounded multi-page fill toward six fresh videos. Selecting the already active Recommendation sidebar row performs an explicit refresh.
- The account cache scope is derived from the stable `uid_tt` identity, never rotating session credentials. Existing session-scoped recommendation-history files migrate once into the stable namespace, and cold-start snapshots pass through the same unseen filter as network pages. This prevents a relaunch from replaying the queue that was already watched.
- Following retains its sequence/current item across channel switches, merges new pages by work ID, requires login before first-page access, and treats an empty page or stalled cursor as the end of pagination. Refreshing the first page preserves the current work when it still exists.
- Danmaku is loaded automatically for the active video, starts 28 pt below the top safe area, is bounded by the upper third, and remains a non-focusable scrolling overlay. It uses a 17 pt semibold style, 32 pt lanes, the reference app's width-dependent 8.5–6.0 second travel time, and 2/4/6 lane density with 3/6/12 spawns per second.
- The danmaku surface explicitly ignores the tvOS safe area and fills the physical 1920×1080 screen before applying its `60 + 28 pt` top origin. The first lane therefore begins at physical `y=88`, close to the top edge while remaining below the 60 pt overscan boundary. The prior `60 + 100 pt` origin was visually too low and is superseded.
- The current video prefetches author profile and first-page works into the page-scoped author cache after a short playback-stability delay. Every playback-page author panel starts in Works mode, seeds the grid from the active playback queue, merges the cached network page by work ID, and focuses the first available work instead of relocating to the current video. A loading placeholder owns focus until that card can be constructed.
- Live playback keeps the forward neighbour continuously connected and decoding in a muted hidden `AVPlayerLayer`. Selecting that room adopts the running player instead of resolving and connecting again. Full preload is never downgraded by low-power, cellular, or thermal policy; background and memory-pressure paths still release it, and foreground presentation rebuilds it.
- Messages preload the default notice page, friend strip, and their first visible artwork while video playback is already on screen. The cache remains account-scoped, so opening Messages with the same session starts from prepared data without crossing login scopes.
- The secondary author-work player now explicitly follows DouDuo's `DYAuthorScreen` / `DYListPlayback` / `DYPreloader` contract: it starts from the selected index in the author queue, preloads three following works, requests the next author page when fewer than four works remain, filters by author and work ID, and never enters another author or the recommendation feed on vertical movement.
- The first upward boundary stays on the first loaded author work while a pending or completed author page is merged. Closing the secondary player does not merge its queue, cursor, focus, or “刚刚看过” state back into the source grid. The source author panel keeps its own panel instance and returns to its prior work focus and scroll position before it can close back to the original feed item and playback state.
- The source author panel is clipped to its 600×1000 pt floating surface; the ScrollView viewport itself is inset 24 pt on all sides, so scrolled content never covers that boundary. The standalone author player explicitly ignores horizontal safe-area expansion so its non-focusable leading back indicator begins at screen `x=60` and the persistent action rail ends at `screen width - 60`.
- A real-network tvOS run passed author prefetch (`works:0,profile:0`), first-work focus, scoped playback, repeated down/up queue movement, comments, More, author-scoped panel cache, return focus, and final home-video focus restoration.

### v0.3.5 author-panel close/reopen and instance ownership

- Author-panel focus retention now lives in the panel cache rather than a
  delayed scene focus reset. Closing and reopening the same panel restores its
  retained work and frame; current-work relocation only runs when playback has
  changed or the retained work no longer exists.
- The source panel records the work selected for author playback before the
  full-screen route covers it. Focus churn from the covered source instance is
  ignored, and returning restores that saved work instead of focusing the
  underlying feed item.
- Secondary author playback keeps its queue, cursor, panel focus, and
  “刚刚看过” state inside the secondary instance. Exit no longer merges those
  values into the home author panel.
- Focused UI verification passed 4/4:
  `testSecondaryAuthorPanelCloseReopenPreservesFocusedWorkPosition`,
  `testSecondaryAuthorSelectionKeepsHomePanelFocusAndPosition`,
  `testAuthorPanelReopensAtCurrentVideoAfterPaging`, and
  `testAuthorPanelScrollsProfileAndFocusesCurrentWork`.
- `FeedViewModelTests.testAuthorPlaybackRestoresUnderlyingFeed` passed.
  The real-network author journey also passed in 72.132 seconds after switching
  a work in the secondary panel, closing/reopening that panel, and returning to
  the unchanged home author panel.

### v0.2.46 passive leading indicators

- The main player no longer renders a focusable navigation button. Its
  60×60 pt navigation glyph and the author playback back glyph are passive,
  non-hit-testable visual layers with no focus target and no Select behavior.
- `TVFocusTarget.navigationMenu`, the related focus-router branch, and the
  legacy `focusLeading` remote command were removed. Main-video Left retains
  video focus; Right still restores the last-used/default action-rail target.
- Physical Menu is the sole navigation opener: one Menu opens the leading
  navigation panel from video focus, the next Menu closes it and restores
  video focus. The same single-layer rule remains for author playback.
- `testVideoLeftDoesNotFocusTopLeadingIndicatorOrSeek` passes in 20.611
  seconds. It verifies the passive indicator is not a button and never gains
  focus, Left does not Seek or reveal progress, Menu opens/closes the sidebar,
  and Right/Down still reach Author/Like.
- Focused Core tests pass for the new Left/inert route and retained
  Right-to-action-rail restoration. Generic Debug and Release tvOS builds pass.
- A tvOS 27.2 simulator capture confirms no white capsule, outline, or scale
  appears on the passive leading glyph while the video owns focus.
- Playback overlays no longer inherit the tvOS container safe area in
  addition to the explicit 60 pt design inset. The passive leading glyph is
  positioned from physical screen `y=60`, while metadata remains anchored
  60 pt above the physical bottom edge. This removes the double vertical
  inset without moving content outside the overscan-safe area.

### v0.2.47 focus, image, and playback stability

- Remote artwork keeps the decoded image while the request key is unchanged
  and initializes from the shared decoded-image cache. Re-entering the same
  image view therefore does not flicker through the text placeholder.
- Content-library tabs select on focus without a second Select press, matching
  the search scope contract. The selection underline, rendered content, and
  focus border therefore stay in sync. Tabs reserve
  `TVDesign.focusClearance` above and below their focus targets; the stable
  border is raised above adjacent controls while only the inner label scales
  by 1.02.
- On-demand playback receives an ordered fallback list containing eligible
  quality gear URLs and the item's default playback URL. An active
  `AVPlayerItem` failure advances to the next distinct source before showing
  the failure surface.
- A video that remains unready for ten seconds advances to its next fallback
  or presents an actionable timeout state. Retry refreshes the current video
  detail when logged in, replaces the sequence record, and reloads with the
  newest signed playback source.
- `TVPlayerSurface` is isolated from SwiftUI animation transactions. Its
  `AVPlayerLayer` clears existing animations before and after player, gravity,
  and frame updates, while layout also runs inside a disabled Core Animation
  transaction. This protects the complete aspect-fit frame during switches.
- Focused verification passed for tab focus clearance, repeated avatar pixel
  stability, current-video retry recovery, author playback restoration, and
  player-layer animation absence. The visual geometry was also confirmed in a
  1920 x 1080 tvOS 27.2 simulator capture.

### v0.2.48 atomic player-layer replacement

- A changed `AVPlayer` no longer mutates the existing `AVPlayerLayer`. The
  surface creates a new layer, assigns the new player, applies `resizeAspect`
  and full-bounds geometry, then adds it while detaching the outgoing layer in
  the same animation-disabled Core Animation transaction.
- Detaching the old layer prevents its presentation geometry from remaining in
  the render tree during the first frames of a short-video switch. A neutral
  dark transition frame is acceptable; stretching or retaining the outgoing
  frame is not.
- The tvOS unit test verifies layer identity replacement, outgoing player and
  superlayer detachment, complete bounds, complete-frame gravity, and absence
  of animation keys.
- A real-network simulator recording was sampled at approximately 60 fps
  across a 16:9-to-portrait downward switch. The transition rendered the old
  complete frame, a neutral dark frame, then the new portrait frame at its
  correct ratio, with no stretched intermediate frame.

### v0.2.49 follow, recommendation, avatar, and gallery conformance

- Following first entry validates the live account session before trusting the
  web follow endpoint. Explicit login loss clears the persisted login state and
  returns focus to the login recovery path; transient profile failures remain
  retryable.
- Following preserves the server's page order and author grouping. Initial entry
  requests one page; later requests happen near the queue tail using the same
  cursor contract. Empty pages, stalled cursors, and work-ID duplicates still
  terminate safely.
- Image-only works are excluded at the shared JavaScript mapping boundary. A
  feed item must have a playable video URL and no `images` array before it can
  enter recommendation, following, search, library, or related-video queues.
- Recommendation does not restore the previous session or current work at
  launch. Each launch fetches a fresh network batch while the active account's
  seen-ID history and the new current queue continue to exclude repeats.
- Auto-next defaults to on. A one-time preference migration replaces the old
  default-off value while preserving a later explicit user choice. Reaching the
  natural end of a short advances to the next queued work instead of replaying
  the current one; the More panel still allows the user to switch to single-item
  replay.
- Remote artwork uses one shared retention rule: when a signed URL changes for
  the same view, the decoded old image remains visible until the replacement
  finishes. `refreshAuthState()` publishes only actual login-state transitions,
  and the account-profile subscriber removes duplicate values. This prevents
  sidebar, action-rail, progress, author, comment, search, message, and relation
  avatars from cycling through their initial-letter placeholders.
- Focused verification: thirteen Core recommendation/follow tests, the JavaScript
  gallery/live-card mapping case, and two tvOS unit cases passed. A real-account
  simulator run showed Recommendation starting on a different unseen work after
  relaunch, Following moving from `雨辰麻麻` to `胡小喵`, and the gallery entry
  being skipped. Four consecutive one-second samples of the sidebar avatar crop
  had identical SHA-256 values. Generic Debug and Release tvOS builds passed.

### v0.2.50 custom transport and seek conformance

- Production short-video playback remains `AVPlayer + AVPlayerLayer` with a
  custom transport. `AVPlayerViewController` is compiled only under `#if DEBUG`
  and is reachable through an explicit system-player reference launch flag.
- Overall, buffered, and elapsed track segments, thumb, focus capsule, and halo
  use one neutral-white family. The normal track is 4 pt, focused track 8 pt,
  focused thumb 14 pt, and no transport blue remains.
- Progress Up and Down are consumed by the timeline. Video Right enters the
  action rail; the rail no longer routes downward into progress. Core routing
  and focused UI cases verify both paths.
- Directional taps update the target and time immediately with 1/2/3/5/10/15
  second duration tiers. Holding continuously advances an accelerated scrub
  target without changing playback rate.
- Touch translation uses a nonlinear duration-aware curve with a 90-second
  maximum span. `PlaybackSeekQueue` permits one in-flight seek, replaces older
  pending targets, and drops late previews behind a committed target.
- `PlaybackTransportState` freezes the player clock through scrubbing, seeking,
  and settling, displays the newest preview target, then adopts the player's
  actual landing time. Item/source generations invalidate stale callbacks.
- At 1920×1080 the final transport uses a 72 pt track container, a further
  12 pt track inset, an 84 pt status-row inset, a 93 pt metadata lift, and a
  60 pt status bottom inset. The title/music block and status row use balanced
  compact clearance around the timeline.
- A Debug AVKit baseline capture measured the system track near
  `x=84...1832, y=900...904`; the custom track uses the same horizontal range
  and closely aligned neutral-white hierarchy.
- Verification: 34 focused Core tests, the four progress-semantic UI cases, the
  22.211-second final progress layout case, the 82.459-second author-player
  regression, the 12.587-second Debug AVKit capture, and generic Debug/Release
  builds passed. Physical Siri Remote touch-surface drag remains the user
  acceptance check because XCUITest exposes no coordinate-drag API.

### v0.2.50 official emoji, danmaku readability, and author-left conformance

- Video Left now opens the author page on both the home feed and author
  playback. Video Right restores the last-used action-rail target. The action
  rail still sends Left back to video, while progress Left/Right remains the
  only video-playback Seek surface.
- `ShortsVideoFocusRouter` returns explicit `.openAuthor` and `.focus(target)`
  destinations. `TVAuthorSwipePolicy` requires horizontal-dominant left motion,
  a 16 pt start distance, and a 140 pt or high-left-velocity commit while
  rejecting vertical-dominant and reversed gestures.
- Valid left swipes mount the author panel while keeping video input active,
  move the panel directly with horizontal translation, then focus-gate the
  panel only after commit. Horizontal cancellation retracts without committing;
  a 450 ms guard absorbs duplicate left-direction events after commit.
- Author, comments/danmaku, More, live chat, relation, and nested author panels
  enter by horizontal translation only. All close paths remove the highest panel
  directly without an exit animation. Reduce Motion shows the final panel
  position immediately.
- Closing comments or More invalidates the prior logical focus, hides progress,
  rebuilds the transparent video focus surface, and restores video focus. This
  prevents tvOS from reviving a hidden progress target after the panel vanishes.
- Danmaku now use 26 pt semibold text and 48 pt lanes. High density is capped at
  five lanes; light/standard remain 2/4. The overlay still fills the physical
  screen, starts at `topInset + 28 pt`, ends at the upper-third boundary, scales
  lane count down on short screens, and remains non-interactive and hidden from
  accessibility.
- Comment/reply/translation strings share `CommentEmojiParser`. Exact official
  display names are replaced only when present in the loaded catalog; unknown,
  unclosed, overlength, whitespace, punctuation, and Unicode Emoji remain
  unchanged. Images are deduplicated by URL in flight, cached for the session,
  aspect-fit to a maximum 28 pt side, and fall back to the original token.
- Comment inputs retain raw display-name tokens. The visual input surface uses
  the same inline images, and the binding deletes a complete recognized trailing
  token when backspace would otherwise remove only `]`.
- Verification:
  `CommentEmojiParserTests` 5/5, `FocusAndFormattingTests` 17/17,
  `DanmakuLayoutTests` 3/3, `CommentEmojiStoreTests` 1/1, and the official
  JavaScript emoji mapping 1/1 pass.
- `testVideoLeftOpensAuthorAndRightRestoresActionRail` passes in 20.427 seconds.
  `testCommentsUseFocusableTVPanel` passes in 27.496 seconds.
  `testAuthorWorkOpensScopedPlayerWithoutMenuAndMenuRestoresAuthorPage` passes in
  84.622 seconds. `testLiveBrowserPlayerAndContentFooterUseSeparateFocus` passes
  in 63.005 seconds.
- Final generic tvOS Debug and Release builds pass. The final visual notes are
  archived in `.codex-handoff/VISUAL-NOTES.md`.
- Physical Siri Remote touch-surface follow-finger motion remains the required
  user acceptance check because XCUITest has no touch-surface drag API. The UI
  fixture shows bracketed emoji tokens because its catalog has nil URLs; real
  catalog image loading and proportional scaling are covered separately.

### v0.2.52 Profile subroutes and relation-author playback

- Following and followers are internal `ProfilePage` subroutes. Selecting a
  user no longer creates `relationAuthorItem` or
  `doutv.author.relation.nested.panel`; it pushes `authorPlayback(author)` in
  the existing Profile page and immediately presents the existing author panel.
- `ProfilePage` keeps one instance ID and one `TVRouteFocusStack` while moving
  through root, relations, and author playback. Each route node records route
  ID, instance ID, focus-scope ID, last-focused control, active state, and
  restoration generation. Only the active node receives focus updates.
- The relation page remains mounted while author playback is active. Its
  `FeedRelationsPager`, loaded rows, scroll frame, and last-focused user survive
  the subroute push. The first Menu closes only the author panel; the second
  restores that relation instance; the third restores the originating profile
  metric.
- Profile and first-page author requests run in parallel. Works are filtered to
  the launch author, non-playable records are removed, IDs are deduplicated, and
  a stalled cursor stops pagination. The first playable work becomes the current
  item and the author-panel seed, with its card focused and labeled “播放中”.
- Empty or failed first pages retain the full-screen author route and expanded
  panel. They reuse the existing empty/error UI and place focus on Retry after
  the loading state resolves.
- Author playback has a dedicated stable focus target while its first page is
  still loading, so closing the panel never leaves the route without a focus
  owner. This also guarantees that the next Menu can pop the author subroute.
- Delayed author-page results are generation-guarded. A route popped before the
  result arrives cannot recreate the panel, change the active accessibility
  tree, or steal focus from the restored relation user.
- Focused verification: `TVRouteFocusStackTests` 3/3,
  `AuthorPlaybackLaunchTests` 2/2, and the two Profile route/model unit cases
  pass. Four direct UI cases pass: following entry, follower entry, empty works
  with Retry focus, and delayed-result focus protection. The final combined
  scope passed all four UI cases in 112.081 seconds. The rewritten
  `testAuthorRelationsAndRelatedVideosStayInsidePanel` also passes in 34.372
  seconds. The scenarios verify that the top-level route depth remains one
  while the Profile subroute depth moves from one to three and back.

### v0.3.0 Profile default focus, library playback, and current-work ownership

- “My” now defaults to the Following metric after account identity is ready,
  and to the login identity header for guests. The initial transient geometry
  focus is gated so it does not request the first works page.
- The duplicate top-level Works entry is removed. The content-library Works tab
  is the only works destination. Following and followers open full-page Profile
  subroutes with a passive 60×60 pt leading back glyph; Menu restores the
  originating relation metric.
- Library tabs select on focus and use intrinsic text widths with 24 pt
  horizontal padding and 16 pt separation. Focus uses a complete white capsule,
  shadow, and foreground contrast without changing the target frame; its layer
  stays above adjacent tabs and the shelf.
- Profile metrics are content-sized and vertically centered. Library grids keep
  12–24 pt horizontal focus clearance and at least 60 pt bottom clearance.
- Selecting a library video opens `QueuePlaybackContext` at the application
  root. Profile, source tab, card, queue, scroll position, and pagination remain
  mounted while the root player owns focus. Menu closes the overlay and restores
  the source card. The recommendation session is rebuilt paused at its previous
  position, so hidden content cannot briefly output audio.
- Author-panel activation is current-work based in every playback context. The
  panel resets to Works mode, seeds from the active page queue, merges
  account-scoped author pages by work ID, and focuses the current item. A
  dedicated loading target owns focus until that card is available.
- Library and author pagination revalidate HTTP(S) playback URLs at the queue
  boundary. Cursor progress is independent from fresh playable count; empty or
  gallery-only pages continue within an eight-page budget and expose a
  recoverable error when that budget is reached.
- Playback status rows reserve fixed slots for icon, status, elapsed time, and
  duration. Play/Pause/seeking transitions leave the track and persistent
  metadata geometry unchanged.
- Focused verification: Core pagination/enqueuing tests passed 14/14;
  `testLibraryPlaybackUsesRootQueueAndRestoresRecommendationSnapshot` and the
  author-cache account-scope test passed; `testProfileLibraryTabFocusClearanceAndPlaybackAvatarStability`
  passed in 33.015 seconds; `testProfileLibraryOpensRootPlaybackAndRestoresSourceCard`
  passed in 23.593 seconds; `testAuthorPanelReopensAtCurrentVideoAfterPaging`
  passed in 17.377 seconds; `testProgressConsumesVerticalInputAndActionRailRemainsSeparate`
  passed in 25.328 seconds; `testProfileFollowersPanelClosesWithMenuBeforeNavigation`
  passed in 28.560 seconds.
- Section 10 was reviewed for the changed Profile, shorts playback, author, and
  progress surfaces. Unchanged live, search, messages, comments transport, and
  private-WebKit paths were not replayed, per scoped verification policy.

### v0.3.1 real-runtime startup and guest profile focus

- The real-network run exposed a loading-state focus gap: the full-screen video
  layer had not yet published `doutv.playback`, so UIFocus reported a nil owner
  and Menu could escape to tvOS Home. All playback modes now publish a transparent
  loading focus surface until stable content is available.
- The guest Profile login header now explicitly maps Down to the currently
  selected library tab instead of relying on geometry that selected “稍后再看.”
- `testStartupLoadingShowsSinglePrompt` now verifies the loading surface owns
  focus and Menu opens the app sidebar. `testGuestProfileDownFocusesSelectedLibraryTab`
  verifies Down selects “作品” and remains on that tab.
- Focused verification passed 2/2 in 24.288 seconds. A real-network tvOS 27.2
  run then confirmed the stable video surface and author-panel screenshot used
  in README.
- Search, Messages, Profile, Live, Settings, About, and the Live player now show
  the same passive 60×60 pt menu glyph in the leading safe area. The glyph is
  not focusable. `testNavigationRootsExposePassiveMenuIndicator` verifies all six
  navigation-root surfaces and their menu-adjacent titles.
- Search, Messages, Profile, Live Browser, Settings, and About use the plain
  page scaffold: 60 pt physical-screen clearance without a whole-page rounded
  glass card. Their 32 pt titles sit 36 pt to the right of the menu and no body,
  section, card, or state text is larger. Settings no longer carries a title
  subtitle, Messages no longer uses a page card, and About no longer renders a
  decorative icon or `DouTV` brand row.
- Live Browser shelves and grids reserve 32 pt horizontal and 24 pt vertical
  focus clearance around cards. The focused-card side-boundary and bottom-safe
  assertions pass with the 1.055 scale and shadow preserved.
- The non-fixture authenticated real-network journey passed in 101.24 seconds,
  covering real Recommendation, Following, Live Browser, Search, Messages, and
  Profile data without an error or retry surface.
- Author work cards now use one full-size GeometryReader card shape. Cover,
  bottom gradient, metadata, current-work badge, clip shape, and the focus
  stroke all share the same outer rounded boundary.

### v0.3.2 danmaku controls, quality selection, and focus containment

- Danmaku typography is configurable from Settings without leaving the video
  surface. Size uses 22/26/30/34 pt, weight uses regular/medium/semibold/bold,
  and the top margin uses 12/28/48/72 pt below the top safe area. All values
  persist and reset to 26 pt semibold with the standard 28 pt margin. Lane
  height, estimated width, spacing, and dynamic lane count are recalculated
  from the selected values while the hard upper-third boundary remains fixed.
- The danmaku render condition now requires a feed channel. Entering Live
  updates the channel owner before SwiftUI swaps the root branch and clears the
  loaded danmaku set, so the outgoing feed cannot paint one stale frame of
  danmaku over the Live browser.
- Long-video quality is available directly in `更多` with automatic, 1080p,
  720p, and 540p choices. Automatic remains the default. Selecting a gear
  updates the persisted preference and restores the current playback time.
- Live quality reads both `hls_pull_url_map` and H.264 URLs from the page SDK,
  normalizes origin/full-HD/HD/SD keys, removes duplicate URLs, and preserves a
  room-level preference for Auto and every exposed quality. The quality entry is
  one line (`icon`, `清晰度`, current value); its focus-isolated trailing panel
  uses a vertical choice list. Selecting a gear keeps controls visible and
  returns focus to the updated quality entry instead of leaving focus on a
  removed panel row.
- Author work focus content and its border now share one scale transaction.
  Previously the cover scaled by 1.04 before the outline overlay was added, so
  the enlarged artwork could visually exceed the border.
- The live-chat composer increases its input-to-action-row gap from 28 pt to
  44 pt. The focused input halo previously consumed most of the nominal 28 pt
  gap and made the action row read as attached to the input. The focused UI
  case now verifies a 40...48 pt frame gap.
- The author return test now accepts either `刚刚看过` or `播放中` when the last
  watched work is also the restored current feed item; `播放中` correctly has
  precedence in that case.
- The formerly stale UI assertions now use the canonical physical-screen
  coordinates: Live title `minX = 156`, Search rows/cards at the 60 pt safety
  edge, and progress Up/Down remaining on the track. The metadata progress lift
  is 95 pt after runtime measurement put the previous 93 pt value just under the
  24 pt minimum.

#### Secondary verification research

The existing native QR flow already handles the post-scan SMS secondary
verification (`error_code = 2046` or `account_flow = verify`). The separate
Passport identity challenge used by some write responses is technically
reproducible from DouDuo's logic, but only through a visible private-WebKit
overlay and Douyin's unstable page verification SDK. Siri Remote pointer
limitations make slider captchas unreliable; QR/original-device or SMS options
must be preferred. The researched implementation boundary is recorded in
[`tvos-secondary-verification.md`](tvos-secondary-verification.md). It is not
shipped in v0.3.2 without a real-account challenge run.

### v0.3.3 author-panel linked scrolling and reference-app cleanup

- The author cover, identity, statistics, bio, IP, mode tabs, and work grid now
  share one vertical `ScrollView`. Focus on deeper work rows moves the profile
  header out of view instead of leaving a large fixed header over a second
  scroll surface.
- Work-card navigation uses the single ScrollView's native directional focus
  to scroll off-screen lazy rows into view. Programmatic current-work
  restoration still resolves the scroll anchor first, waits for layout, and
  then assigns focus so a card that has not entered the viewport is not made
  the focus owner.
- Current-work activation uses `TVAuthorPanelScrollPolicy`: items in the first
  row keep the profile header visible, while deeper current items scroll the
  header away and center the complete focused card inside the 600×1000 pt
  panel. The first row therefore retains author context, and a long queue does
  not sacrifice the card that is actually playing.
- `testAuthorPanelScrollsProfileAndFocusesCurrentWork` passed on tvOS 27.2 in
  27.674 seconds. It verifies the six-work fixture, header scroll-out, deep
  current-work focus and `正在播放` value, complete-card clearance, and Menu
  restoration to playback focus.
- The iOS reference application, its Xcode project/tests, VLCKit, upstream-only
  scripts/assets, and `project.yml` were removed. The two Swift implementations
  still required by tvOS were moved into `DouTV/NativeSupport/` and renamed to
  `DouTVNativeSign.swift`, `DouTVDeviceTrait.swift`, `DouTVABogus`,
  `DouTVSM3`, and `DouTVDeviceTrait`.
- Section 10 was reviewed for the changed author panel and retained width,
  material, typography, focus clearance, current-work positioning, panel
  input isolation, and Menu single-layer behavior. Unchanged live, comments,
  search, profile, and private-WebKit surfaces were not replayed.

### v0.3.4 works-only author panel, stable focus, and page transitions

- Author detail is works-only. Related paging, mode cache, tab state, and tab
  focus targets were removed; author works remain publicly browsable with no
  new login gate.
- Every trailing panel now shares a 600 pt width. Author content is 552 pt
  wide, the 3:1 cover is 184 pt high, and all sides use a fixed visual inset.
  The top and bottom 24 pt regions sit outside the scrolling viewport; an
  additional 12 pt scroll-content and work-grid focus gutter keeps card strokes
  and glow inside the clipped surface.
- The author avatar has a 12 pt leading inset and Follow has a 20 pt trailing
  inset. A short profile fully displays the first two work rows. Card focus
  scales to 1.025 with an inset 3 pt stroke and restrained 8 pt glow so it
  cannot obscure an adjacent cover.
- Initial playback focus is rebuilt once after the active route and visibility
  gates settle. This prevents the first Up/Down press from being lost after app
  startup or an independent-page return.
- Independent root pages crossfade over 0.22 seconds; Live, Library, and Author
  playback overlays use opacity-only route transitions. Video geometry never
  participates, and Reduce Motion resolves directly to the final state.
- Focused verification passed: initial playback paging, works-only metrics,
  short-profile two-row visibility, current-work restoration, and the
  12-work/6-row directional boundary journey. The final two author cases passed
  together in 82.428 seconds; three additional author/focus cases passed
  together in 63.281 seconds. The 600 pt Comments and Live panel journeys, the
  Search Menu return, Core scroll-policy tests, focused tvOS unit cases, and
  generic Debug/Release builds also passed.
- Section 10 was reviewed for author geometry, fixed scroll insets, card focus,
  current/last-watched work focus, initial playback ownership, route
  transitions, Reduce Motion, and Menu restoration. Physical remote animation
  smoothness remains the manual acceptance item.

### v0.3.6 app-root page stack, focus restoration, and naming

**Summary: Good.** Following and followers are separate
application-root page routes, not Profile subroutes and not a business-specific
“relations route”. All standalone full-screen pages now share the same
`Page` naming and route ownership; trailing panels use `Panel`, task layers use
`Dialog`, and the page scaffold no longer contains a page-sized glass-card
variant.

`focus-and-selection.md › Best practices` asks focus to remain predictable when
the focused item disappears. `TVRootPage` is the single persistent
`route.app.root` node at the bottom of the root stack and hosts every
menu-bearing section inside the same page instance. Opening
`route.following.page` or `route.followers.page` saves the source metric focus;
opening `route.author.playback.page.<id>` saves the source user
row. Covered pages leave directional input and accessibility ownership while
retaining their view instances, pager, scroll position, and logical focus.
Recovery tasks are generation-checked against the page instance and active root
token so delayed loads cannot reclaim focus after a page is popped.

Recommendation now shares one unseen policy across network paging and startup
snapshot restoration. Cache ownership uses a stable account identity rather
than rotating session cookies, with a one-time migration of the previous
session-scoped seen history. A relaunch therefore starts at the first unseen
cached item or waits for network data when every cached item was already
watched. The About page also exposes one page-level accessibility identifier
instead of two nested nodes, and detached author playback restores the source
player's logical play state on return.

The app root router owns the single-layer Menu guard. Every successful page pop
arms the guard synchronously, before SwiftUI rebuilds the lower page, so a
duplicate Menu event cannot close two layers. Base-route tokens are resolved
from the current stack generation rather than cached, preventing a still-mounted
`TVRootPage` from losing focus ownership after child routes restore it.
The author panel registers its own Menu command only when it owns dismissal;
inside the feed page, the feed dispatches Menu so a nested handler cannot absorb
the first press.

`layout.md › Visual hierarchy` and `lists-and-tables.md › Best practices`
support the revised Following/Followers presentation. The single-column list
uses rows and separators rather than per-user cards. The page, title, back mark,
list viewport, focused row, and focused Remove action all remain inside the
physical-screen 60 pt safe boundary. The back mark starts at `(60, 60)` and the
32 pt title starts at `x = 156`, matching every other plain page.

`modality.md › Best practices` and `materials.md › Liquid Glass` support
reserving glass for the floating functional layer. Login, comment composer,
search input, blocked-keyword editing, account actions, and phone continuation
are `Dialog` task layers. Author, comments, playback More, and live chat remain
trailing `Panel` layers. Content routes never use the dialog scaffold or a
page-sized frosted card.

Verification passed:

- Following/followers loading, data arrival, empty/error, Menu close, and source
  metric restoration all pass in the full UI suite.
- Follower and following rows open author playback, close the author panel,
  restore the original user row, and then restore the source metric.
- Collections open a topic player, restore topic focus on playback close, and
  restore the Profile Collections entry on page close.
- Search and Live restore their source result after the root playback route
  closes; Messages restores the friend row after its author panel closes.
- Author-panel Menu dispatch, deep-work focus restoration, repeated author-panel
  open/close, comments, and More all pass in the full UI suite.
- Mixed seen/unseen and fully watched startup snapshots are covered by tvOS
  unit tests; repeated Down input remains deduplicated by ID.

Final evidence: generic tvOS Debug and Release builds passed; DouTVCore passed
81 XCTest cases plus 1 Swift Testing case; DouTVJavaScriptTests passed 41 tests
with 8 explicit live/private-WebKit skips; DouTVTests passed 91 tests with 10
explicit live/private-WebKit/account skips; DouTVUITests passed 81 tests with 6
opt-in real-network/system-reference skips in 1,786.092 seconds. Section 10 was
reviewed for route ownership, focus restoration, plain-page treatment,
panel/dialog separation, Menu layering, and accessibility identifiers.

### v0.4.1 vertical paging direction and relation-row restoration

**Summary: Good.** The short-video feed now follows the intended upward vertical
progression: Up advances to the next short and Down returns to the previous
short. The remote mapping, Core command map, runtime handler, UI test, and
canonical specification now agree.

Returning from relation-originated author playback no longer lets the system's
temporary first-row focus overwrite the list page's saved row. Opening a user
locks that user's row as the return target before pushing the route. The list
page protects that target while covered, re-enters its focus scope after the
route is active again, prefers the saved row as the default focus, and verifies
the row remains focused before releasing protection. The existing
`FeedRelationsPager`, list instance, and ScrollView identity remain mounted.

`focus-and-selection.md > Best practices` states that focus should not change
without people's interaction, especially when a previous target is restored.
The focused test now selects the third row, opens author playback, closes the
author panel, returns from the playback route, and verifies the same third row,
route focus value, and frame position.

`playing-video.md > Best practices` asks custom playback to support the
interactions people expect. The user-requested vertical-feed convention is now
recorded as an explicit product decision in `tvos-design-spec.md`, replacing the
earlier Up/Down interpretation without changing one-step paging, persistent
video focus, progress behavior, or horizontal action semantics.

Verification passed: 36 Core remote/player tests and 5 directly affected UI
tests. The UI set executed in 106.622 seconds. Generic tvOS Debug and Release
builds passed with version `0.4.1` and build `63`. Section 10 was reviewed for
the affected paging mapping, route focus restoration, input isolation,
single-layer Menu behavior, and preserved scroll position. Visual treatment and
panel geometry were unchanged.

### v0.4.2 author-panel warmup and single-anchor positioning

**Summary: Good.** The current author panel now exists as a real but
non-interactive view instance before first presentation. Its cache, layout,
current-work anchor, and first visible images are prepared while the panel is
outside the screen and the video retains focus. Opening the panel reuses that
instance and performs only the established horizontal entrance.

`scroll-views.md › Best practices` supports scrolling hidden content until a
selected destination is visible. The previous deep-work flow first scrolled to
the tail spacer and then to the current card, while a 650 ms entrance fallback
could reveal the panel before that work completed. v0.4.2 waits for the real
work anchor to appear and resolves the final `anchor: .center` once. The normal
opening no longer changes the vertical viewport after the first visible frame;
the fallback is limited to exceptional unresolved states.

`focus-and-selection.md › Best practices` requires focus to remain predictable
and every control to remain reachable through directional input. A prewarmed
panel is now disabled whenever `isVisible` or `isPresented` is false, in
addition to its existing opacity, hit-testing, and accessibility isolation. The
prewarm is also suspended while another playback page covers the source or
while comments, More, or login own the screen. The focused playback surface
therefore retains Up/Down paging before the author panel is opened.

The author cover, avatar, and work-card images use bounded decode sizes that
match their 10-foot display geometry instead of decoding every cover at
1,600 px. The first eight relevant images are warmed at the same cache keys used
by the visible cards. Current/recent badges moved into each work card, removing
a second full-grid layout tree that previously duplicated the entire works
collection. Horizontal follow-finger movement updates only the panel-motion
observable rather than the whole feed page state.

Warmup surfaces enter no accessibility or interaction tree and never set
`FocusState`. When activated, the same instance follows the established focus
matrix: current work by default, retained work/Follow/Retry on a later
activation, loading or Retry when content is unavailable, and video focus on
Menu dismissal. Background account-scope, pagination, and stale-result guards
remain unchanged.

Focused verification passed:

- `testAuthorPanelPrewarmsBeforeSelection` verifies that the hidden panel is
  absent from accessibility, does not consume video Up input, reports warmup
  completion, and opens directly on the current work.
- `testAuthorPanelUsesWorkGridAndMenuReturnsToVideo` verifies the unchanged
  600 pt geometry, embedded current-work badge, focus boundaries, and Menu
  return.
- `testAuthorPanelScrollsProfileAndFocusesCurrentWork` verifies one-pass deep
  positioning and the complete focused card inside the panel.
- `testAuthorPanelReopensAtCurrentVideoAfterPaging` verifies that a changed
  current work is re-warmed and focused on the next opening.
- `testSecondaryAuthorPanelCloseReopenPreservesFocusedWorkPosition` verifies
  retained secondary-panel focus and viewport after close/reopen.

The five UI cases passed together in 121.869 seconds.
`AuthorPanelScrollPolicyTests` passed 3/3. Generic tvOS Debug and Release builds
passed with version `0.4.2` and build `64`. Section 10 was reviewed for
current-work focus, hidden-panel input isolation, single-layer Menu return,
scroll restoration, panel material, embedded status badges, focus clearance,
and Reduce Motion entrance behavior. Physical Siri Remote follow-finger feel
remains the documented manual acceptance item because XCUITest exposes no
touch-surface coordinate drag.

### v0.4.3 playback continuity, menu motion, and playback-scoped author selection

**Summary: Good.** The affected interaction set now has one explicit behavior
for each reported path: channel/section round trips resume the same short at its
stored time, the leading menu uses restrained insertion motion, right-side
controls share a centered axis, live Play/Pause is remote-only, playback author
panels no longer relocate to the current work, and selecting another work
inside the author player stays in that page.

Recommendation and Following use `FeedPlaybackCheckpointStore` in `DouTVCore`
to retain the current work ID, actual time, and play intent independently per
channel. Returning through Menu does not call a destructive reload when the
same player item is still attached. Hidden transports now report
`currentTime` as their display fallback, so showing progress again cannot
display `00:00` while the player is actually at `00:10`. Account changes clear
the checkpoints.

The leading navigation insertion is limited to a 0.24-second fade, 36 pt of
leading travel, and a 1.5% leading-anchored scale; removal fades over 0.18
seconds. A 30 fps simulator recording confirmed intermediate opacity/position
frames without a full-width drawer movement. Reduce Motion resolves directly.

The short-video action rail and live action rail now center each symbol/count or
symbol/label group. Live controls no longer contain a focusable Play/Pause
button: the physical Play/Pause key is the only toggle, while the screen shows
a passive state capsule. The first available Follow/Quality/Chat/Browse action
owns focus when controls appear.

Playback-page author panels start from the first available work rather than
performing current-work positioning. Reopening after the active author changes
keeps the profile top visible. In the independent author player, selecting a
different work changes the existing queue position and closes the panel without
pushing `playback.page.state.2` or creating another playback instance.

Verification passed:

- `FeedPlaybackCheckpointTests` 3/3 and `FocusAndFormattingTests` 18/18.
- Direct tvOS unit cases for feed return and channel checkpoint behavior 2/2.
- One final clean simulator run executed 10 directly affected UI tests with
  zero failures in 393.644 seconds: menu section round trip, sidebar geometry,
  live player/control focus, passive Play/Pause state, author prewarm,
  updated-author panel reopening, in-place author selection, secondary panel
  state, directional boundaries, and full scoped author playback.
- After the final review added a channel-ownership guard to checkpoint capture,
  the two direct feed-return/channel unit cases and the menu round-trip UI case
  passed together in 39.093 seconds.
- Generic tvOS Debug and Release builds succeeded. The Release app built from
  the repository-root `xcodegen` regeneration reports `0.4.3` and build `65`.
- Visual review used 1920×1080 simulator captures for the feed action rail,
  live controls, author panel, and sidebar, plus a 30 fps menu-animation
  recording. The visual context is archived in
  `.codex-handoff/VISUAL-NOTES.md`.

Section 10 was reviewed for Menu animation and layer return, playback
continuity, right-rail alignment, live control focus, no focusable live
Play/Pause button, author-panel first/retained focus, same-page work switching,
Reduce Motion, and accessibility labels. No Critical or High issue remains.
Physical Siri Remote animation feel is still the only manual acceptance item;
the simulator recording verifies geometry and timing, not remote-surface
ergonomics.

### v0.4.4 recommendation history durability and lossless IDs

**Summary: Good.** The remaining duplicate path was a persistence-ordering
failure rather than a queue-only deduplication failure. A recommendation item
could enter playback and be written into the startup snapshot while its seen-ID
record was still waiting for the two-second compaction task. If tvOS suspended
or terminated the process in that window, the next launch saw the still-current
snapshot item as unseen.

Seen IDs are now mirrored immediately to an account-scoped sidecar before the
delayed compacted file runs. Activation merges the sidecar back into the capped
history, while clear and legacy-scope migration remove or absorb it correctly.
Startup snapshots now carry their own `watchedIDs` and always treat their
`currentID` as already watched, so snapshot creation, history compaction, and
process termination cannot restore the previous current work as fresh.

Recommendation mapping now prefers `aweme_id_str`. Numeric IDs outside
JavaScript's safe-integer range are rejected when no lossless string is
available rather than entering the queue with a truncated ID.

Verification passed:

- `RecommendationSeenHistoryTests` and `FeedStartupSnapshotTests` passed 13/13,
  including relaunch before compaction, clear without pending residue,
  snapshot-current exclusion, snapshot watched IDs, account isolation, capacity,
  and one-time legacy migration.
- The JavaScriptCore lossless-ID case passed: a string ID remained exact and an
  unsafe numeric-only object was rejected.
- A real-network case fetched 3 recommendation pages and merged them through
  `RecommendationFeedPolicy`; the merged queue had no duplicate work IDs and
  every entry was playable.
- Three direct tvOS startup-snapshot/seen-history unit cases passed.
- `testRemotePlayDoublePressRefreshesCurrentFeed` and
  `testVerticalDirectionsSwitchVideos` passed together in 22.904 seconds.
- Generic tvOS Debug and Release builds passed. The final Release app reports
  version `0.4.4` and build `66`.

Section 10 was reviewed for the affected recommendation refresh, startup
restore, single-step paging, and preserved playback focus. No visual hierarchy,
focus target, remote mapping, panel geometry, or accessibility treatment
changed. No unresolved Critical, High, or Medium issue remains in this fix.

### v0.4.5 playback pause, recommendation refill, and search recovery

**Summary: Good.** The affected interaction contract now matches the requested
viewing behavior: Select pauses before exposing transport, opening an author
panel stops the underlying video, and returning to a video root restores the
same work and timestamp without autoplay. Recommendation refill follows the
reference app's refresh-index contract instead of treating a non-empty
`has_more=false` response as terminal. Search now runs directly in the warm
hidden page security environment and always resolves either results or an
actionable error within a bounded interval.

Playback behavior:

- Video-focus Select pauses the current short, reveals and focuses the progress
  track, and preserves persistent chrome. Paused progress never auto-hides;
  Play/Pause resumes playback and starts the existing five-second inactivity
  timer.
- Author panels pause immediately from both the home feed and author playback.
  Closing the panel keeps the same paused frame and timestamp.
- Menu section changes and independent-page returns preserve the current item
  and actual playback time but never auto-resume audio. Only an explicit
  Play/Pause press restarts playback.

Recommendation behavior:

- A recommendation queue targets 12 upcoming works. Refill is requested while
  the queue is thin, with at most eight network pages per fill and a stop after
  three consecutive pages without fresh IDs.
- Non-empty `tab/feed` pages remain eligible for another request even when the
  response reports `has_more=false`, because the reference client advances the
  feed through `refresh_index`. Seen-history, queue, page, and lossless string
  ID filtering remain in force.

Search behavior:

- Page-only search scripts no longer wait for a rejected JavaScriptCore attempt.
  They execute directly in the warm hidden `/jingxuan` browser context used by
  the replicated app.
- A 24-second whole-operation timeout guarantees that the loading state becomes
  either results or a focused Retry/login error; it cannot spin indefinitely.
  Signed-out search stops locally before network work and focuses the login
  error state.

Verification:

- `PlayerStateTests` passed 19/19 and
  `RecommendationSeenHistoryTests` passed 10/10.
- Direct tvOS playback-return, Select-pause, signed-out search, fixture search,
  and Play/Pause visibility cases passed.
- The real WebKit search pipeline returned 14 works in 11.17 seconds on tvOS
  27.2 with the persisted account.
- The macOS real-network recommendation merge read three pages of six works
  each and kept every ID unique and playable.
- Focused UI cases passed for Select pause and resume, paused progress,
  auto-hide after resume, vertical single-step paging, author-panel pause and
  Menu restoration, section return paused, Profile return paused, author-panel
  warmup, scoped author playback, and search result focus.
- An initial UI timing assertion that pressed Up before verifying restored
  video focus was corrected; the final isolated rerun passed.
- Generic tvOS Debug and Release builds passed. The Release app reports
  version `0.4.5` and build `67`.

Section 10 was reviewed for the changed Select mapping, paused-progress policy,
author-panel input and return behavior, cross-section playback state,
recommendation paging, search loading/error focus, persistent chrome, and
single-layer Menu ownership. No visual hierarchy, glass, typography, spacing,
or accessibility-label treatment changed. The private-WebKit sideload risk is
unchanged and remains covered by the tvOS simulator integration evidence.

### v0.4.6 progress-track Select and single-step directional seek

**Summary: Good.** The focused progress track now supports the expected
play/pause Select action, and a physical Left or Right press advances exactly
one duration-aware seek step. The timeline stays visible and owns focus across
both playback transitions; pausing cancels auto-hide and resuming starts the
five-second timer again.

`focus-and-selection.md > Best practices` favors predictable focus and
interaction feedback. Select on the timeline now calls the same shared
shorts-playback toggle used by the physical Play/Pause single press. It keeps
the focused track in place, preserves persistent chrome, and does not refresh
or change the current work. The timeline's accessibility hint includes the
Select action while retaining the existing horizontal Seek and vertical focus
constraints.

The duplicate seek path was a real event-ownership defect rather than a visual
animation issue. The window-level arrow recognizer and SwiftUI
`onMoveCommand` both called `seekImmediately`; a 60 ms timestamp guard masked
the duplicate in some simulator presses, but real-remote callbacks separated by
more than 60 ms could execute both. The window recognizer is now the sole
short/hold seek source. SwiftUI directional handling consumes focus only, so a
single physical press cannot add two steps while independent repeated presses
still accumulate immediately.

Verification:

- `PlayerStateTests` passed 19/19.
- Three directly affected tvOS unit tests passed, including both directions of
  progress-track Select toggling with the timeline remaining visible.
- Mixed UI runs covered Select resume/pause, one Right press moving exactly five
  fixture seconds, two independent Right presses moving exactly ten seconds,
  continuous hold scrubbing, vertical focus consumption, and Menu return.
- The final directly affected UI run passed 7/7 in 120.889 seconds, including
  pause/resume Select, auto-hide, exact one-step and two-step Seek, hold
  scrubbing, video-focus Select, and Play/Pause single/double-press behavior.
- Generic tvOS Debug and Release builds passed; the Release app reports
  version `0.4.6` and build `68`.

Section 10 was reviewed for progress Select state, auto-hide ownership,
single-press directional Seek, repeated-press accumulation, hold scrubbing,
focus retention, accessibility wording, and Menu layering. No layout, glass,
typography, panel geometry, or non-playback control treatment changed.
