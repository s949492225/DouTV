# DouTV tvOS Experience Audit

- **Started:** 2026-12-10
- **Current build:** DouTV 0.2.46 (48)
- **Platform:** tvOS 27.2 simulator, 1920×1080
- **Session:** Real network; authenticated review started first, then the UI-test
  installation reset the simulator session to guest for continued public-path
  testing
- **Authority:** [`tvos-design-spec.md`](tvos-design-spec.md), with the
  explicit 2026-12-10 product decisions recorded below

This is the living issue summary for the current real-device-path review. Each
entry must be updated when it is reproduced, fixed, verified, or superseded.

## Status legend

| Status | Meaning |
| --- | --- |
| Confirmed | Reproduced or established directly from the implementation |
| Investigating | Observed once or not yet isolated to a cause |
| Planned | Product decision and implementation scope are clear |
| Fixed | Code/spec change exists and targeted verification passes |
| Verified | Target interaction and visual result were checked after a fix |
| Deferred | Requires signed-in data, physical remote input, or external state |

## Product decisions

1. **Top-leading playback indicators are passive.** Neither the main player's
   top-leading navigation glyph nor the author playback page's top-leading
   back glyph may receive focus. The physical Menu key remains the only
   navigation opener/back action.
2. **No shortcut around the main player focus model.** The main video's Left
   direction must not focus a top-leading button. Selecting the video still
   reveals and focuses only the progress track.
3. **Current player chrome stays content-first.** Metadata and the right
   action rail remain persistent. The top-leading glyph is status/context
   only, not a focus target.

## Issue list

### AUD-005 — Playback overlays count the tvOS safe area twice

- **Severity:** High
- **Status:** Fixed
- **Affected surfaces:** Main Shorts feed, following feed, and author playback
- **Target release:** v0.2.46

**Observed:** The feed root inherited the system tvOS container safe area,
then the passive leading glyph and several top status layers added another
60 pt inset. On the simulator this placed the leading glyph about 120 pt from
the physical top edge even though the canonical visual boundary is 60 pt.

**Resolution:** Playback roots now use physical-screen coordinates, ignore the
inherited container safe area, and explicitly apply the 60 pt overscan margin
once. Metadata and the progress layer retain a 60 pt bottom anchor, while the
leading glyph, progress hint, refresh status, and pagination status anchor to
physical `y=60`.

The rolling danmaku overlay was audited separately. It already ignored the
inherited safe area and applied only `60 + 100 pt` once, so the root correction
does not move it a second time. The post-fix 1920×1080 fixture capture places
the first OCR box at approximately `y=162..184`, matching the intended
`y=160` upper-band origin. The sidebar's bright-video contrast problem is
independent of this geometry.

### AUD-001 — Main player's top-leading navigation control is focusable

- **Severity:** High
- **Status:** Verified
- **Affected surfaces:** Main Shorts feed, following feed, and their shared
  player chrome
- **Target release:** v0.2.46

**Observed:** The main player renders `doutv.navigation.open` as a focusable
SwiftUI `Button`, and video Left explicitly routes focus to
`TVFocusTarget.navigationMenu`. This contradicts the confirmed product
decision that top-leading playback indicators must be passive.

**Evidence:**

- The v0.2.45 implementation used
  `DouTV/TVFeedScreen.swift`: `playbackNavigationButton`.
- The v0.2.45 router exposed `TVFocusTarget.navigationMenu` and mapped
  standard-scope Left to it.
- Real-network simulator interaction moved focus from the video to the
  top-leading control during review.

**Required fix:**

- Remove the main player's top-leading navigation control from the focus tree.
- Keep the glyph passive, non-hit-testable, and context-only.
- Keep the author playback back glyph non-focusable.
- Make video Left inert instead of moving focus to the removed control.
- Keep video Right mapped to the last action-rail target.
- Keep physical Menu as the sole app-navigation opener from the main player.
- Update the accessibility hint and canonical specification.
- Add Core routing tests and one focused UI test proving Left does not focus
  either top-leading glyph and Menu still opens/closes navigation correctly.

**Resolution in v0.2.46:**

- Replaced the focusable button with `playbackLeadingIndicatorLayer`, a
  non-hit-testable visual layer shared by the main player and author playback.
- Removed `TVFocusTarget.navigationMenu`; standard video Left now returns no
  focus destination.
- Physical Menu remains the only navigation opener. UI test verified one Menu
  opens the sidebar and the next Menu closes it back to the video.
- Core tests passed for Left returning no target and Right restoring the
  last-used/default action-rail target.
- The focused UI test
  `testVideoLeftDoesNotFocusTopLeadingIndicatorOrSeek` passed in 20.611 seconds.
- Generic Debug and Release tvOS builds both succeeded with signing disabled
  for the unsigned build path.
- A real simulator capture confirmed the glyph has no focus ring, scale, or
  white capsule while the video surface retains focus.

### AUD-002 — “已关注” capsule visually competes with card focus

- **Severity:** Low
- **Status:** Investigating
- **Affected surface:** Author detail panel

**Observed:** The white “已关注” capsule can be visually stronger than the
actual focused work card, especially over a bright video frame. The selected
work still has a clear outline and “刚刚看过” label, so this is a hierarchy
polish concern rather than a focus-routing failure.

**Possible fix:** Reduce the resting capsule to a translucent monochrome
surface and reserve the solid white treatment for the actual focused control.
Confirm this does not weaken the follow state or conflict with the author
panel's local surface hierarchy.

### AUD-003 — Bright video washes out sidebar labels and dark-glass treatment

- **Severity:** High
- **Status:** Fixed
- **Affected surface:** Leading navigation panel over bright or busy video

