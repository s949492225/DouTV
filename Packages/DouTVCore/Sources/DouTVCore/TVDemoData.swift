import Foundation

public enum TVDemoData {
    public static let items: [FeedItem] = [
        demo(
            id: "demo-city",
            title: "在城市的夜色里慢下来，看看晚风经过的地方。",
            author: "城市漫游",
            vertical: true,
            likes: 128_400
        ),
        demo(
            id: "demo-coast",
            title: "沿着海岸线开一整天，每一帧都值得停下来。",
            author: "山海之间",
            vertical: false,
            likes: 86_200
        ),
        demo(
            id: "demo-food",
            title: "深夜食堂：一碗热气腾腾的番茄牛腩面。",
            author: "厨房日记",
            vertical: true,
            likes: 32_600
        ),
        demo(
            id: "demo-studio",
            title: "用最简单的节奏，记录今天的工作室。",
            author: "日常留声",
            vertical: false,
            likes: 12_900
        )
    ]

    private static func demo(
        id: String,
        title: String,
        author: String,
        vertical: Bool,
        likes: Int
    ) -> FeedItem {
        FeedItem(
            id: id,
            desc: title,
            width: vertical ? 1_080 : 1_920,
            height: vertical ? 1_920 : 1_080,
            duration: 72,
            play: "https://example.invalid/doutv/\(id).mp4",
            author: FeedAuthor(name: author),
            stats: FeedStats(digg: likes, comment: 1_240, collect: 8_600, share: 920),
            music: "DouTV · 原声"
        )
    }
}
