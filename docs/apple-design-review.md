# DouTV Apple Design Review

## Context

- **Platform and framework:** tvOS 18+, SwiftUI with focused UIKit press and player bridges.
- **Product:** an unofficial DouDuo client that preserves the default Douyin content and interaction capabilities.
- **Interaction benchmark:** YouTube Shorts on Apple TV. DouDuo supplies content and feature semantics, not the TV interface.
- **Artifact reviewed:** the SwiftUI source and a 1920 x 1080 tvOS simulator capture.
- **Skill limitation:** the installed `apple-design` references omit tvOS-specific HIG sections. The repository's [`tvos-design-spec.md`](tvos-design-spec.md) therefore remains authoritative for tvOS dimensions and remote behavior.

## Summary

The interface is content-first and now uses explicit focus ownership: video focus pages and moves focus horizontally, the persistent action rail navigates only controls, and Select pauses the current short before the revealed progress layer alone owns Seek. The review found no remaining critical accessibility issue after removing invisible focus targets and isolating live playback. Several larger type styles and hit areas were raised to TV viewing distances. The direct visual reference is Apple's TV app: smoked-glass navigation, monochrome utility controls, a white-capsule focused row, editorial headings, and cinematic shelves. The design's signature is the portrait video floating in a color-derived ambient field, with persistent lightweight metadata/actions and a quiet, transient transport layer. The remote play model separates intentional single-press transport from deliberate double-press feed refresh. Non-playback roots now share one plain-page field, with glass reserved for navigation, controls, modules, and panels.

The shared functional glass now includes a restrained 22%–30% neutral smoke gradient over `ultraThinMaterial`. `materials.md > Liquid Glass` notes that clear glass over bright media can require a dark dimming layer for legibility and gives 35% as a reference point; the app stays below that ceiling while preserving visible video context. This avoids the previous failure where a bright red frame tinted the sidebar and forced inactive labels toward low-contrast gray.

### High: persistent playback chrome and transient progress had one state owner

`focus-and-selection.md > Best practices` asks focus to remain predictable and to move only when a focused item disappears. The previous short-video implementation also mapped video-focus Left/Right to Seek, making horizontal focus navigation impossible and coupling the timeline, leading indicator, metadata, and action rail to one visibility state.

**Applied:** v0.2.43 separates persistent chrome from transient progress. v0.2.46 makes the leading navigation glyph passive and non-focusable. v0.4.5 changes Select to pause the current short before revealing and focusing the progress track. The main glyph, author/title/music metadata, and Author/Like/Collect/Comment/More rail remain rendered regardless of timeline visibility. Video Left opens the current author panel on the main player; video Right restores the last action target; author playback uses both horizontal directions for its action rail. No video-focus short press or hold enters Seek.

After Play/Pause resumes a Select-paused short while its progress track remains visible, the progress layer auto-hides after five seconds of playing inactivity. The transition deliberately restores video focus first, removes the track/status layer second, and then shows a non-focusable 1.8-second “上下键切换视频” hint. Pausing, dragging, hold-to-seek, panels, login covers, and system overlays cancel or suspend the timer. Hiding progress leaves no layout reservation, so the persistent metadata returns to the 60 pt bottom-safe position. Programmatic Play/Pause, paging, likes, collects, refresh, pagination, and panel/Login return paths never show progress.

## Improvements applied

### High: text was below the Apple TV reading floor

Several utility labels were 13-22 pt, including action counts, comment metadata, search hints, and progress labels. `accessibility.md > Vision` calls for legible type and sufficient contrast, while the canonical tvOS contract now uses a restrained Apple TV scale that avoids oversized phone-style type.

**Applied:** introduced shared 21/25/36/44 pt tvOS tokens and raised feed actions, comments, search, login, playback settings, live cards, and input labels to those tiers. SF system type now carries controls and utility copy instead of a second rounded display voice.

### High: focus geometry could escape to the system sidebar

On a full-screen video surface, an upward move could select the TabView sidebar before the next-video command. `focus-and-selection.md > Best practices` says tvOS reliance on directional focus makes every on-screen target important and recommends predictable system focus.

**Applied:** top-level navigation no longer uses the native TabView sidebar, so the video-position focus guard is unnecessary and has been removed. Directional handling remains owned by the video focus surface; live playback uses its own full-screen surface, so Up opens the content footer without exposing navigation.

### High: right-rail targets were visually compact

The action rail used approximately 71 x 99 pt focus targets. `accessibility.md > Mobility` emphasizes sufficiently sized controls and spacing, and the canonical tvOS spec recommends 250 x 150 pt for important focus targets.

**Applied:** the media action rail uses compact 160 x 96 pt targets with 10 pt separation and a 160 pt rail width. This stays well above the general Apple control minimum while preventing the controls from overpowering full-screen video.

Source videos can contain their own white caption cards or embedded phone UI. The action rail therefore sits on a dedicated dark control scrim with a subtle border, so app-owned controls never visually merge with arbitrary content layers.

### High: metadata and actions spread across the full video width

`layout.md > Visual hierarchy` asks related information to be grouped, and `playing-video.md > Best practices` says supplemental information should not obscure media. A full-width overlay made the title block and actions look disconnected on landscape videos, while a narrow title column forced crowded line wrapping.

**Applied:** metadata is grouped in a bottom information band and capped at 60% of screen width with explicit line spacing and directional text shadow, without a rectangular title card. The action rail is anchored to the 60 pt trailing safe margin, and the progress line spans the full screen with the same 60 pt leading/trailing inset.

Search has moved to top-level sidebar navigation. Playback settings now sit in a dedicated first-level utility entry after the content modes because rate, seeking, mute, loop, and refresh are used during viewing; they are separated from content navigation and never appear in the video action rail. The persistent video action rail is ordered as Author, Like, Collect, Comment, and More; the rail avatar has no visible name, and selecting it opens an author detail panel.

The active playback composition now follows the Douyin web page: a persistent bottom information band and an unframed lightweight vertical interaction rail at the trailing edge, with a Select-revealed bottom transport/progress strip. The title block has no rectangular background; directional shadow preserves legibility over changing video frames. The transparent playback Button uses a custom no-background `ButtonStyle` with the focus effect disabled on its content, verified against tvOS 27 screenshots. Active media always preserves its original frame with aspect-fit; portrait, 16:9 and ultrawide content use the ambient field only in unused edges. Only the author-detail browsing backdrop may fill and crop because the active playback chrome is fully covered.

### High: playback needed a dedicated full-screen context

Measured against the canonical tvOS contract and `playing-video.md > Best practices`, playback should feel like media rather than a page embedded in navigation.

**Applied:** top-level navigation is a controlled leading overlay rendered outside the media surface, so no TabView chrome can remain over playback. Live playback uses an isolated full-screen surface, and only floating focus controls appear above the media. The feed remains edge-to-edge with the ambient/softened background required for portrait content.

### Medium: text input underused low-effort paths

`entering-data.md > Best practices` recommends offering choices and minimizing typing. The comment panel only exposed the full keyboard path.

**Applied:** comments now surface three quick reactions before the full composer, identify the shadow input trigger as supporting system dictation, and retain QR login plus the complete native tvOS keyboard flow.

Comment and live-chat composers now also expose “在手机上继续” with a generated QR code for the current short-video page or live-room page. The system keyboard remains available, so the mobile path is an additional low-effort escape route rather than a replacement for text input.

### Medium: Liquid Glass discipline

`liquid-glass.md > Review checklist` limits glass to the floating functional layer. The video, metadata, and cards remain standard content surfaces; material is restricted to controls and side panels. No manual `glassEffect` is used.

Search follows the same layer split. Its magnifying-glass icon, field, and submit action form one leading-aligned rounded smoky-glass control. The field itself is a dark shadow-input trigger; the live keyboard appears in an isolated input sheet. Search history follows the reference app as a content-sized capsule flow inside a functional panel, while hot searches use ranked rows. The field focus state uses a white outline, scale, and shadow rather than brightness alone.

The search title and control remain fixed while search history and hot topics scroll below them. Hot search starts with a nine-item preview and a full-width “查看完整热榜” action; two-digit ranks use a dedicated 44 pt numeric column. Search results intentionally retain the replicated app's structure instead of using generic media cards: General starts with one plain user row and a divider, Users uses two-column plain information rows, and Videos uses a fixed six-column grid of 3:4 covers with title and like count laid over the bottom gradient. Each media card is sized by its grid container before the remote image is laid out, preventing real-image intrinsic dimensions from overlapping neighboring cells. Focus enters a scope tab and selects it immediately; the tab itself remains text plus underline, with scale and shadow as focus feedback. Full-width user rows use an inset border without scaling so their avatar and endpoints cannot be clipped by the scroll region.

The security-verification behavior follows the replicated app rather than bypassing it. Search requests use the warm hidden `/jingxuan` page's own SDK context, are serialized at 1.2 second intervals, and retry `verify_check` after 3 and 6 seconds. v0.4.5 removes the ineffective JavaScriptCore-first attempt for page-only search endpoints and applies a 24-second whole-operation timeout. If Douyin still requires verification, the page shows the scoped Retry state instead of returning an empty page or claiming success. Initial completion of a submitted search or scope load moves focus to the first result, while pagination never steals focus from “Load More” or an already browsed card.

### Medium: utility and profile surfaces were redundant

