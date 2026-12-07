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
| Select | Reveal controls and focus the right action rail at Author | Activate focused control |
| Play/Pause | Play or pause | Play or pause |
| Menu | Close the topmost panel, then follow system navigation | Close panel or return toward video |

The video retains a full-screen stable focus target during paging and horizontal seeking. The former feed-position ornament is removed because the native TabView navigation surface no longer exists.

## Visual hierarchy

1. Video remains the primary layer. Portrait content uses a blurred ambient background instead of crop-to-fill.
2. Top-level navigation is a controlled leading-anchored overlay, not a native `TabView` chrome bar. It follows the TV app's rounded smoky-glass hierarchy, 34 pt circular symbol badges, and complete white-capsule focus treatment, with a 320 pt `ultraThinMaterial` panel, 40 pt outer spacing on every side, 18 pt inner horizontal inset, 64 pt actions, and 10 pt action spacing; it is fully hidden from the active playback surface, and Menu closes any topmost layer first.
3. Playback state, buffering, retry guidance, and remote hints are centered as transient floating overlays.
4. Author, title, and music are anchored bottom-left; interaction actions are anchored bottom-right.
5. A thin timeline and elapsed/duration labels appear only while controls are visible, with their content kept at least 60 pt above the bottom screen edge while only the gradient continues to the edge.
6. Comments use a floating right panel with 40 pt clearance on every side while the video shrinks but continues playing. Search remains a focused, keyboard-first page whose leading search field and submit button share one rounded smoky-glass control; the normal page uses a dark shadow-input trigger, and recent searches use a content-sized functional panel while result cards stay in the content layer.
7. Live playback uses an isolated full-screen surface; its browser and horizontal content footer never reuse shorts paging.
8. Focus on a transparent playback surface has no visible system focus card. Focus feedback belongs only to real action and transport controls.
9. Author detail follows the web profile hierarchy in a narrower 700×1000 pt floating glass page with 40 pt screen clearance on every side, an avatar, name/IP, bio, text-only profile metrics, and a two-column works grid. Its container uses the same `ultraThinMaterial`, corners, border, highlight, and shadow treatment as the leading navigation panel, with no cover atmosphere or page-wide scrim. Persistent remote instructions are removed from immersive surfaces and panels.
10. Opening author detail keeps the live video full-screen with aspect-fill, hides the playback scrim and all transient feed chrome, and overlays the narrow page directly on the real video frame. The author page does not shrink the player, blur the video, or sample a cover background.
11. Profile keeps its identity header fixed while shelves scroll. Login is reached by activating account-bound library states rather than a duplicate trailing login button. Relations, notices, and collected music, mixes, and series use independently centered glass pages with the same 60 pt clearance instead of one oversized trailing surface.
12. The signed-in sidebar identity and login-success surface use the network account avatar and nickname. In the sidebar, the avatar sits leading and the single-line username is vertically centered beside it; login state remains available to accessibility without adding a second visible line. Following and followers are single-purpose list pages matching the replicated app: title with loaded/total count, avatar/name/signature rows, automatic paging, and a final “到底了” marker.
13. Every standalone page shares the same 34 pt continuous corners, `ultraThinMaterial`, border, highlight, shadow, and Reduce Transparency fallback. Author detail is no longer a transparent-container exception and now reuses the leading navigation panel's glass treatment directly. Comments and live chat use the same 40 pt screen clearance and full rounded outline as the leading navigation and author page. No app panel exposes a visible close, cancel, or back button; Menu is the single dismissal path.
14. The compact playback Menu control keeps its symbol and short label but sizes to its content at no more than about 140 pt wide, with a 60 pt height and the existing glass capsule focus treatment.
15. Centered profile pages render directly over the profile content without an extra full-screen black scrim. Their glass samples the real underlying surface, while the covered profile remains disabled for directional input. Empty relation lists explicitly move focus to the retry control instead of leaving the panel without a focused element.

## Author request verification