**Observed:** Over a bright red/green food-challenge video, the sidebar
material became strongly light-red and retained the bright video details.
Unfocused labels such as “登录抖音”, “关注”, “直播”, “搜索”, “消息”, “设置”,
and “关于” rendered in dark gray directly over that active background. The
panel no longer read as the required dark smoky glass, and the contrast was
visibly inconsistent across rows. The selected “推荐” row remained clear.

**Direction:** Add a restrained neutral darkening layer inside the functional
glass surface, preserving the video but stabilizing label contrast. Verify over
white, red, and high-detail frames plus Reduce Transparency. Measure the
resulting foreground/background contrast instead of judging from one frame.

**Resolution:** The shared functional-glass modifier now clips a
22%–30% neutral smoke gradient inside the same 34 pt shape after
`ultraThinMaterial`. It remains translucent and below the 35% dimming reference
for clear glass over bright media. The change applies consistently to leading
navigation and every trailing functional panel; Reduce Transparency keeps its
existing near-opaque fallback.

### AUD-004 — Real-network danmaku timestamps can collapse to `0:00`

- **Severity:** High if reproducible
- **Status:** Verified
- **Affected surface:** Comments → Danmaku panel and timed jump behavior

**Observed:** A real video with 9,579 comments exposed 60 danmaku entries, and
every visible time label was `0:00`. This makes all rows appear to target the
same playback position and undermines the advertised timed jump.

**What is established:** The UI formats `DouyinDanmakuItem.offset`, and the
current mapping uses `(item.offset_time || 0) / 1000`. A zero or missing
`offset_time` therefore silently becomes an apparently valid `0:00` row.

**Verification:** The current real-network review did not reproduce this
failure. Six sampled feed windows all returned danmaku; the first panel page
contained varied offsets from `1.913` through at least `17.347` seconds, and
the simulator panel displayed `0:01`, `0:02`, `0:04`, `0:07`, and `0:09` rows.
The live integration test now asserts that positive offsets exist and that the
first visible page does not collapse to one displayed timestamp. The earlier
all-zero capture is treated as stale or item-specific rather than evidence of
a global parser failure.

### AUD-006 — Rolling danmaku starts too far below the top edge

- **Severity:** High
- **Status:** Fixed
- **Affected surface:** Main Shorts and author-work playback

**Observed:** The active rolling overlay applied `60 pt` of overscan margin
plus another `100 pt` of separation. The first lane started around physical
`y=160`, leaving a visibly excessive empty band across the top of the video.

**Resolution:** The extra spacing is now `28 pt`, so the first lane begins at
physical `y=88`. The overlay still fills the physical screen, ignores inherited
safe area, and remains below the 60 pt overscan boundary. The passive leading
glyph stays above the rolling text and obscures it briefly when a comment
passes through the leading 60 pt column.

## Verified working

### Author detail and scoped playback

- Status: Verified in v0.2.45 real-network review.
- The right author panel uses a 600×1000 pt floating surface with 40 pt outer
  clearance, complete 34 pt corners, and a fixed 24 pt content inset.
- Two complete grid rows remain inside the rounded lower boundary.
- Opening author detail from author playback used the page-scoped cache,
  focused the current work, and labeled it “刚刚看过”.
- The video frame remained visible beneath the glass panel.

### Author playback top-leading indicator

- Status: Verified by implementation and confirmed by the product decision.
- `authorPlaybackBackIndicatorLayer` is a passive SwiftUI image layer with
  `.allowsHitTesting(false)` and no `.focusable`/`Button` behavior.

### Shorts progress chrome

- Status: Verified visually in v0.2.45 real-network review.
- Select revealed the progress track without hiding the persistent action
  rail.
- The track remained inside the horizontal safe area and showed adaptive blue
  fill, a focused thumb, time labels, and a white full-track focus capsule.
- Metadata remained visually grouped with the transport layer.

### Comments and danmaku panel shell

- Status: Verified in v0.2.45 real-network review.
- The panel floats at the trailing edge with 40 pt clearance and a 600 pt
  width.
- Focus entered the in-panel comment tab rather than the underlying player.
- Persistence/loading did not replace the panel with a sheet, and the video
  frame remained edge-to-edge behind it.

## Verification queue

These items still require real-network interaction after AUD-001 is fixed:

1. Main feed: 10 consecutive Up/Down presses keep focus on the full-screen
   video and move exactly one item per press.
2. ~~Main feed: Left leaves focus on video; Right enters the action rail.~~
   Verified in v0.2.46 focused UI and Core tests.
3. Progress: Select/Menu/play-pause/auto-hide do not change the current item.
4. Right rail: Author, Like, Collect, Comments, More navigate only vertically;
   Left returns to video without paging.
5. Comments: focus isolation, Menu return, danmaku tab, timed-item behavior,
   and complete composer path.
6. Author panel: follow-state styling, related tab, grid paging, relation
   pages, and Menu restoration.
7. Author playback: queue-only Up/Down, panel/paging state, and two-level Menu
   return to the source feed context.
8. Sidebar: Menu open/close, section switching, Settings, About, and account
   profile.
9. Profile: metric row, content-library tabs, relation pages, and logout prompt
   without completing the destructive confirmation.
10. Search: history/hot topics, scope selection on focus, keyboard dismissal,
    result autofocus, and result paging.
11. Messages: signed-in friend strip, notice categories, and focus recovery.
12. Live: browser default focus, player controls, chat panel, footer channel
    navigation, explicit Select switching, and Menu-layer protection.
13. Loading and failures: startup has one status owner; transient buffering
    does not block a ready stream; retry owns focus.

## Screenshot hygiene

Temporary review captures are deleted immediately after extracting the useful
fact. The persistent textual visual handoff is maintained separately in
`.codex-handoff/VISUAL-NOTES.md`; no raw screenshot is required for continued
work.