`layout.md > Visual hierarchy` calls for grouping related controls and progressive disclosure, while `buttons.md > Style` asks for one or two prominent actions rather than duplicate entry points.

**Applied:** the profile identity header is fixed above the six-tab content library and is the only signed-out login entry. Selecting “My” enters the page without opening a QR sheet automatically; pressing the focused header opens login. No separate login capsule or repeated library-login buttons are rendered. Settings and About are standalone full-screen destinations after the sidebar separator. Cover and avatar artwork is fetched only over HTTP(S); the app stores no local media copies.

Messages is a top-level destination. Its leading content follows the reference message page with a friend-avatar strip before the notification categories; each friend card opens the existing author page, and an empty following list hides the strip. The “Collections” library tab exposes the music/mix/series secondary page, while watch later is its own tab. Comments use a floating right panel with 40 pt screen clearance on every side. Following, Followers, Messages, and music/mix/series use dedicated plain pages rather than nested glass on top of glass.

The author page follows the iPad reference's hierarchy without taking over half the display. It uses the same 600 pt trailing-panel width as every other right-side panel, with 40 pt screen clearance, full 34 pt corners, the navigation panel's `ultraThinMaterial`, border, highlight, and shadow, a fixed 24 pt content inset, a compact identity header, a single-row text metrics band, a multiline left-aligned bio, and a works-only two-column grid. A short profile fully shows the first two rows; a multiline bio is allowed to push the grid down and scroll. Focused cards remain fully visible without overlapping adjacent cards or boundaries. Avatar, metrics, bio, and grid are separated by explicit module boundaries.

Opening a work follows the replicated app's standalone list-player behavior: the author panel remains as the source return context, while a separate full-screen SwiftUI page owns the video. It reuses the home player's persistent metadata/actions, Select-only progress, auto-hide, and Menu layering, replaces the navigation Menu control with a persistent non-focusable leading back indicator, filters navigation to the source author, prefetches the next author page four items from the tail, and deduplicates merged works. Author playback horizontal directions both enter the persistent action rail; only progress owns Seek. Author, Comments, and More panels open within this new page rather than navigating back to the home layer. The page owns a separate author-panel cache whose first grid presentation is seeded from the active author queue and whose profile, works, pagination, focus, and “刚刚看过” state remain local to that panel instance. Closing and reopening the same panel restores its last focused work and position unless playback changed. On dismissal, the source panel returns with its own unchanged queue, cursor, focus, scroll position, and “刚刚看过” state; secondary state is never merged into the home surface.

Following and follower destinations mirror the replicated app as separate application-root list pages instead of adding a second in-panel tab hierarchy or a business-specific route type. The title carries the loaded/total count, each row uses the familiar avatar, nickname, and one-line signature pattern, pagination continues at the list edge, and completion uses the restrained “到底了” footer. tvOS keeps its larger type and focus highlight without adding chevrons or duplicate labels. Selecting a listed user pushes the author-playback page route with its author panel already visible. The user’s own follower rows replace the mobile context menu with one visible secondary Remove focus target and a system confirmation alert, preserving the capability without inventing a remote long-press.

Following and follower destinations are independent entries in the application root route stack. No `profileRoot` or `RelationsRoute` instance is created. The covered My section leaves input and accessibility ownership; the selected list page remains mounted while author playback is presented. Returning restores the same pager, loaded users, scroll position, and focused row before the next Menu restores the source metric. This removes the old double-blur surface and the intermediate nested-author view.

Library data is a network product with an account-scoped stale-while-revalidate cache. The cache key is derived from a SHA-256 hash of session identity rather than a raw Cookie, is restored before the refresh, and is purged on account change or logout. This preserves fast return visits without exposing one profile's account library to another.

### Medium: sidebar groups were too dense

`layout.md > Visual hierarchy` says related items should be grouped and separated with deliberate negative space. The leading navigation previously stacked the profile, section labels, and four content rows with only 6 pt between controls, making the TV app reference read as one compressed block.

**Applied:** a runtime comparison against Apple's current TV app artwork removed the redundant “观看” heading and restored the TV app's direct profile-to-navigation flow. The official 2416×1360 marketing capture maps to a 1920×1080 logical canvas at 1.258×; its sidebar edge is about 49–50 pixels inside the screen, which rounds to 40 pt. The navigation panel therefore uses 320 pt width with 40 pt outer spacing on every side; its internal horizontal, top, and bottom insets are 30/28/24 pt. The 80 pt profile entry is followed by a 24 pt break; the four 64 pt rows use 10 pt spacing. Navigation symbols sit in 34 pt dark circular badges, and the focus surface is a complete capsule rather than a small-radius rounded rectangle. Content and utility groups are separated by 24 pt, a divider, and another 18 pt gap. The panel samples the video directly through `ultraThinMaterial`; the previous independent black fill was removed because it suppressed the blur and made the panel read as opaque. A weak diagonal highlight and a 6% outside scrim preserve legibility without flattening the glass. Focus capsules grow inward at a smaller 1.02 scale so the added spacing remains stable.

The menu now follows Apple's brief, precise feedback-motion guidance: insertion combines a 0.24-second fade, no more than 36 pt of leading travel, and a 1.5% scale anchored at the leading midpoint. It no longer travels its full width from offscreen like a generic drawer. Removal uses a shorter 0.18-second fade, and Reduce Motion resolves directly to the final state. The short-video and live right-side controls also share one centered internal axis so symbols, counts, and labels no longer drift toward a trailing or leading edge.

### Medium: spacing and type scale were normalized

The playback overlay now uses one 30 pt horizontal baseline for the passive leading glyph, bottom metadata, progress strip, and trailing action rail. The timeline and elapsed/duration labels sit 60 pt above the bottom edge, with only their gradient continuing to the edge so the transport row reads inside the screen. Comments, live chat, leading navigation, and author detail share one 40 pt screen-clearance rule. Author detail remains a trailing panel; Following, Followers, Messages, and Collections are plain pages, while any cards inside them belong to their content layer. Focus scaling is anchored toward the screen interior so growth never collides with page or panel boundaries.

The leading playback navigation control is now a persistent 60×60 pt passive icon-only circle on the main player. It exposes a non-actionable accessibility description without adding visible “菜单” copy, cannot receive focus, and does not respond to Select. The author playback route uses the same passive treatment with a back symbol. Physical Menu is the only navigation/back control on these playback surfaces; the glyph visibility still does not depend on the progress layer.

The full-screen playback routes now lay out in physical-screen coordinates and apply the 60 pt overscan margin once. Previously, inherited tvOS container safe-area insets and explicit 60 pt paddings could stack for top overlays while the bottom metadata relied only on the inherited inset. This was an inconsistent application of layout guidance rather than a need for less edge clearance: critical playback content still stays inside one 60 pt boundary, but the boundary is no longer counted twice.

The author page now follows the Douyin web profile hierarchy in a 600 pt floating `ultraThinMaterial` glass panel with a fixed 24 pt ScrollView viewport inset on all four sides. Its 552 pt profile cover uses only `cover_url / white_cover_url`, maintains the fixed 3:1 ratio (`184 pt` high), and uses a complete 24 pt continuous-corner treatment rather than entering the panel edge. The cover contains the 128 pt foreground avatar, name, Douyin ID, and follow action inset another 20 pt from the cover edge; the multiline bio, IP, three text metrics, and works-only grid follow below. The real 1125×633 artwork is fill-cropped and never sets page height. The player remains full-screen with aspect-fill behind the glass. Author detail adds no avatar atmosphere, page-wide scrim, or second material layer. The metrics use equal-width columns and the works count and related-mode switch are removed. Scrolled content is clipped to the fixed inset viewport, while the focused card remains fully visible with its scale, stroke, and glow. Selecting a work presents the separate full-screen author player and restores the prior feed item and playback state when closed. No top-right close control is added.

Full-screen destinations use `TVPageScaffold` in its plain style with 60 pt outer clearance; trailing panels use one 600 pt `ultraThinMaterial` treatment with 34 pt continuous corners, border, highlight, elevation, and a Reduce Transparency fallback. Author detail, comments, playback More, and live chat share the trailing geometry. `TVDialogScaffold` is reserved for scoped tasks such as login and text input. Content cards stay in the content layer and do not stack additional material. Control groups use 16 pt spacing, independent modules use at least 28 pt, and focused controls retain at least 12 pt clearance from neighbors and borders. Menu is the single dismissal path.

The page scaffold now positions every non-playback root explicitly in the physical screen coordinate space and uses the same 60 pt value on leading, trailing, top, and bottom. This prevents the horizontal safe-area expansion used by full-screen playback from turning the page margin into a left-only inset. Search, My, About, Messages, Settings, and Live Browser therefore share one centered plain-page boundary.

Persistent instructional copy was removed from the sidebar, search, playback settings, live browser, and live player overlays. The same guidance remains in accessibility hints or appears only when an error requires an action, keeping playback surfaces focused on content.

Side panels now use an explicit focus-and-input gate. Comments, playback More, author detail, and live chat move focus into the newly presented surface on appearance and disable the underlying video or covered panel for directional input. Comments, playback More, author detail, and live chat float over a full-size video without changing its frame or layout. Following, followers, collections, and playback pages use the application root route stack instead. Covered pages are removed from both focus and accessibility while a higher route is visible. This keeps every arrow press scoped to what is visually on top, restores the prior layer after one Menu press, and restores feed paging only after the final layer closes; Seek becomes available again only after Select reveals the progress track. On shorts screens, one remote Play/Pause press toggles playback and exposes a labeled floating state; a second press within 0.38 seconds refreshes the feed. Live playback retains play/pause.