The native signature path remains the fast path: the app derives the page challenge cookie in Swift, captures the session `webid`, signs the browser-order 46-field author-post query, and applies SecSDK. When Douyin rejects that read, the app creates a hidden private-WebKit crawler through the MIT-licensed `AppleTVWebViewKit`; the crawler runs the same bundled author-post script inside the real Douyin page context so the page security SDK can supply dynamic `UIFID` and request signatures. The crawler view is 390×844 but lives in a hidden, non-interactive host and never participates in focus or presentation. Real scanned login verification completed successfully: author page 1 returned 21 works at cursor `1787390277000`; page 2 returned 18 works at cursor `1776931200000`; cross-page IDs were disjoint. Signed-out second-page requests can still return an empty body, which is a platform session limitation rather than a native-signature or tvOS UI issue.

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
- Profile quick actions expose grouped notices and collected music/mixes/series near the top of the scroll content; the current work can be added to or removed from watch later.
- Library snapshots are keyed by a non-reversible account scope. Cache is shown first and then refreshed; cache never crosses login sessions.
- Sidebar > Settings exposes playback rate, ±10 seconds, previous/next, mute, loop/auto-next, and refresh in one focusable panel. Settings is a first-level utility entry after the content modes because those controls are used during viewing; it is not a content destination or a video action-rail item.
- Sidebar > About opens an isolated glass panel with the app version, project scope, attribution, MIT-licensed crawler runtime notice, and sideload limitation. It has no visible close or return button; Menu closes it and focus returns to About when the sidebar reopens.
- Opening search or the comment input cover pauses the short feed and resumes only if it was playing; opening the read-only comments panel does not pause playback.
- Comment input prioritizes quick reactions and system dictation while retaining the complete tvOS keyboard flow.
- Closing any panel restores focus to the layer below it; only closing the final side panel returns focus to the video surface.
- Menu closes the topmost system sheet or app panel before it can close the leading navigation layer or reach the system.
- While the action rail or compact Menu control owns focus, that focused control layer is the topmost app surface and Menu collapses it. Passive playback chrome visible while the video owns focus does not consume Menu, so the sidebar still opens with one press.
- Comment, search, login, settings, relation, notice, collection, author, and live-chat surfaces have no visible dismissal controls. Live chat message rows are focusable static content, not empty buttons.
- Every side panel is an explicit input gate. Comments, author detail, relations, notices, collections, and live chat set their own focus immediately on appearance and disable the underlying video or covered panel for directional input. A declared covered relation page is also removed from the focus and accessibility trees. Arrow presses cannot page or seek until the panel closes; Play/Pause remains global. Menu dismisses exactly one app layer per press, including a relation author stacked over a relation page.

## Accessibility

- Every action exposes a spoken label and current value.
- Focus states use scale, outline, shadow, and foreground contrast rather than color alone.
- Progress exposes a percentage label.
- Menu dismissal, search submit, login refresh, comment input, and live room cards have stable identifiers for automation.

## Automated verification

- Core unit tests cover feed paging, focus routing, remote mapping, controls, completion policy, and formatting.
- macOS integration tests cover JavaScriptCore, request mapping, live Douyin feed/media, login QR generation, and live room discovery.
- tvOS unit tests cover fixture feed, HTTP(S)-only cover/avatar URL contracts, login QR, search, likes, script execution, and crypto vectors.
- XCUITests cover immersive playback, compact Menu-button width, single-step vertical paging with controls visible and hidden, horizontal seek, long-press speed, video-to-action focus transitions, locked right-rail boundaries, sidebar sizing and account identity, focus restoration after cancellation, About and settings utility panels, Menu-only sheet dismissal, floating comments/reply input with 40 pt screen clearance, comment translation controls, login QR and the library-card login path, shadow-keyboard search, authenticated profile libraries and utility panels, a 700×1000 pt floating glass author page with a two-column grid, single-purpose following/follower lists, related content, inline work switching, live browser/player/footer/chat, and Menu precedence across the leading navigation, sheets, comments, relation pages, author pages, and live overlays.
- Run the complete Core, tvOS unit, tvOS UI, generic-build, JavaScript, and live integration suites after any navigation or focus change.
