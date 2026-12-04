import Foundation

public enum FeedFormatting {
    public static func compactCount(_ value: Int) -> String {
        let value = max(0, value)
        switch value {
        case 0..<10_000:
            return String(value)
        case 10_000..<100_000_000:
            return compact(Double(value) / 10_000, suffix: "万")
        default:
            return compact(Double(value) / 100_000_000, suffix: "亿")
        }
    }

    public static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let whole = Int(seconds.rounded(.down))
        if whole >= 3_600 {
            return String(format: "%d:%02d:%02d", whole / 3_600, (whole % 3_600) / 60, whole % 60)
        }
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    private static func compact(_ value: Double, suffix: String) -> String {
        if value >= 100 || value.rounded() == value {
            return String(format: "%.0f%@", value, suffix)
        }
        return String(format: "%.1f%@", value, suffix)
    }
}
