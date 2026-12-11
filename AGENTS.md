# DouTV repository instructions

## Mandatory design authority

Before changing any tvOS screen, focus behavior, remote-control mapping, navigation, visual treatment, text input, accessibility behavior, or interaction test, read these files completely:

1. [`docs/tvos-design-spec.md`](docs/tvos-design-spec.md) - the canonical, executable UI and interaction specification.
2. [`docs/tvos-ui-review.md`](docs/tvos-ui-review.md) - the implementation conformance review and known verification gaps.
3. [`docs/apple-design-review.md`](docs/apple-design-review.md) - the latest Apple design audit and applied decisions.

When the installed `apple-design` skill is available, use it for accessibility, typography, color, focus, input, live-video, and Liquid Glass review. Its reference set omits tvOS-specific HIG sections, so the canonical tvOS specification remains the authority for platform dimensions and remote semantics.

Do not substitute a summary, screenshot, README section, or an earlier implementation for the full specification. If another document or the current code conflicts with `docs/tvos-design-spec.md`, the design specification wins. A deliberate deviation requires an explicit explanation, a product or platform reason, and corresponding verification evidence.

## Product boundaries

- Port only DouDuo's default experience: 关注、推荐、直播、我的.
- Use the Apple TV YouTube Shorts experience as the interaction and presentation benchmark. DouDuo is the source of content, API behavior, and feature intent only; do not copy its iPhone UI, gesture model, or navigation patterns onto tvOS.
- Use Apple's TV app as the primary visual-treatment benchmark: dark smoky glass navigation, restrained monochrome controls, a white-capsule focused navigation row, editorial type hierarchy, and content-first shelves that keep artwork dominant. Use YouTube Shorts for interaction semantics; do not invent TV app content categories or copy Apple branding.
- Preserve user-facing capabilities. Do not remove or bypass login, QR or SMS challenges, text input, comments, replies, search, interactions, live browsing, or playback recovery merely to make a tvOS layout simpler.
- The product is sideload-only, not App Store distributed. Keep the native request path first: JavaScriptCore for approved bundled request scripts, strict Swift-side validation and signing, `URLSession` for transport, and native ticket handling for authenticated writes.
- When a native read is rejected by Douyin's page security layer, use the MIT-licensed `AppleTVWebViewKit` runtime loader as a hidden, read-only crawler fallback. It may dynamically load tvOS's private WebKit framework. The fallback must not replace the native fast path, expose browser chrome, or become the primary transport for account writes.
- Private WebKit is an explicit platform deviation accepted because the app is not intended for App Store review. Verify every crawler path on a tvOS simulator and record the private-runtime risk in implementation reviews.
- Use standard tvOS/SwiftUI focus and system components. Do not manually add `glassEffect`.
- Transparent full-screen video focus surfaces may use a transparent `Button` only with a custom `ButtonStyle` that applies `.focusEffectDisabled()` directly to the button content and no background. Verify on the target tvOS simulator that no white rounded focus card is drawn. Show focus only on actual controls.

## Non-negotiable interaction contract

### Shorts feed

