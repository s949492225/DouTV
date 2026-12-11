import DouTVCore
import SwiftUI

struct TVFeedDanmakuPlacement: Identifiable, Sendable {
    let id: String
    let text: String
    let lane: Int
    let start: Double
    let width: CGFloat
    let speed: CGFloat
    let duration: Double
}

private struct TVFeedDanmakuClock {
    private var anchorTime: Double = 0
    private var anchorDate = Date()
    private(set) var playing = false
    private(set) var rate: Double = 1

    func time(at date: Date) -> Double {
        guard playing else { return anchorTime }
        return anchorTime + date.timeIntervalSince(anchorDate) * rate
    }

    mutating func sync(
        time: Double,
        playing: Bool,
        rate: Double
    ) {
        anchorTime = max(0, time)
        anchorDate = Date()
        self.playing = playing
        self.rate = max(0.1, rate)
    }
}

enum TVFeedDanmakuLayout {
    static let laneHeight: CGFloat = 48
    static let fontSize: CGFloat = 26
    static let gap: CGFloat = 34
    static let topSpacing: CGFloat = 28
    static let maxDelay: Double = 2.5

    static func make(
        items: [DouyinDanmakuItem],
        density: FeedDanmakuDensity,
        size: CGSize,
        topInset: CGFloat
    ) -> [TVFeedDanmakuPlacement] {
        guard size.width > 0, size.height > 0 else { return [] }
        let bounds = region(height: size.height, topInset: topInset)
        let regionTop = bounds.top
        let regionBottom = bounds.bottom
        guard regionBottom > regionTop else { return [] }
        let laneCount = min(
            density.maxLanes,
            max(0, Int((regionBottom - regionTop) / laneHeight))
        )
        guard laneCount > 0 else { return [] }

        var freeAt = Array(
            repeating: -Double.infinity,
            count: laneCount
        )
        var lastOnLane = Array<TVFeedDanmakuPlacement?>(
            repeating: nil,
            count: laneCount
        )
        var seenIDs = Set<String>()
        var lastShownText: [String: Double] = [:]
        var recentStarts: [Double] = []
        var placements: [TVFeedDanmakuPlacement] = []

        for item in items.sorted(by: {
            $0.offset == $1.offset
                ? $0.id < $1.id
                : $0.offset < $1.offset
        }) {
            guard
                item.offset.isFinite,
                item.offset >= 0,
                !item.id.isEmpty,
                seenIDs.insert(item.id).inserted
            else {
                continue
            }
            let normalized = normalize(item.text)
            guard !normalized.isEmpty else { continue }
            if let previous = lastShownText[normalized],
               item.offset - previous < 10 {
                continue
            }

            recentStarts.removeAll {
                item.offset - $0 > 1
            }
            let rateLimitedStart: Double
            if recentStarts.count >= density.maxPerSecond {
                rateLimitedStart = max(
                    item.offset,
                    (recentStarts.last ?? item.offset)
                        + 1 / Double(density.maxPerSecond)
                )
            } else {
                rateLimitedStart = item.offset
            }

            let width = estimatedWidth(item.text)
            let travel = travelSeconds(width: width, screen: size.width)
            let speed = (size.width + width) / CGFloat(travel)
            var lane = 0
            var start = Double.infinity
            for candidateLane in 0..<laneCount {
                let candidate = max(
                    rateLimitedStart,
                    freeAt[candidateLane]
                )
                if candidate < start,
                   laneAvailable(
                       candidateLane,
                       at: candidate,
                       width: width,
                       speed: speed,
                       screen: size.width,
                       lastOnLane: lastOnLane
                   ) {
                    start = candidate
                    lane = candidateLane
                }
            }
            guard start.isFinite, start - item.offset <= maxDelay else {
                continue
            }

            freeAt[lane] = start + Double((width + gap) / speed)
            recentStarts.append(start)
            lastShownText[normalized] = item.offset
            let placement = TVFeedDanmakuPlacement(
                id: item.id,
                text: item.text,
                lane: lane,
                start: start,
                width: width,
                speed: speed,
                duration: travel
            )
            lastOnLane[lane] = placement
            placements.append(placement)
        }
        return placements
    }

    static func region(
        height: CGFloat,
        topInset: CGFloat
    ) -> (top: CGFloat, bottom: CGFloat) {
        (
            top: max(0, topInset + topSpacing),
            bottom: max(0, height / 3)
        )
    }