The presentation hierarchy is now explicit and testable: global modal, highest side-panel depth, page overlay, playback controls, then playback surface. A global modal outranks every side panel; a nested side panel owns all focus until dismissed; and directional playback commands are unavailable whenever any higher layer owns focus. `TVPresentationStack` in `DouTVCore` encodes this order, single-layer dismissal, and the playback direction gate.

Shorts playback now exposes both initial item loading and playback stalls through `AVPlayerItem.status` and `AVPlayer.timeControlStatus`. A compact buffering badge appears only after 350 ms. Playback failure presents a focus-isolated recovery page with Retry and Next; the video surface is removed from directional focus until recovery.

Startup now follows DouDuo's cache-first behavior while retaining one visible status owner. The stable-account-scoped ten-minute recommendation snapshot is filtered through the same seen-ID policy as network paging before it supplies a queue, current item, playback surface, and focus without a blocking cover. If no unseen snapshot exists, the app presents a separate edge-to-edge startup page rather than decorating an empty player: the complete transparent project lockup is extracted directly from the App Icon, preserving its original graphic-to-`tv` proportions, with a system progress indicator over a dark neutral spotlight. The lockup has no card background and is intentionally sized for TV viewing distance. The page intentionally omits menu and navigation surfaces; its focusable page consumes remote input and absorbs Menu so the loading page cannot accidentally open navigation or leak to the system. Video buffering and explicit refresh remain suppressed until their own valid states, preventing stacked prompts. This applies `loading.md > Best practices`, which favors immediate context and reserved, non-decorative waiting feedback.

The author page is works-only. The former `作品 / 相关` tabs, related request path, cached related pager, and mode focus state were removed so the first work row has one unambiguous upward focus target: Follow.

Progress and the persistent action rail are Menu-owning surfaces. One Menu returns focus to video, hides progress if present, and shows the navigation hint from progress/action focus; a short guard absorbs duplicate Menu events. Only a subsequent Menu from video opens the leading navigation panel, or exits the author playback route. The passive leading glyphs never become Menu layers because they never receive focus.

The signed-in sidebar and login-success state now bind to the network account profile rather than a fixed product label. The avatar is HTTP(S)-only, the nickname comes from profile/self, and a profile loading state prevents a transient wrong identity. The sidebar uses one centered username line beside the avatar, keeping login state in the accessibility description instead of adding visual repetition. A short navigation-reopen guard also absorbs duplicated Menu events from a real remote after a side panel closes.

Live verification found that the signed public-profile endpoint can return an empty HTTP 200 body. Author detail therefore falls back to the public legacy profile endpoint, which supplies avatar, bio, follow state, and text metrics. Author works retain the native challenge/`a_bogus`/SecSDK fast path; if Douyin rejects it, a hidden WebKit crawler loads the real page so the platform's own security runtime can supply the dynamic session state. The WebView is never shown and never owns focus, so the TV panel hierarchy is unchanged. After a real scanned login, page 1 returned 21 works and page 2 returned 18 works with a forward cursor and no duplicate IDs. Signed-out pagination can still terminate with an empty second page; paging state and local deduplication remain covered by `AuthorWorksPagerTests`.

All user-readable TV text is at least 21 pt for secondary copy and 25 pt for body copy. Menu-bearing non-playback roots use a 32 pt page title and 28 pt section/content titles; no visible page text is larger than its title. Playback pages, standalone panels, and task dialogs retain their separate larger-title scale. The feed's temporary `1/4` position ornament was removed because it no longer serves a focus-boundary purpose.

### High: frosted-page and dialog treatment was inconsistent

`materials.md > Liquid Glass` and `liquid-glass.md > Layer discipline` distinguish floating functional surfaces from content cards, while the repository's tvOS specification requires one shared panel treatment. Search, Profile, and Live Browser previously sat on page-wide dark scrims, and dialogs used centered strokes that could read as a second outer ring around the glass. Focus surfaces also mixed system focus effects with custom outlines, causing some capsules to highlight the inner text rather than the full control frame.

**Applied:** Search, Live Browser, Profile, Messages, Settings, and About use the plain-page treatment with a 60 pt safe boundary and no screen-sized rounded glass card. Login and input tasks remain full-screen material surfaces without a system `.sheet` card. All custom button styles disable the system focus effect and draw their own inset outline over the complete padded target. Profile metrics use content-driven single-line slots with horizontal padding so “获赞、关注、粉丝” remain aligned and never wrap. There is no duplicate top “作品” entry; the content-library Works tab is the sole works destination. The signed-in sidebar nickname stays at the 21 pt secondary tier.

The full-screen dialog material is intentionally more opaque than a playback HUD. `materials.md > Liquid Glass` recommends the regular variant when a surface contains significant text or its background could hurt legibility, so the shared scaffold now uses `.regularMaterial` directly, followed by a 30% black backdrop and a 76% dark panel surface. This keeps only a subdued trace of video context visible while preserving television-distance text contrast; the former near-clear and ultra-thin treatments made dense settings and comment forms harder to read and were rejected.

### High: the play/pause semantic lacked direct state feedback

`feedback.md` asks for feedback in the interface, while `playing-video.md > Best practices` asks a custom player to preserve familiar transport expectations. The previous shorts mapping used Play/Pause only for refresh and exposed state mainly through a small progress icon.

**Applied:** one Play/Pause press now toggles playback and shows a centered glass badge with “播放中” or “已暂停”; a second press within 0.38 seconds restores the prior state and refreshes the current recommendation or following stream. When progress is visible, its status/time row includes the current play/pause word and the accessibility value updates immediately. Play/Pause itself never reveals progress. Live keeps its independent play/pause behavior.

The double-press refresh path clears the transient playback badge before starting the network request, so only the top refresh status remains visible.

### Medium: the focused progress control did not yet match the Apple TV transport

`playing-video.md > Best practices` asks a custom player to reference the system player so familiar transport expectations survive. tvOS XCTest also cannot synthesize a coordinate drag on the Siri Remote touch surface, which made the previous playback-control migration easy to leave under-specified.

**Applied:** progress starts hidden and is rendered only after Select on the video focus surface. That press pauses the current short and immediately focuses the bottom progress track; paused progress remains visible until Play/Pause resumes, after which the five-second auto-hide timer can run. The status/time row remains a separate non-focus surface. The resting track is 4 pt and grows to 8 pt when focused; background, buffered, and elapsed segments are layered in neutral white, with a 14 pt white thumb. A 1.5 pt white capsule, 12 pt horizontal inset, and restrained halo provide focus feedback without a large focus card. System blue is no longer used by the custom transport.

The focused progress track is an explicit vertical-input island: Up and Down are consumed and focus stays on the timeline. The action rail is entered from video-focus Right, and its own Up/Down navigation remains independently deterministic.

`focus-and-selection.md > Best practices` notes that tvOS users rely on directional focus to reach every onscreen element and that focus movement should be predictable. Simulator verification found that native geometric movement could skip the timeline or the visually adjacent Author avatar. The action rail now passes each button's own identity into the shared `FocusRouter`, so every press resolves exactly one canonical neighbor: More → Comments → Collect → Like → Author upward, the reverse downward, right pinned at the rail boundary, and left returning to video. The Author button's existing 1.12× trailing-anchored avatar treatment remains its visible focus feedback.

`color.md > Best practices` recommends consistent semantic colors and alternatives to color-only meaning, while `accessibility.md > Vision` requires information beyond color alone. The transport therefore uses one neutral white family and distinguishes background, buffered, elapsed, and focused states through opacity, thickness, thumb geometry, outline, halo, and the separate status/time row. Removing the former blue also avoids colliding with other semantic blue states.

Focused progress accepts horizontal Siri Remote touch-surface panning through a horizontal-only `UIPanGestureRecognizer` in the window input bridge. The drag uses a nonlinear, duration-aware mapping with a maximum 90-second span rather than a fixed 50% multiplier. The visual target changes first; PlaybackController permits low-frequency preview seeks but keeps at most one AVPlayer seek in flight. Release discards an unexecuted preview and commits the latest absolute target with a bounded tolerance. Directional Left/Right respond immediately with duration-tiered steps, while a hold produces a continuous accelerated scrub instead of changing playback rate.

`AVPlayerViewController` remains a Debug-only visual and remote baseline. Its native transport bar does provide remote scrubbing and pause, but embedding it does not expose the system transport controls in the app focus tree; presenting a second controller cannot reuse the already-attached `AVPlayer` without losing video output. Production therefore retains the custom transport while matching the system player's neutral hierarchy and adding explicit preview, settling, latest-target, and stale-callback handling.

### Medium: page spacing and alignment were uneven

`layout.md > Visual hierarchy` says related items should be grouped and aligned, while unrelated groups need negative space. Several screens mixed centered headings, full-width controls, and tightly stacked groups without a stable module rhythm.

**Applied:** page titles, descriptions, settings groups, Profile metrics/tabs, and Search panels are leading-aligned. A 16 pt control rhythm and 28 pt module rhythm separate controls and blocks; the larger 36 pt rhythm separates content groups. Settings and About use left-aligned grouped rows. Search occupies the full safe-area content width.

