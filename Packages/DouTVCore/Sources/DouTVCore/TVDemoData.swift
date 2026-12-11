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
            cover: networkImageURL(
                "\(id)-profile-cover",
                width: 1_280,
                height: 256
            ),
            author: fixtureAuthor(id: id, name: author),
            stats: FeedStats(digg: likes, comment: 1_240, collect: 8_600, share: 920),
            music: "DouTV · 原声",
            gears: [
                FeedVideoGear(
                    resolution: 1_080,
                    url: "https://example.invalid/doutv/\(id)-1080.mp4"
                ),
                FeedVideoGear(
                    resolution: 720,
                    url: "https://example.invalid/doutv/\(id)-720.mp4"
                ),
                FeedVideoGear(
                    resolution: 540,
                    url: "https://example.invalid/doutv/\(id)-540.mp4"
                )
            ]
        )
    }

    private static func fixtureAuthor(id: String, name: String) -> FeedAuthor {
        FeedAuthor(
            name: name,
            avatar: networkImageURL("\(id)-avatar"),
            douyinID: "doutv_\(id)",
            signature: "记录城市、海岸与日常光影。",
            cover: networkImageURL(
                "\(id)-cover",
                width: 1_125,
                height: 633
            ),
            followers: 186_000,
            following: 128,
            likes: 1_280_000,
            works: 6,
            ip: "上海"
        )
    }

    private static func networkImageURL(
        _ name: String,
        width: Int = 640,
        height: Int = 960
    ) -> String {
        "https://picsum.photos/seed/doutv-\(name)/\(width)/\(height)"
    }
}
