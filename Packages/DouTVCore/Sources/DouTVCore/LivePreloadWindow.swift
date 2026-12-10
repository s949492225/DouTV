import Foundation

public enum LivePreloadWindow {
    public static func nextRoomIndex(
        currentID: String?,
        roomIDs: [String]
    ) -> Int? {
        guard
            let currentID,
            let currentIndex = roomIDs.firstIndex(of: currentID),
            roomIDs.indices.contains(currentIndex + 1)
        else {
            return nil
        }
        return currentIndex + 1
    }
}