All task inputs use one `TVShadowTextInput` surface: full available width when the layout is fluid, 72 pt height, 20 pt continuous corners, 20 pt horizontal inset, and one inset 3 pt white focus outline. The outline and background are applied to the complete input shell rather than the hidden TextField's content width, so prompts, typed text, trailing keyboard glyph, and all four rounded edges share one exact boundary. Empty prompts are vertically centered; typed text aligns to the upper leading edge. The underlying TextField remains the keyboard owner but is visually hidden, so tvOS does not draw a second white focus pill.

Comment, danmaku, and live-chat previews now share one emoji source. The official image is shown when available, while common official tokens use local Unicode fallbacks during loading or after a failed download; non-chat fields such as search and numeric verification remain literal. Every input keeps 44 pt from adjacent emoji, suggestions, errors, and actions because the focused input halo requires visual separation. The input shell only shows that halo while it remains the owning focus target; moving to an emoji or action clears it immediately.

### v0.3.2 Liquid Glass control audit

`liquid-glass.md > Review checklist` distinguishes the floating functional layer from content cards and discourages applying glass to every custom control. The tvOS build contains no manual `glassEffect`, `GlassEffectContainer`, or system `.glass` button style. Navigation, trailing panels, task inputs, media controls, transient badges, and passive indicators remain the only material surfaces. Direct single-control `ultraThinMaterial` fills now use `TVAdaptiveGlassFill`, so Reduce Transparency produces a near-opaque fallback instead of leaving translucent HUDs unchanged.

Content-layer interactions deliberately remain non-glass. Settings choices, profile-library tabs, search scope tabs, cards, rows, and utility actions use monochrome white capsules/fills, underline or inset outlines, scale, shadow, foreground inversion, and press opacity. Focus effects are disabled only where those complete custom surfaces replace the system focus effect; this is the repository's explicit Apple TV visual contract rather than an attempt to imitate Liquid Glass on content. The audit found no focus style that communicates state by color alone.

### Medium: Settings, About, and Profile were not using the reference app's applicable structure

The reference app groups settings by purpose and exposes version, release notes, repository, and feedback in About. The tvOS implementation need not copy phone-only appearance, cellular, PiP, offline, or payment surfaces, but it should not omit the applicable account and playback actions.

**Applied:** Settings is grouped into Quality, Playback Preferences, Recommendations, and Data. Current-video playback controls moved to the right action rail’s More panel. About remains a full-screen page with version, Build, platform, sideload distribution, release highlights, GPL-3.0 attribution, the MIT crawler runtime, and phone-QR project links. Profile logout is a visible action at the trailing end of the metrics row, separated from the reference-order metrics.

### Medium: failure states retained irrelevant controls

`feedback.md` favors actionable error recovery and `alerts.md` asks that unnecessary choices not compete with the next step. The live playback failure overlay still exposed Chat even though the room had not loaded.

**Applied:** live playback failure is now a frosted recovery card with a single “重新连接” action and retry focus. Chat and footer entry points are absent until playback context exists.

### High: live controls and long-list focus were not deterministic

The live player still mapped Left/Right to Seek, exposed timeshift semantics, left the full-screen player focus surface active under visible controls, and only handled Up/Left from action-rail buttons. Visible controls could therefore open without owning a stable focus target, and Follow-down could fall through to geometry instead of reaching Chat.

**Applied:** live playback is now real-time only. Left/Right are inert, the timeshift feedback and Return to Live action are removed, and the full-screen player surface leaves the focus tree whenever controls, footer, chat, or failure owns the screen. The physical Play/Pause key is the only playback toggle. The control layer exposes a passive “播放中/已暂停” capsule and an action rail containing optional Follow, optional Quality, Chat, and Browse; the first available action owns focus and the shared router moves deterministically through the rail.

Live Browser shelves and grids now reserve 32 pt horizontal and 24 pt vertical
focus clearance around each card. The focused 1.055-scaled card keeps at least
12 pt inside the page side boundary, and the final grid row remains above the
60 pt bottom page boundary.

The browser header is fixed above the data scroll area. Loading uses shelf-shaped placeholders, Refresh owns focus while no channel exists, and Retry owns failure focus. Retained and current-channel targets use container-specific anchors, and vertical/horizontal lazy containers scroll the target into view before focus is restored. A generation token cancels stale delayed requests, and covered browser updates no longer reset player focus.

Live loading presentation now depends on `hasReadyMedia` as well as `isBuffering`. A ready stream that temporarily waits no longer displays the central loader. If the asynchronous stream resolver finds a different HLS URL while playback is already ready, it updates metadata for future reconnect without replacing the active player or reopening controls.

Simulator stress testing found that a duplicate Menu event after closing Live Controls or Footer could pass through and return the player to the browser. A shared 350 ms Menu burst guard now consumes repeated Menu events after any Live layer closes. Play/Pause also preserves the current layer: hidden controls stay hidden, while a visible action rail or footer retains its focused control.

### High: page roles and entries diverged from the reference app

The reference app keeps application settings, the current-video action menu, messages, and personal content in separate destinations. TV width also supports denser grids than the phone source.

**Applied:** Settings and About are full-screen section destinations hosted by the shared `TVRootPage`. Current-video controls, refresh, watch later, and not-interested open from the right action rail’s More entry in a 600 pt trailing panel; sharing is intentionally omitted. Messages is a top-level destination. My follows the reference structure with left-aligned “获赞、关注、粉丝,” followed by six content-library tabs where Works appears only as a tab, and a responsive six-column grid. Search uses the reference text-tab hierarchy (“综合、视频、用户、直播”), two-column user rows, and portrait live cards. Messages can use a two-column content grid; Following and Followers deliberately use one-column plain rows. Comments remain single-column for reading.

The progress track is 4 pt high and 8 pt focused. Background, buffered, elapsed, thumb, outline, and halo share a neutral white visual family. When hidden, all of those elements leave layout and the persistent metadata falls to the 60 pt bottom-safe position. When visible, the title/music and status/time rows use balanced compact clearance around the timeline, and the status row lands on the 60 pt safe edge. The focus capsule keeps 12 pt around the track ends and remains visually separate from the status row. Module gaps remain at least 16 pt between controls and 28 pt between independent modules.

### High: video handoff could crop or deform the active frame

`playing-video.md > Best practices` says to always display video at its original aspect ratio, while `motion.md > Best practices` asks feedback motion to be brief, precise and non-distorting. The previous policy chose aspect-fill for landscape/wide content and switched gravity between items; SwiftUI's current-item animation also wrapped the player bridge. This cropped wide edges and could expose stale or implicitly animated layer geometry during handoff.

**Applied:** v0.2.44 makes every active short and author-work video use `resizeAspect`. The ambient derived field, not the video, fills unused screen edges. Only the author-detail browsing backdrop uses aspect-fill, after the active playback chrome and controls are hidden. `PlayerLayerView` applies player/gravity updates inside a disabled Core Animation transaction, and current-item animation is scoped to chrome instead of the player layer. This keeps the visible frame complete and stable while adjacent players are exchanged.

The hidden metadata state now relies on the tvOS vertical safe area rather than adding another safe-area-sized inset. The earlier 60 pt bottom padding plus 26 pt internal bottom padding produced an approximately 146 pt gap below the music line. v0.2.45 removes both bottom paddings and uses top padding only, so the final music line meets the system safe-area edge. A reversible 93 pt offset moves the metadata up for the visible progress state, placing the music line about 24 pt above the progress track. The track uses the same visual gap to the status/time row, whose bottom edge lands directly on the 60 pt safe line, so the three transport elements form one balanced module without extra decorative clearance. The timer restarts if a real HLS buffering transition temporarily publishes a non-playing state, so progress cannot become stranded onscreen.

### High: repeated recommendations and incomplete following behavior

The reference app treats Recommendation as an account-specific discovery feed and Following as a chronological feed from followed authors. Applying one generic paging policy to both caused repeated recommendations after refresh while losing the retained following queue and current work during channel switches. Its cold-start path also removes watched cached videos before offering immediate playback.

**Applied:** Recommendation now keeps a persisted seen-ID history under a stable account identity rather than rotating session credentials, caps it at 5000 entries, excludes the active queue on refresh and startup-snapshot restore, deduplicates every incoming page, and fills toward six fresh items across at most eight requests. Existing session-scoped records migrate once to the stable namespace. Following deliberately ignores seen-history filtering, retains its queue and current item across navigation, deduplicates pages by work ID, and stops on an empty page or a cursor that does not advance.

### High: danmaku existed only as a hidden list

The reference app renders video danmaku as a visible, synchronized upper-screen experience while still providing a complete composer and list. The previous TV implementation exposed fetched entries only inside the comments panel.

**Applied:** active videos now automatically load 30-second danmaku windows and render them in a non-focusable upper-third rolling overlay. The region begins 28 pt below the top safe area and uses the reference app's 17 pt text, 32 pt lanes, and width-dependent 8.5–6.0 second travel time. Density maps to 2/4/6 lanes and 3/6/12 items per second, repeated text is deduplicated for ten seconds, and the complete panel retains timed navigation, login, retry, system-keyboard input, QR continuation, and posting. The Settings page adds a direct on/off control while preserving the density choice.

The overlay container now explicitly fills the physical screen and ignores the tvOS safe area before applying the canonical top origin. This removes a double inset that had moved the first lane from the intended approximately 160 pt screen coordinate to roughly 220 pt. A real-network 1920×1080 capture shows the comments in the upper band rather than near the lower half.

