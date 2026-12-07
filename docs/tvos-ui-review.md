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
2. Top-level navigation is a controlled full-height leading overlay, not a native `TabView` chrome bar. It is fully hidden from the active playback surface; Menu is the navigation entry point and closes any topmost layer first.
3. Playback state, buffering, retry guidance, and remote hints are centered as transient floating overlays.
4. Author, title, and music are anchored bottom-left; interaction actions are anchored bottom-right.
5. A thin timeline and elapsed/duration labels appear only while controls are visible.
6. Comments use a full-height, flush-right side panel while the video shrinks but continues playing. Search remains a focused, keyboard-first panel.
7. Live playback uses an isolated full-screen surface; its browser and horizontal content footer never reuse shorts paging.
8. Focus on a transparent playback surface has no visible system focus card. Focus feedback belongs only to real action and transport controls.
9. Author detail follows the web profile hierarchy with a real cover backdrop, avatar, name/IP, bio, text-only profile metrics, and a two-column works grid. Persistent remote instructions are removed from immersive surfaces and panels.

## Author request verification

The native signature path remains the fast path: the app derives the page challenge cookie in Swift, captures the session `webid`, signs the browser-order 46-field author-post query, and applies SecSDK. When Douyin rejects that read, the app creates a hidden private-WebKit crawler through the MIT-licensed `AppleTVWebViewKit`; the crawler runs the same bundled author-post script inside the real Douyin page context so the page security SDK can supply dynamic `UIFID` and request signatures. The crawler view is 390×844 but lives in a hidden, non-interactive host and never participates in focus or presentation. Real scanned login verification completed successfully: author page 1 returned 21 works at cursor `1787390277000`; page 2 returned 18 works at cursor `1776931200000`; cross-page IDs were disjoint. Signed-out second-page requests can still return an empty body, which is a platform session limitation rather than a native-signature or tvOS UI issue.

## Convenience decisions

- Search is a top-level leading-navigation destination and retains recent queries.
- Authentication is requested at the point of a like/collect action instead of after an optimistic failure.
- Search history is persisted on-device and offered before the keyboard flow.
- Comment rows open a reply composer; the header “写评论” opens a top-level comment.
- Profile > Settings exposes playback rate, ±10 seconds, previous/next, mute, loop/auto-next, refresh, and close in one focusable panel.
- Opening search or the comment input cover pauses the short feed and resumes only if it was playing; opening the read-only comments panel does not pause playback.
- Comment input prioritizes quick reactions and system dictation while retaining the complete tvOS keyboard flow.
- Closing any panel restores focus to the video surface.
- Menu closes the topmost system sheet or app panel before it can close the leading navigation layer or reach the system.
- While the action rail or compact Menu control owns focus, that focused control layer is the topmost app surface and Menu collapses it. Passive playback chrome visible while the video owns focus does not consume Menu, so the sidebar still opens with one press.

## Accessibility

- Every action exposes a spoken label and current value.
- Focus states use scale, outline, shadow, and foreground contrast rather than color alone.
- Progress exposes a percentage label.
- Modal close, search submit, login refresh, comment input, and live room cards have stable identifiers for automation.

## Automated verification

- Core unit tests cover feed paging, focus routing, remote mapping, controls, completion policy, and formatting.
- macOS integration tests cover JavaScriptCore, request mapping, live Douyin feed/media, login QR generation, and live room discovery.
- tvOS unit tests cover fixture feed, login QR, search, likes, script execution, and crypto vectors.
- XCUITests cover immersive playback, single-step vertical paging with controls visible and hidden, horizontal seek, long-press speed, video-to-action focus transitions, locked right-rail boundaries, sidebar focus restoration after cancellation, full-height comments/reply input, login QR, search input, author profile content and inline work switching, live browser/player/footer/chat, playback settings, and Menu precedence across the leading navigation, sheets, comments, author layers, and live overlays.
- Run the complete Core, tvOS unit, tvOS UI, generic-build, JavaScript, and live integration suites after any navigation or focus change.