    static func travelSeconds(width: CGFloat, screen: CGFloat) -> Double {
        let ratio = Double(
            max(0, min(1, width / max(screen * 0.6, 1)))
        )
        return 8.5 - 2.5 * ratio
    }

    private static func laneAvailable(
        _ lane: Int,
        at start: Double,
        width: CGFloat,
        speed: CGFloat,
        screen: CGFloat,
        lastOnLane: [TVFeedDanmakuPlacement?]
    ) -> Bool {
        guard let previous = lastOnLane[lane] else { return true }
        let previousX = screen
            - CGFloat(start - previous.start) * previous.speed
        let tail = previousX + previous.width
        guard tail + gap <= screen else { return false }
        guard speed > previous.speed else { return true }
        let previousExit = Double((previousX + previous.width) / previous.speed)
        let catchUp = Double(
            (screen - tail - gap) / (speed - previous.speed)
        )
        return catchUp >= previousExit
    }

    private static func normalize(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "zh_CN")
        )
        .split(whereSeparator: \.isWhitespace)
        .joined()
    }

    private static func estimatedWidth(_ text: String) -> CGFloat {
        text.unicodeScalars.reduce(CGFloat(8)) { width, scalar in
            width + (scalar.value < 0x2E80 ? 15 : 28)
        }
    }
}

struct TVDanmakuOverlay: View {
    let items: [DouyinDanmakuItem]
    @ObservedObject var playback: PlaybackController
    let density: FeedDanmakuDensity
    let playbackRate: Double
    let topInset: CGFloat

    @State private var clock = TVFeedDanmakuClock()
    @State private var placements: [TVFeedDanmakuPlacement] = []

    var body: some View {
        GeometryReader { proxy in
            TimelineView(
                .animation(
                    minimumInterval: 1 / 30,
                    paused: !playback.isPlaying
                )
            ) { timeline in
                let now = clock.time(at: timeline.date)
                let screen = proxy.size.width
                ZStack(alignment: .topLeading) {
                    ForEach(
                        placements.filter {
                            now >= $0.start
                                && now <= $0.start + $0.duration
                        }
                    ) { placement in
                        let elapsed = now - placement.start
                        Text(placement.text)
                            .font(
                                .system(
                                    size: TVFeedDanmakuLayout.fontSize,
                                    weight: .semibold
                                )
                            )
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(Color.white.opacity(0.95))
                            .shadow(
                                color: .black.opacity(0.72),
                                radius: 2,
                                x: 0,
                                y: 1
                            )
                            .position(
                                x: max(screen, 0)
                                    + placement.width / 2
                                    - CGFloat(elapsed) * placement.speed,
                                y: regionTop(
                                    height: proxy.size.height
                                )
                                    + CGFloat(placement.lane)
                                        * TVFeedDanmakuLayout.laneHeight
                                    + TVFeedDanmakuLayout.laneHeight / 2
                            )
                    }
                }
                .frame(
                    width: proxy.size.width,
                    height: proxy.size.height,
                    alignment: .topLeading
                )
            }
            .onAppear {
                rebuildLayout(size: proxy.size)
            }
            .onChange(of: items) { _, _ in
                rebuildLayout(size: proxy.size)
            }
            .onChange(of: density) { _, _ in
                rebuildLayout(size: proxy.size)
            }
            .onChange(of: proxy.size) { _, size in
                rebuildLayout(size: size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            syncClock()
        }
        .onChange(of: playback.currentTime) { _, _ in
            syncClock()
        }
        .onChange(of: playback.isPlaying) { _, _ in
            syncClock()
        }
        .onChange(of: playbackRate) { _, _ in
            syncClock()
        }
    }

    private func regionTop(height: CGFloat) -> CGFloat {
        min(
            max(0, topInset + TVFeedDanmakuLayout.topSpacing),
            height / 3
        )
    }

    private func rebuildLayout(size: CGSize) {
        placements = TVFeedDanmakuLayout.make(
            items: items,
            density: density,
            size: size,
            topInset: topInset
        )
    }

    private func syncClock() {
        clock.sync(
            time: playback.currentTime,
            playing: playback.isPlaying,
            rate: playbackRate
        )
    }
}