### Medium: author detail began network work only after opening

`loading.md > Best practices` favors immediate context and feedback rather than making a new surface wait for avoidable work. The author panel only created its profile/works cache when selected, delaying content and default focus.

**Applied:** the current video now prefetches author profile and first-page works into the page-scoped cache. Every playback-page author panel starts in Works mode, seeds the grid from the active playback queue, and focuses the first available work without automatically relocating to the current video. Closing and reopening restores the user's retained work. Selecting another work inside an author-playback panel switches the current page video and closes the panel without creating a nested route or second playback session. A focusable loading placeholder covers the gap before the first card is available.

### Medium: live and Messages still performed avoidable cold work

`loading.md > Best practices` favors immediate context and treats visible waiting as something to remove when the next state is predictable. The Live module previously resolved the next room's H.264 URL but did not keep that stream decoding, while Messages began its notice and friend requests only after the destination appeared.

**Applied:** the forward live room runs continuously in a muted hidden `AVPlayerLayer`. Selecting it transfers the already-decoded player to the visible surface, and the previous room is released. Preload always uses the full warm player; low-power, cellular, and thermal state do not downgrade it. Background and memory-pressure releases remain for process safety, and the warm window rebuilds when the app returns to the foreground. Messages preload the default notice page, friend strip, and initial artwork under the current account scope while the feed remains visible.

### High: author layout and the secondary playback route needed final containment

`layout.md > Visual guides` treats content clipping as a layout failure rather than an acceptable overflow state, while `focus-and-selection.md > Best practices` requires focus to move deterministically from removed or covered content. The author grid could reach the rounded panel boundary, and the scoped player inherited an extra horizontal safe-area inset after the author-player route became a separate full-screen surface.

**Applied:** the author panel remains on the shared 600×1000 pt floating surface with a fixed 24 pt ScrollView inset. A short profile fully shows the first two rows, while a multiline bio may scroll the grid. Focused captures verify that the complete focused card, scale, stroke, and glow stay above the panel-bottom clearance and do not overlap the other row or profile modules. The standalone author player ignores only the inherited horizontal container safe area, so its left return mark and right action rail sit on the physical-screen 60 pt margins instead of approximately 120 pt.

The secondary player's information architecture now follows DouDuo's list-player behavior while retaining the tvOS focus contract: opening uses the selected author-work queue; Up/Down stay inside that queue; preloading covers the next three works; the next author page begins four items from the tail and is author-filtered, cursor-guarded, and ID-deduplicated. Panel close/reopen restores the retained work and frame instead of recentering the current item when the card was already visible. Returning restores the source feed item and play state while leaving the source panel's queue, cursor, focus, scroll position, and “刚刚看过” state untouched; the secondary panel never overwrites those values.

## Craft notes

- **Signature:** the edge-to-edge video field is framed by persistent editorial metadata and a quiet action rail, with a passive leading navigation affordance on the main player and no navigation bar or feed-position ornament. The tvOS icon uses a centered colored Douyin-note mark with a larger white `tv` wordmark on black, keeping the mark compact and recognizable at Home Screen distance.
- **Icon layers:** the current icon uses two valid tvOS layers, an opaque rectangular background and a transparent foreground mark. The legacy empty middle layer and all generator-created drop shadows were removed so depth, edge shadows, and parallax are produced only by tvOS.
- **Color:** LIVE red remains exclusive to live status. The pink accent is reserved for likes and selected emphasis. Short-video transport uses neutral white over a dark playback scrim; no blue fill or thumb is used.
- **Restraint:** persistent information is kept to author/title/music, action counts, and the main player's compact Menu affordance. The navigation borrows the TV app's dark glass and white-capsule focus language without copying its brand rows or editorial artwork. Comments and live chat use floating side panels with the same screen clearance; author detail and secondary destinations use floating pages.
- **Trade-off:** the canonical spec requires controls to auto-hide after five seconds. Because timed disappearance can disadvantage slower interaction, the video remains a large stable focus target. A shorts Play/Pause press toggles playback and a second press within 0.38 seconds refreshes the feed; the live player keeps play/pause.

## What works

- Content remains full-screen and visually dominant.
- Direction semantics are separated with an explicit video state and button state.
- Adjacent short videos are prepared behind the active one and handed to the visible player layer without reopening transport or action chrome.
- Current live channel is marked, and the footer preserves playback while switching.
- Loading, buffering, playback failure, and retry states provide feedback in context.
- Side panels do not resize or pause the video in the comment or live-chat flows; both use the same trailing glass overlay.

## Platform notes

tvOS-specific focus, Menu, page-up/down, and directional remote mappings are verified by `XCUIRemote` tests. tvOS XCTest does not expose coordinate dragging for the Siri Remote touch surface, so touch-pan mapping has a Core unit test and the end-to-end gesture still requires a physical remote check. Reduce Transparency was verified by changing the tvOS 27.2 simulator system preference and rebooting; the runtime reports Increase Contrast as unsupported, so that system state remains a physical-device/new-runtime check while the code continues to use adaptive system colors and non-color focus feedback. The `apple-design` skill's reference library omits those platform sections, so future reviews must combine its accessibility, typography, color, input, live-video, and Liquid Glass guidance with [`tvos-design-spec.md`](tvos-design-spec.md).

### v0.2.50 transport refinement

The final custom transport uses a restrained neutral-white hierarchy rather
than transport blue, keeps the title/music and status rows balanced around the
timeline, and places the elapsed/duration row directly on the 60 pt safe edge.
The timeline owns Up/Down while focused, directional taps respond without
debounce, holds accelerate the scrub target, and the preview/seek/settling state
machine prevents player callbacks or stale completions from pulling the thumb
backward. A Debug-only AVKit screen preserves the system-player benchmark;
production playback remains `AVPlayer + AVPlayerLayer`. Physical Siri Remote
touch-surface drag is intentionally left for user acceptance because simulator
XCUITest cannot synthesize it.

### v0.2.50 comment emoji, danmaku readability, and trailing-panel motion

**Summary: Good.** The new work resolves the previous readability and
navigation trade-offs without adding another visual system. Comment emoji use
official artwork inline with the existing type hierarchy, danmaku remain a
non-focusable editorial overlay rather than a glass surface, and author/comments/
More/live-chat panels all share one trailing entrance and direct dismissal.

`typography.md › Ensuring legibility` calls for sizes and weights that remain
readable at viewing distance. Danmaku now use 26 pt semibold text on 48 pt lanes,
with light/standard/high density capped at 2/4/5 lanes inside the hard upper-third
region. The larger type and lane geometry are calculated from one set of tokens,
so estimated width, speed, safe spacing, spawn rate, and lane count change
together rather than only enlarging the glyphs.

`accessibility.md › Vision` asks for legibility over arbitrary media and more
than one way to perceive state. Danmaku keep a high-opacity white face with a
restrained dark shadow and no block background; they remain hidden from the
accessibility tree, non-hit-testable, and outside the focus chain. The complete
interactive representation remains in the comments/danmaku panel.

Comment text now parses exact official `display_name` tokens into official
session-cached images with a maximum side of 28 pt and proportional scaling.
Unknown, unclosed, overlength, whitespace, punctuation, and system Unicode Emoji
remain unchanged when an image is unavailable. `voiceover.md › Descriptions`
requires useful alternative text and decorative images to be excluded; each
rich comment exposes the complete semantic text and recognized tokens speak as
“微笑表情”/“笑哭表情”, never as a URL or file name. Backspace treats a recognized
token as one editable unit while unknown brackets remain ordinary characters.

`motion.md › Best practices` recommends purposeful, brief, cancellable motion.
All trailing panels enter by horizontal translation only over 0.24 seconds;
there is no page scale, fade, or video resizing. A valid video-focus Left swipe
tracks its horizontal displacement before settling, while vertical-dominant
motion remains reserved for video paging. Reduce Motion shows final positions
immediately. Menu and internal close actions remove the panel directly, revoke
the input gate, and restore the underlying video, action rail, or source panel
focus without waiting for an exit animation.

`focus-and-selection.md › Best practices` requires predictable focus and custom
movement only where the system path is ambiguous. The home and author playback
players now both map video Left to the current author page and Right to the
last-used rail item. Progress Left/Right remains Seek-only, rail Left still
returns to video, and covered content exits directional and accessibility focus
for the lifetime of a panel.

The final visual review found no critical or high design issue. The comment
composer fixture intentionally showed bracketed token labels because its catalog
URLs are nil; production image loading and fallback behavior are separately
covered by parser, scaling, and catalog tests. Physical Siri Remote follow-finger
feel remains the only unautomated interaction check because XCUITest exposes no
touch-surface coordinate drag.

### v0.2.52 Profile subroute focus ownership

**Summary: Good.** Following and follower users now enter the existing
author-only full-screen player as an internal `ProfilePage` subroute. The
visual treatment is intentionally unchanged: the existing author panel enters
with its established glass, typography, grid, loading, empty, and error states.

`focus-and-selection.md > Best practices` requires predictable focus and warns
that changing focus without interaction makes people search for their position.
The Profile page therefore owns one subroute controller with route ID, instance
ID, focus scope, last-focused control, active state, and restoration generation.
Only the current subroute remains in the directional and accessibility trees.
The author panel is a presentation layer inside author playback rather than a
separate route or nested relation surface.