- Up/down switches exactly one previous/next short and keeps focus on the video.
- Left on the main player opens the current author panel. A horizontal-dominant left Siri Remote swipe previews that panel with follow-finger horizontal movement and commits only after a valid leftward gesture. Right focuses the persistent action rail's last-used button, defaulting to the author avatar. Author-scoped playback uses Left for the same author panel and Right for its action rail. Video-focus Left/Right never seek.
- Left/right seek backward/forward by 15 seconds only while the progress track owns focus. A horizontal short press commits 15 seconds after a brief 310 ms debounce; repeated presses inside the debounce window accumulate. Holding left/right enters 2x, 3x, or 4x reverse/forward playback and restores the normal rate on release without moving focus.
- Select on the video only reveals the progress track and focuses it. It must not toggle playback, change the current video, or hide persistent chrome.
- Play/Pause toggles playback globally, including when the action rail or a side panel owns focus.
- Menu, title/author/music metadata, and the five-item action rail remain visible independently of progress visibility. Progress starts hidden and auto-hides after five seconds of playing inactivity only after focus is restored to video.
- In action-rail focus, Up/down navigate buttons only, Left returns to video, Right stays pinned, and Menu returns to video with the “上下键切换视频” hint.
- Menu closes the topmost system/app panel first, then closes the sidebar when visible, and otherwise opens the sidebar at a content root. It must not leak to the system and exit the app.
- Do not use long press except the specified horizontal hold-to-seek gesture. Do not infer paging from scroll inertia.
- Only the progress track may take horizontal Seek input; it must never steal the video's up/down paging semantics.
- Shorts and live playback must use edge-to-edge full-screen surfaces. No persistent sidebar handle, top navigation bar, or browser chrome may remain over the player; controls are floating overlays only.
- Mirror the Douyin web playback composition on shorts pages: a bottom information band, an unframed lightweight right-side interaction rail with no large container, and bottom playback transport/progress. Active short-video content always uses aspect-fit so the complete frame remains visible; the ambient derived background fills unused edges. The author-detail browsing backdrop is the explicit aspect-fill exception.
- Search is a top-level sidebar destination. Do not put search in the video action rail.
- The video action rail starts with the author avatar, followed by Like, Collect, and Comment. The avatar label appears only inside the author panel, not under the rail avatar. Selecting the avatar opens a focus-isolated right author panel. Playback, loop, mute, and refresh settings are reached through the first-level `设置` entry in the leading navigation.
- Recommendation filters new network pages against an account-scoped persisted seen-ID history and the current queue; it keeps fetching only within a bounded page budget to refill fresh items. Following is chronological, ignores seen-history filtering, retains its queue/current work across channel switches, and deduplicates pages while requiring cursor progress.
- Video danmaku is on by default as a non-focusable upper-third rolling overlay synchronized to playback, with complete list/compose/retry/login access in the right panel and an explicit on/off plus density setting. Its body text is 26 pt semibold with 48 pt lanes; light/standard/high density use at most 2/4/5 dynamic lanes inside the hard upper-third boundary. Danmaku never receives focus or remote input.
- While a short is playing, prefetch its author profile and first-page works. Opening the main-feed author panel uses that cache and focuses the first work by default; author playback restores the currently playing work.
- Keep a passive navigation glyph in the leading safe area on the main playback page at all times, independent of progress visibility. It must not enter the focus tree or respond to Select; the physical Menu key is the only navigation opener. Author playback keeps a passive, non-focusable back glyph. Do not add a TabView bar.

### Comments and input

- Comments and danmaku use a right-side, focus-isolated panel; they are not full-screen sheets and do not pause playback.
- Comment and reply text replaces exact official `[微笑]`-style display names with session-cached official emoji images no larger than 28 pt while preserving unknown, unclosed, overlength, Unicode, whitespace, and punctuation content. Comment translations use the same parser. Backspace removes a complete recognized official token.
- The video shrinks or moves instead of being covered.
- Keep the complete text-entry path, including tvOS keyboard input, reply targeting, and an optional phone/QR continuation path.

### Live

- Live is not another vertical shorts feed. Maintain three distinct surfaces: live browser, live player, and horizontal content footer.
- In the player, Up opens the footer and moves focus to the currently playing channel.
- Left/right in the footer only moves focus. Select switches channels and leaves the footer open.
- Down or Menu closes the footer and restores focus to the player.
- Player Select reveals controls; it does not pause playback.
- Show “Return to live” only when behind the live edge.
- Chat/danmaku belong in a focus-isolated side panel, never as persistent video overlays.

### Global navigation

- Render root sections directly and present a controlled, leading-anchored navigation panel that fills the vertical safe area. Match the TV app's floating, four-corner-rounded dark-glass treatment while keeping it narrow and left anchored rather than becoming a centered dialog. Do not use tvOS `TabView` for top-level navigation: `.sidebarAdaptable` can let Menu escape to the system, while `.tabBarOnly` can retain visible top navigation over full-screen playback.
- Place the current profile entry first, followed by 关注、推荐、直播、搜索, then the first-level `设置` and `关于` utility entries after a separator. Settings opens an isolated playback-control panel and About opens version, attribution, and sideload information; neither becomes a content section.
- Menu must close the topmost layer before the leading navigation closes, and must never escape to the system while an app layer is open.

## Visual baseline

- Keep critical content at least 60 pt from screen edges.
- Use at least 21 pt for secondary labels, 25 pt for body text, 36 pt for panel and section titles, and 44 pt for page hero titles.
- Focus feedback must include scale, shadow, or brightness, not color alone.
- Primary content and channel focus targets should be at least 250 x 150 pt. Compact media action rails may use 160 x 96 pt targets with at least 10 pt separation so controls do not overpower the video.
- Standalone panels use the same 60 pt outer clearance, 34 pt continuous corner radius, `ultraThinMaterial`, one-pixel border, and elevation treatment. Full-height split panels keep flush top, bottom, and trailing edges while matching the same material and border tokens.
- Trailing panels enter from completely beyond the right edge with a horizontal-only 0.22–0.28 second ease-out motion at their existing 560 pt position. Reduce Motion shows the final position immediately. Menu and internal close actions remove panels directly without an exit animation, revoke the input gate immediately, and restore the underlying video, source panel, or action-rail focus.
- Portrait video uses a blurred or color-derived ambient background, not plain black pillars.
- LIVE red is reserved exclusively for LIVE status.

