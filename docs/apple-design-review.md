# DouTV Apple Design Review

## Context

- **Platform and framework:** tvOS 18+, SwiftUI with focused UIKit press and player bridges.
- **Product:** an unofficial DouDuo client that preserves the default Douyin content and interaction capabilities.
- **Interaction benchmark:** YouTube Shorts on Apple TV. DouDuo supplies content and feature semantics, not the TV interface.
- **Artifact reviewed:** the SwiftUI source and a 1920 x 1080 tvOS simulator capture.
- **Skill limitation:** the installed `apple-design` references omit tvOS-specific HIG sections. The repository's [`tvos-design-spec.md`](tvos-design-spec.md) therefore remains authoritative for tvOS dimensions and remote behavior.

## Summary

The interface is content-first and now has a coherent two-state remote model: video focus pages and seeks, while button focus only navigates controls. The review found no remaining critical accessibility issue after removing invisible focus targets and isolating live playback. Several larger type styles and hit areas were raised to TV viewing distances. The design's signature is the portrait video floating in a color-derived ambient field, with a quiet action rail and no permanent comment overlay.

## Improvements applied

### High: text was below the 10-foot reading floor

Several utility labels were 13-22 pt, including action counts, comment metadata, search hints, and progress labels. `accessibility.md > Vision` calls for legible type and sufficient contrast, while the canonical tvOS contract requires 25 pt secondary labels and 29 pt body text.

**Applied:** introduced shared 25/29/48 pt tvOS tokens and raised feed actions, comments, search, login, playback settings, live cards, and input labels to those tiers. SF system type now carries controls and utility copy instead of a second rounded display voice.

### High: focus geometry could escape to the system sidebar

On a full-screen video surface, an upward move could select the TabView sidebar before the previous-video command. `focus-and-selection.md > Best practices` says tvOS reliance on directional focus makes every on-screen target important and recommends predictable system focus.

**Applied:** the feed adds a visible 250 pt video-position affordance at the top of the content focus section. It absorbs the geometric upward path, displays the current feed position, and immediately returns focus to the video after one-item paging. Live playback now presents in its own full-screen surface, so Up opens the content footer without exposing the underlying sidebar.

### High: right-rail targets were visually compact

The action rail used approximately 71 x 99 pt focus targets. `accessibility.md > Mobility` emphasizes sufficiently sized controls and spacing, and the canonical tvOS spec recommends 250 x 150 pt for important focus targets.

**Applied:** the media action rail uses compact 180 x 112 pt targets with 10 pt separation and a 180 pt rail width. This stays well above the general Apple control minimum while preventing the controls from overpowering full-screen video.

Source videos can contain their own white caption cards or embedded phone UI. The action rail therefore sits on a dedicated dark control scrim with a subtle border, so app-owned controls never visually merge with arbitrary content layers.

### High: metadata and actions spread across the full video width

`layout.md > Visual hierarchy` asks related information to be grouped, and `playing-video.md > Best practices` says supplemental information should not obscure media. A full-width overlay made the title block and actions look disconnected on landscape videos, while a narrow title column forced crowded line wrapping.

**Applied:** metadata uses up to 640 pt with explicit line spacing and a directional scrim. The action rail is anchored to the 60 pt trailing safe margin, and the progress line spans the full screen with the same 60 pt leading/trailing inset.

Search has moved to top-level sidebar navigation, and the former vague “More” entry is now “Settings” inside Profile. The video action rail contains only Like, Collect, and Comment.

The active playback composition now follows the Douyin web page: a bottom information band, an unframed lightweight vertical interaction rail at the trailing edge, and a bottom transport/progress strip. The transparent full-screen focus surface uses `.focusEffectDisabled()` so the system focus effect cannot appear as a large white rounded rectangle over a portrait video. Landscape media uses aspect-fill for edge-to-edge presentation; portrait media keeps its aspect ratio with an ambient background.

### High: playback needed an immersive, full-screen context

Measured against the canonical tvOS contract and `playing-video.md > Best practices`, playback should feel like media rather than a page embedded in navigation.

**Applied:** the compact TabView chrome is hidden during playback, live playback uses an isolated full-screen surface, and only floating focus controls appear above the media. The feed remains edge-to-edge with the ambient/softened background required for portrait content.

### Medium: text input underused low-effort paths

`entering-data.md > Best practices` recommends offering choices and minimizing typing. The comment panel only exposed the full keyboard path.

**Applied:** comments now surface three quick reactions before the full composer, identify the shadow input trigger as supporting system dictation, and retain QR login plus the complete native tvOS keyboard flow.

### Medium: Liquid Glass discipline

`liquid-glass.md > Review checklist` limits glass to the floating functional layer. The video, metadata, and cards remain standard content surfaces; material is restricted to controls and side panels. No manual `glassEffect` is used.

## Craft notes

- **Signature:** the video position pill is a quiet navigational anchor and doubles as the geometric guard that prevents sidebar focus escape.
- **Color:** LIVE red remains exclusive to live status. The pink accent is reserved for likes and selected emphasis.
- **Restraint:** persistent information is kept to author/title, action counts, and one feed-position affordance. Comments and chat live in side panels.
- **Trade-off:** the canonical spec requires controls to auto-hide after five seconds. Because timed disappearance can disadvantage slower interaction, the video remains a large stable focus target and Play/Pause always restores playback control semantics.

## What works

- Content remains full-screen and visually dominant.
- Direction semantics are separated with an explicit video state and button state.
- Current live channel is marked, and the footer preserves playback while switching.
- Loading, buffering, playback failure, and retry states provide feedback in context.
- Side panels do not resize or pause the video in the comment flow, and compact live chat remains separate from the player image.

## Platform notes

tvOS-specific focus, Menu, page-up/down, and remote mappings are verified by `XCUIRemote` tests. The `apple-design` skill's reference library omits those platform sections, so future reviews must combine its accessibility, typography, color, input, live-video, and Liquid Glass guidance with [`tvos-design-spec.md`](tvos-design-spec.md).