`loading.md > Best practices` favors showing context immediately. Selecting a
relationship user synchronously enters the author player and opens the existing
author-panel loading state. Profile metadata and the first author page load in
parallel; the first playable author work then replaces the loading state,
focuses the current work, and starts playback. A profile failure keeps the
relationship avatar and nickname. Empty or failed works keep the player and
panel visible and move focus to the existing Retry action.

Menu remains predictable in one owner. The first press closes the author panel
and restores the same author-playback video. The second press pops the author
subroute and restores the mounted relation list, including its pager, loaded
users, scroll position, and user-row focus. The third press returns to the
Profile root and restores the originating Following or Followers metric.
Delayed network completions are guarded by the author generation and Profile
route instance, so a popped route cannot reacquire focus.

The final review found no new visual system, no additional top-level route, and
no accessibility target that can remain active beneath the current subroute.

### v0.3.0 Profile hierarchy, adaptive tabs, and playback layering

**Summary: Good.** The updated Profile hierarchy keeps one Works entry, uses
content-sized metrics and tabs, and returns focus to the final visible video or
source control after each layer closes.

`layout.md › Visual hierarchy` calls for related information to be grouped and
for negative space to express boundaries. The top metrics now contain only likes,
following, and followers; the content-library selection directly below contains
the sole Works entry. Tab widths follow their labels plus 24 pt horizontal
padding, with 16 pt separation, so the row reads as adaptive controls rather
than six equal layout slots.

`focus-and-selection.md › Best practices` asks focus to remain predictable when
content appears or disappears. Following and followers open full-height glass
pages with a passive leading return glyph. The glyph does not participate in
remote focus; Menu is the only dismissal action and restores the source metric.
Author panels use a dedicated loading target until the current work can be
scrolled into view, then focus that work and preserve it during later pagination.

`accessibility.md › Vision` requires state to remain legible without color alone,
while `motion.md › Best practices` favors restrained, purposeful feedback.
Library-tab focus uses a complete capsule, shadow, and foreground contrast but no
frame-changing scale, so short and multi-character tabs retain identical
geometry across focus changes. Focus is layered above neighbors and the shelf so
its shadow is not visually occluded.

`playing-video.md › Best practices` favors a custom player only when it preserves
familiar context and avoids mixed audio. Library playback is a root overlay over
the still-mounted Profile page; Menu returns to the source card. When the source
is Profile, the restored recommendation player is created paused at its previous
position, keeping hidden video from producing a transient audio start.

`materials.md › Liquid Glass` and `liquid-glass.md › Review checklist` limit glass
to floating functional surfaces. The relation page continues to use the existing
34 pt continuous glass treatment and adds no second material layer. The passive
return glyph uses the same restrained circular control language without becoming
an action focus target.

The final review found no new critical or high design issue. Persistent
full-screen surfaces remain content-first, and adaptive tabs retain stable focus
and layout geometry at 1920×1080.

### v0.3.1 startup focus recovery

**Summary: Good.** The real-network smoke run found and fixed a focus gap during
the first seconds of playback. The screen now has a stable focus owner before
video, metadata, or controls have finished publishing.

`focus-and-selection.md › Best practices` says predictable focus must survive
content changes and warns against leaving people without a findable focus owner.
The playback surface temporarily owns focus while initial media is loading;
actual controls receive focus only after they become available. Menu therefore
opens the app navigation rather than escaping to the system.

`accessibility.md › Vision` and `feedback.md` support visible loading feedback
with a non-empty state. The stable loading surface is transparent, labeled for
accessibility, and does not add a false control or a second loading prompt.

The guest Profile identity header now maps Down to the selected `作品` tab. This
avoids a geometry-dependent jump to the far-right `稍后再看` tab and keeps focus
inside the content-library control group.

`layout.md › Visual hierarchy` and the existing passive playback affordance now
share one menu glyph on every navigation-capable root. The glyph is a restrained
60×60 pt circular control placed in the leading safe area; it is non-focusable
and non-interactive, so it communicates where Menu lives without competing with
the actual content focus path. A six-surface UI test covers Search, Messages,
Profile, Live, Settings, and About.

The large rounded glass cards on Search, Profile, Live Browser, Messages,
Settings, and About were removed because they competed with the leading
navigation surface and made the page hierarchy read as stacked dialogs. These
pages now keep the 60 pt physical-screen clearance while placing modules
directly over the ambient content layer.

Every non-playback root now has a 32 pt title in the same horizontal band as the
60 pt passive menu glyph. The title begins 36 pt after the glyph and is
vertically centered with it. Section and content titles are 28 pt, and no page
text exceeds the page title. Title subtitles are omitted. The signed-out Profile
login row centers its trailing chevron on the complete identity block.

Messages is a plain page rather than a screen-sized glass card. About removes
the former decorative icon and `DouTV` brand header, leaving the menu-adjacent
`关于` title as the sole page header.

The final non-fixture authenticated journey passed with real Recommendation,
Following, Live Browser, Search, Messages, and Profile data. No page entered an
error or retry state during the 101.24-second run.

`layout.md › Visual guides` treats clipping and offset focus boundaries as
layout failures. Author work cards now size every layer inside one full card
GeometryReader; cover artwork, gradient, text background, badges, clipping, and
the focus stroke therefore share one outer rounded boundary instead of drawing
the stroke around only an inner artwork layer.

The final review found no critical or high issue. Startup loading, guest Profile
navigation, real video playback, sidebar navigation, and the adaptive library
row were visually checked in the current tvOS 27.2 simulator.

### v0.3.2 adjustable danmaku, quality controls, and focus geometry

**Summary: Good.** Danmaku style now scales around a fixed viewing region,
quality controls are reachable without leaving playback, and author-card focus
feedback uses the same geometry as the artwork it surrounds.

`typography.md › Ensuring legibility` supports user-adjustable text while
retaining a readable floor: danmaku size is 22/26/30/34 pt, weight spans
regular through bold, and lane height grows with type size so larger text does
not overlap. The top margin options remain inside the hard upper-third region.
The default is still the established 26 pt semibold, 48 pt lane, and 28 pt
top spacing, so existing viewing behavior is unchanged until a person chooses
otherwise.

`layout.md › Visual hierarchy` calls for related controls to share structure.
The Live quality entry is a single-line horizontal control containing its
symbol, label, and current value; the full choice set remains in the existing
trailing panel. Long videos expose Auto/1080p/720p/540p in `更多`, with Auto as
the default and no jump in playback position when the gear changes.

`focus-and-selection.md › Best practices` asks focus to remain predictable
after an element is removed. Choosing a Live quality closes the panel and
returns focus to the still-visible quality entry. The entry is also the last
focus owner after the stream reconnects, so controls do not disappear into a
temporary nil-focus state.

The author-card outline no longer scales separately from its cover. Artwork,
clip shape, selected stroke, and focus stroke now share one geometry pass, so
the white border fully encloses the card at 1.04 focus scale.

`layout.md › Visual hierarchy` calls for grouping related elements while keeping
distinct actions visually separate. The live-chat composer therefore keeps its
header and input at the established 28 pt module rhythm but reserves 44 pt from
the input shell to adjacent content. This larger gap accounts for the input's
focused halo rather than measuring only the unscaled layout frames.

The final tab and focus pass removed the author page's two-segment container.
`作品` and `相关` now use the same independent text-and-centered-underline
language as Search, with explicit directional routing and no shared capsule.
The `获赞 / 关注 / 粉丝` row also lost its enclosing dark surface; its first
text baseline starts on the same inset as the mode tabs and works grid.
Following and follower counts in the author panel are now static text rather
than focus targets, so ordinary viewers cannot open relationship lists from
that contextual surface.
The pass also added edge gutters anywhere scale, stroke, or glow could meet a
scroll viewport or rounded panel boundary. All custom focus styles now include
a white glow except the intentionally invisible full-screen video surface.
Input shells combine editing with panel focus, so an emoji, suggestion, or
action taking focus immediately clears the old input ring.

The existing QR login already supports Douyin's SMS post-scan verification.
The separate official write-challenge SDK is feasible only as a private-WebKit
sideload experiment; Siri Remote slider interaction and unstable page module
identifiers remain material risks. It is documented rather than silently
approximated.

### v0.3.3 author-panel scrolling and repository cleanup

**Summary: Good.** The author panel now uses its vertical space according to
content priority: profile context is visible on entry, then yields to the work
grid as focus moves deeper. The deep current work remains the primary target
and is centered with complete focus feedback.

`layout.md › Visual hierarchy` supports scrollable sections and progressive
disclosure for media-focused layouts. The cover, identity, statistics, bio,
IP, tabs, and grid now form one scrollable section rather than reserving almost
half of the 1000 pt panel for permanent profile chrome.

`scroll-views.md › Best practices` warns against nested same-orientation scroll
views. The implementation uses one vertical scroll surface; no synchronized
secondary offset is maintained. Native directional focus scrolls lazy rows,
while programmatic current-work restoration scrolls the resolved anchor into
view before assigning focus.

`focus-and-selection.md › Best practices` asks focus movement to remain
predictable. Exiting the first work row upward returns to the selected mode
tab, deeper rows move exactly one row at a time, and opening the panel from a
deep author-playback queue restores focus to the current work rather than the
first item. The focused card and its 1.04 scale, outline, and glow remain at
least 12 pt inside the panel boundary.

