public enum TVAuthorPanelScrollDestination: Equatable, Sendable {
    case header
    case work(String)
}

public enum TVAuthorPanelScrollPolicy {
    public static func destination(
        currentWorkID: String?,
        workIDs: [String],
        topRowWorkCount: Int = 2
    ) -> TVAuthorPanelScrollDestination? {
        guard
            let currentWorkID,
            let index = workIDs.firstIndex(of: currentWorkID)
        else {
            return nil
        }
        return index < max(1, topRowWorkCount)
            ? .header
            : .work(currentWorkID)
    }
}