## Visual task context handoff

When the current task uses image input, `view_image`, browser screenshots, Computer Use screenshots, or any other visual tool, and the visual problem is resolved, complete this handoff before ending the visual task:

1. Create or update `.codex-handoff/VISUAL-NOTES.md` in the current workspace. If the file already exists, append a new task section without overwriting earlier records.
2. Convert the useful information obtained from the images into text, including:
   - the task goal and completion state;
   - all OCR content, preserving original line breaks and characters;
   - facts, interface states, and design details confirmed from the images;
   - verified key coordinates, region sizes, and coordinate origin;
   - local absolute paths for the screenshots or images;
   - image dimensions, scale factors, and necessary crop regions;
   - decisions made, remaining uncertainty, and follow-up tasks;
   - how to relocate the source material if it is needed again.
3. Record only information confirmed by the image or tool result. Explicitly mark uncertain, inferred, or illegible content. Do not invent OCR text or coordinates.
4. Preserve absolute image paths in the notes so the original can be reopened later. Do not embed Base64 data, image binaries, or complete image payloads in the Markdown file.
5. After writing, verify that the file exists and its contents are complete. If writing fails, put the same handoff content in the final response and state that the write failed.
6. Once the visual task is complete and the handoff has been written, do not call `view_image` or take screenshots again for the same task, and do not make the raw images a dependency for continued work. Continue from `.codex-handoff/VISUAL-NOTES.md` and the textual history.
7. In the final response, provide the effective absolute path, such as `/path/to/project/.codex-handoff/VISUAL-NOTES.md`, and tell the user that the visual context is archived and `/compact` can be used to clear the old context.

Exception: call `view_image` or take screenshots again only when the user explicitly starts a new image-related request or asks to reopen or re-check a specific image. After that visual task, repeat this handoff process.

## Required engineering workflow

0. Every functional, interaction, networking, asset, or build change must receive a new semantic version. Create a branch named exactly `vMAJOR.MINOR.PATCH`, update `MARKETING_VERSION`, add `docs/releases/vMAJOR.MINOR.PATCH.md`, complete the selected verification, merge the release branch into `main`, and push `main` before creating or pushing the matching tag. The tag must point to a commit that is an ancestor of `origin/main`. The release workflow rejects version/tag/branch mismatches and tags that have not been merged into `main`. Each release must generate exactly one GitHub Actions run: the `v*` tag-triggered Release IPA. `main` syncs must not trigger CI; the CI workflow is pull-request/manual only.
1. Inspect the affected views, state owners, and tests before editing.
2. Put reusable navigation and playback rules in `Packages/DouTVCore` where practical, and add unit tests before or with the SwiftUI integration.
3. Add or update automated tests for every changed remote mapping, focus transition, panel dismissal, channel switch, and preserved feature.
4. Build for generic tvOS when app code changes, then run only the smallest directly affected test case or cases with `xcodebuild -only-testing:`. Use `scripts/test-tv-scope.sh` only when its predefined scope exactly matches the needed multi-test work; never invoke the script merely to reach one case.
   - A single SwiftUI visual change requires at most one focused UI test. Do not repeat the same result through both direct `xcodebuild` and the scope script.
   - Never run `tv-unit`, `all`, the complete simulator regression, or a whole cross-layer UI suite merely because several fixes are included in one branch or release.
   - Release qualification uses the generic/Release build and the directly affected tests already recorded for that change; release is not an exception that permits full regression.
5. Run `DouTVWebKitTests` only when a request fallback, author-page crawler, Cookie bridge, or private-WebKit integration changes. Run macOS JavaScriptCore and live integration suites only when networking, authentication request construction, media discovery, comments transport, or live discovery changes.
6. Review every item in section 10 of `docs/tvos-design-spec.md`. Record any item that cannot be automated and verify it manually.

Do not report the port complete while the project does not compile, a claimed interaction lacks a test or documented manual verification, or any section 10 conformance item remains unresolved.

Release branches and tags are retained. Every release must first be merged into `main` and pushed there without starting a second workflow. Pushing a `v*` tag then runs only `.github/workflows/release.yml`, verifies that the tagged commit is contained in `main`, builds a Release tvOS app, packages an unsigned sideload IPA plus SHA-256, and publishes the GitHub Release from `docs/releases/<tag>.md` without running a full test suite.