The focused tvOS 27.2 UI case passed. The retained screen recording and UI
hierarchy confirm the profile header scrolls above the panel top, the current
work is the single focused item, and the cover no longer occupies fixed space
while browsing a third row. Physical remote feel remains the manual acceptance
item.

The reference iOS app and VLCKit are no longer shipped in the repository. The
remaining native request helpers are owned under `DouTV/NativeSupport/` with
consistent `DouTV*` names, while third-party attribution remains in `NOTICE`.

### v0.3.4 works-only author surface and restrained transitions

**Summary: Good.** The author panel now has one content mode and one stable
focus path. It uses the common trailing-panel width without sacrificing two-row
visibility, and page changes use brief crossfades that preserve video geometry.

`layout.md › Visual hierarchy` supports grouping profile context and works in a
single scroll surface. The 600 pt panel reserves fixed non-scrolling top and
bottom regions, uses 24 pt horizontal scroll-content margins, and adds a 12 pt
focus gutter so scaled cards and their white outline never meet the clip edge.
A short profile shows both complete work rows.

`focus-and-selection.md › Best practices` asks focus to be predictable when
content changes. The first work row now moves Up to Follow, later rows move one
row at a time, and current/last-watched work restoration drives the lazy grid's
bottom anchor before assigning focus. Initial playback focus is re-established
after route activation, restoring the first Up/Down paging response.

`motion.md › Best practices` calls for brief, purposeful motion with an
accessibility alternative. Independent content pages crossfade over 0.22
seconds, playback overlays use opacity only, and Reduce Motion resolves
immediately. No transition wraps or transforms the video layer.

The author avatar now sits 12 pt inside the cover's leading edge; Follow keeps
a 20 pt trailing inset. Work focus uses a restrained 1.025 scale, 3 pt inset
stroke, and 8 pt glow, preventing overlap with neighboring covers.

Final focused checks passed for initial playback paging, works-only metrics,
two-row visibility, current-work restoration, and the 12-work/6-row boundary
path. Comments, Live, Search Menu return, Core scroll policy, focused tvOS
units, and generic Debug/Release builds also passed.

### v0.3.5 author-panel instance ownership

**Summary: Good.** Author panels now behave as independent retained instances.
Closing and reopening one restores its own last focused work and frame, while
returning from secondary author playback leaves the home panel exactly as it
was before the route opened.

`focus-and-selection.md > Best practices` asks focus changes to remain
predictable and to avoid making people search for their previous position.
The panel cache now records the source work before the secondary route covers
the panel and ignores focus churn while covered. A delayed scene-wide reset is
removed; one panel-owned restoration task returns the saved work.

`scroll-views.md > Best practices` says automatic scrolling should move only as
far as necessary to restore context. Reopening a panel first restores its
retained work at the prior position; it recenters only when the retained work
is invalid or playback has advanced to a different item.

Queue, cursor, pagination, retained focus, and “刚刚看过” are now scoped to the
panel that owns them. Secondary selections no longer leak back into the source
panel. Four focused UI cases and the directly affected playback restoration
unit passed. The real-network author journey also passed after switching a
work in the secondary panel, closing/reopening its panel, and returning home.

### v0.3.6 root-page navigation, plain lists, and naming consistency

**Summary: Good.**
Following and followers now read as independent application pages rather than
cards or Profile-owned subviews. The shared `TVFollowListPage` implementation
uses one plain, full-width user row per entry, while the router represents the
surfaces as ordinary `route.following.page` and `route.followers.page` entries
above one persistent `TVRootPage` base at `route.app.root`.

`layout.md › Visual hierarchy` and `lists-and-tables.md › Best practices` favor
one scannable row pattern over card repetition for people, names, and
signatures. The page keeps a physical-screen 60 pt boundary, places the passive
back mark at `(60, 60)`, and begins the 32 pt title at `x = 156`. Focus uses a
leading marker, brightness, and shadow inside the unchanged row width. The
follower Remove action is inline and secondary rather than another capsule card.

`focus-and-selection.md › Best practices` supports preserving the user’s prior
position when content is covered and restored. The source My page remains
mounted while a Following/Followers route is active. Listed-user author playback
is a second root-stack page layer above both `route.app.root` and the list page;
the list page remains mounted with its pager, scroll position, and logical row
focus. Delayed focus work is tied to the page instance and active route
generation, so a stale load cannot focus a page that has already been popped.

`modality.md › Best practices` and `materials.md › Liquid Glass` support the
component split. Full-screen destinations use `Page`; focus-isolated trailing
surfaces use `Panel`; login, editing, account, and continuation tasks use
`Dialog`. `TVPageScaffold` now has no glass-card presentation at all. Only the
sidebar, trailing panels, controls, and task dialogs retain functional glass.

Collections follows the same ownership model. Selecting a collection topic
pushes `route.collection.playback.page.*` above the mounted `route.collections.page` page.
Closing playback restores the source topic; closing the collection page then
restores the Profile Collections entry. The full UI suite verifies that
two-layer return path, the follower-list layers, and the final 60 pt coordinate
checks.

Recommendation cold-start behavior now follows the reference app rather than
treating the previous session as automatically restorable. The snapshot is a
transport hint only: watched IDs are removed, the first unseen item may own the
initial video focus, and an all-watched snapshot falls back to network loading.
This preserves immediate playback without showing the same short again after a
relaunch. The About page accessibility tree also contains one page container
instead of duplicate nested identifiers, so automated focus and frame checks
resolve a single element.

The author panel now attaches `onExitCommand` only when it owns Menu dismissal.
Inside `TVFeedPage`, the feed owns that command, preventing the focused panel
from swallowing the first Menu press. The regression was caught by the full UI
run and the focused author-panel retest now passes.

Final review verdict: no Critical or High design issue remains. Generic tvOS
Debug and Release builds passed; Core, JavaScriptCore, tvOS unit, and all
non-opt-in tvOS UI lanes passed with zero failures. The full UI run executed 81
tests in 1,786.092 seconds with 6 explicit real-network/system-reference skips.
Section 10 was reviewed for the changed route hierarchy, focus ownership, plain
list treatment, trailing-panel behavior, functional-glass scope, and
accessibility-tree isolation.

### v0.4.1 vertical-feed direction and saved relation focus

**Summary: Good.** The interaction correction strengthens familiarity without
changing the established visual system. Up now advances to the next short and
Down returns to the previous short, matching the user-requested upward vertical
feed progression.

`playing-video.md > Best practices` says to support the interactions people
expect regardless of input device. The remote map, Core playback command map,
video focus handler, canonical specification, and UI tests now share that one
direction. Up/Down remain single-step, video focus remains persistent, and
progress, action-rail, Play/Pause, and Menu semantics are unchanged.

`focus-and-selection.md > Best practices` warns against changing focus without
people's interaction. Returning from author playback previously allowed the
system's temporary first-row focus to replace the row saved by the relation
page. The page now locks the selected row before pushing playback, ignores
unexpected restoration focus, re-enters its focus scope once the route is
active, prefers the saved row as default focus, and only releases protection
after the target remains stable.

The focused journey selects the third following or follower row, opens the
author playback route, dismisses its author panel, returns one layer, and
verifies the same row, logical route focus, instance, and frame position. This
preserves context for people and keeps the page-owned focus and scroll state
authoritative.

Focused verification passed: 36 Core tests, 5 UI cases in 106.622 seconds, and
generic tvOS Debug/Release builds with version `0.4.1` and build `63`. The
changed surfaces add no new visual hierarchy, material, typography, or
accessibility target. Physical remote touch-surface feel remains a manual
acceptance item.

### v0.4.2 author-panel view warmup and direct positioning

**Summary: Good.** The author panel's visual system is unchanged. The
optimization moves avoidable construction, decoding, and current-work scrolling
out of the first visible presentation while preserving the 600 pt floating
glass panel, embedded work status, and focus hierarchy.

`loading.md › Best practices` advises completing loading before people become
aware of it. The current author panel now mounts as a real non-interactive
instance outside the screen after the video becomes stable. It prepares its
layout, cache, bounded artwork, and final current-work viewport before the user
opens it. This is view/layout warmup rather than a bitmap replacement, so the
panel retains live `ultraThinMaterial`, focus, accessibility, and video-derived
background behavior.

`scroll-views.md › Best practices` recommends automatic scrolling that brings a
selected item into view without unnecessary extra travel. Deep current work now
uses one final centered anchor instead of a visible tail-to-center sequence.
The entrance waits for that target to exist; its 1.2 s fallback is reserved for
unresolved states rather than normal prefetched content.

`focus-and-selection.md › Best practices` requires predictable focus and enough
spacing for every directional target. A hidden warmup panel is disabled in
addition to being outside the screen and accessibility tree. It therefore
cannot absorb video Up/Down or become the first responder before presentation.
After activation, the same panel instance assigns focus to the current,
retained, loading, or Retry target defined by the existing focus matrix. Menu
dismissal still restores video focus in one layer.

`motion.md › Best practices` favors brief, purposeful motion and an alternative
to motion. The implementation keeps the existing 0.24 s horizontal-only
entrance and Reduce Motion final-position behavior. Horizontal pan translation
is isolated to a panel-motion observable, so follow-finger movement no longer
invalidates the entire playback page on each update.

`liquid-glass.md › Review checklist` and `materials.md › Liquid Glass` continue
to limit material to the floating functional panel. The warmup uses the same
single system `ultraThinMaterial`/smoke treatment and does not stack glass or
replace it with an opaque snapshot. Work badges remain inside the content-card
surface and the duplicate status grid was removed.

`accessibility.md › Vision` and `color.md › Best practices` remain satisfied:
hidden warmup surfaces are removed from accessibility, focus status still uses
scale, stroke, glow, and brightness rather than color alone, and visible type
and target geometry are unchanged. The smaller image decode dimensions are
selected from actual card point sizes and do not change rendered text or
control targets.

The final focused review found no critical or high visual issue:

- Five author-panel UI cases passed together in 121.869 seconds, including
  hidden-prewarm direction isolation, first-open current-work focus, deep
  positioning, changed-current re-warmup, and secondary retained-position
  restoration.
- `AuthorPanelScrollPolicyTests` passed 3/3.
- Generic tvOS Debug and Release builds passed with version `0.4.2` and build
  `64`.
- Section 10 was reviewed for panel geometry, current-work positioning, focus
  isolation, Menu layering, Reduce Motion, Reduce Transparency structure, and
  preserved scroll state. Physical Siri Remote follow-finger smoothness remains
  the manual acceptance item.

### v0.4.3 playback continuity, menu motion, and centered controls

**Summary: Good.** The revision resolves the visible and interaction
regressions without adding a new visual system. The signature remains the
edge-to-edge short-video field with quiet metadata, a lightweight trailing
action rail, and smoked-glass navigation.

`motion.md › Providing feedback` asks feedback motion to be brief, precise, and
faithful to the initiating action. The menu now combines a 0.24-second fade,
36 pt maximum leading travel, and a 1.5% leading-anchored scale instead of
moving the complete panel from offscreen. Removal is a shorter 0.18-second
fade, and Reduce Motion resolves directly. A 30 fps simulator recording showed
intermediate opacity/position frames and the final four-corner glass panel at
40 pt inset.

`layout.md › Visual hierarchy` calls for aligned groups. Both short-video and
live right-side controls now center the complete symbol plus count/label group
inside their fixed target. The live action rail uses a shared 220 pt control
width, while the short-video rail uses its established 160×96 pt target.

`playing-video.md › Best practices` asks custom playback to support the
interactions people expect. Recommendation and Following now retain the active
item, actual time, and play intent across Menu section changes. A directed UI
journey moved to `00:10`, visited Search, returned to Recommendation, and
reopened progress at the same item and time rather than restarting.

`live-viewing-apps.md › Best practices` prioritizes playback while keeping
secondary actions compact. Live Play/Pause is now controlled only by the
physical play/pause input. The screen exposes an unfocusable state capsule, and
Select moves focus to the first available action instead of a playback button.
This preserves a simple rail while keeping the primary transport universally
available on the remote.

Playback-scoped author panels now open on the first available work instead of
automatically scrolling to the active item. In the independent author player,
selecting another work performs one in-place queue change and closes the panel;
the existing route and playback session remain. This removes nested-page
disorientation and keeps the source panel state independent.

Verification passed:

- Core checkpoint and focus suites: 21/21.
- Direct tvOS unit cases: 2/2.
- Final clean affected UI run: 10/10 in 393.644 seconds.
- Post-review channel-ownership guard: 2 direct unit cases plus the menu
  round-trip UI case passed in 39.093 seconds.
- Generic tvOS Debug and Release builds: success. XcodeGen-generated Release
  app: version `0.4.3`, build `65`.
- Visual evidence: feed rail, live controls, author panel, sidebar static
  geometry, and 30 fps menu transition contact sheet, archived in
  `.codex-handoff/VISUAL-NOTES.md`.

The final focused review found no Critical, High, or unresolved Medium issue in
the changed surfaces. Physical Siri Remote feel remains a manual acceptance
item, while simulator timing, focus targets, alignment, and reduced-motion
behavior are covered.

### v0.4.4 recommendation freshness durability

**Summary: Good.** This release does not change the visible design system. It
closes a content-repetition failure in the recommendation data path while
preserving the established full-screen playback hierarchy, persistent chrome,
and single-step remote behavior.

`loading.md › Best practices` favors predictable content instead of making the
same prior item reappear. Watched IDs now have an immediate account-scoped
sidecar while the main history is compacted later. The startup snapshot carries
its own watched set and treats the snapshot current item as watched, removing
the process-termination window in which an old current video could return.

`playing-video.md › Best practices` supports reliable continuation without
surprising content replacement. Recommendation mapping now prefers the official
lossless string ID, and unsafe numeric IDs without a string form are excluded
rather than allowing JavaScript precision loss to collapse or corrupt queue
identity.

Verification passed:

- 13 directly affected Core tests.
- One deterministic JavaScriptCore lossless-ID test.
- One real-network three-page merge test with no duplicate IDs and only
  playable items.
- Three directly affected tvOS unit tests.
- Two focused UI tests in 22.904 seconds for recommendation refresh and
  vertical paging.
- Generic tvOS Debug and Release builds; final app version `0.4.4`, build `66`.

The affected surfaces retain their existing visual language and accessibility
behavior. No new glass, typography, spacing, focus, control, or motion treatment
was introduced. The final focused review found no Critical, High, or unresolved
Medium design issue.

### v0.4.5 pause-on-Select, author-panel pause, refill, and search recovery

**Summary: Good.** The revision aligns transport feedback with the requested
viewing state without changing the visual system. Select now pauses before the
timeline appears, author browsing pauses the underlying video, and returning
from another page restores the same frame paused. Recommendation and search
reliability improve behind the existing content-first hierarchy.

`playing-video.md > Best practices` calls for familiar transport interactions.
The video focus surface now maps Select to a combined pause-and-reveal action:
the current short freezes immediately, the neutral-white timeline becomes
visible, and focus moves to the track. Because transport is paused, the
five-second inactivity timer does not run until Play/Pause resumes playback.
The status row, 8 pt focused track, 14 pt thumb, focus outline, metadata lift,
and single-layer Menu return remain unchanged.

`focus-and-selection.md > Best practices` favors predictable focus and avoids
unexpected state changes. Author panels take focus only after pausing the
covered video, and dismissal restores the same paused frame rather than
starting audio behind newly focused content. Root-section and independent-page
returns likewise restore the same item and actual time but preserve the paused
intent. Play/Pause remains the only path that restarts playback.

`loading.md > Best practices` favors showing context and resolving waits
quickly. Recommendation refill now follows the reference client's
`refresh_index` semantics: a non-empty page can advance even when
`has_more=false`, the queue aims for 12 upcoming works, and the request remains
bounded by page and freshness budgets. Search uses the warm hidden page
security environment directly and has a 24-second whole-operation timeout, so
the UI can no longer remain in an unbounded loading state.

Verification passed:

- Core PlayerState 19/19 and recommendation policy 10/10.
- Real WebKit search returned 14 results in 11.17 seconds.
- Real-network recommendation pages returned `[6, 6, 6]` with no duplicate
  playable IDs.
- Focused tvOS unit and UI tests covered Select pause, paused progress,
  resume-then-auto-hide, vertical paging, author-panel pause and return,
  section return paused, Profile return paused, search result focus, and
  author-player restoration.
- Generic tvOS Debug and Release builds succeeded; the Release app reports
  version `0.4.5` and build `67`.

No Critical, High, or unresolved Medium design issue remains in the changed
surfaces. Glass, color, typography, spacing, motion, focus dimensions, and
accessibility labels are unchanged. Physical Siri Remote feel remains the
manual acceptance item; private WebKit remains the previously documented
sideload-only exception.

### v0.4.6 progress-track Select and single-step seeking

**Summary: Good.** The focused timeline now behaves like a complete transport
control: Select toggles playback while retaining timeline visibility and focus,
while each Left or Right press moves exactly one duration-aware step. The
change fixes an event-ownership defect without altering the content-first
visual hierarchy.

`playing-video.md > Best practices` asks custom playback to support familiar
transport interactions. Select on the focused progress track now shares the
same playback toggle used by a single Play/Pause press. Pausing keeps the
timeline onscreen and cancels auto-hide; resuming restarts the existing
five-second inactivity timer. The persistent author/title/music band and action
rail remain unchanged.

`focus-and-selection.md > Best practices` calls for predictable focus and
consistent interaction. The progress track retains the only playback focus in
both states, and its accessibility hint now names Select before the horizontal
seek and vertical focus rules.

The double-step bug came from two owners executing the same physical arrow
press: the window press recognizer and SwiftUI `onMoveCommand` both called the
seek routine. A 60 ms guard only hid the duplicate under ideal simulator
timing. The window recognizer is now the sole short/hold seek executor;
SwiftUI consumes the focus move without seeking. This preserves immediate
independent repeated presses and continuous accelerated holds.

Verification:

- Core player state passed 19/19.
- Direct tvOS unit coverage passed for timeline visibility across Select
  pause/resume and existing Play/Pause behavior.
- UI coverage passed for resume-then-pause Select, exact one-step short Seek,
  exact two-step repeated input, hold scrubbing, vertical focus isolation, and
  Menu return.
- The final directly affected UI run passed 7/7 in 120.889 seconds.
- Generic tvOS Debug and Release builds passed; the Release app reports
  version `0.4.6` and build `68`.

No Critical, High, or unresolved Medium design issue remains in the changed
surface. Visual tokens, focus geometry, materials, typography, and panel layout
are unchanged. Physical Siri Remote feel remains the final manual acceptance
item; the event-ownership correction removes the code path that could create a
hardware double step.
