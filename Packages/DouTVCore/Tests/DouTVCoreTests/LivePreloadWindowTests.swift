import Testing
@testable import DouTVCore

struct LivePreloadWindowTests {
    @Test
    func onlyTheForwardNeighbourIsPrepared() {
        let rooms = ["first", "next", "later"]

        #expect(
            LivePreloadWindow.nextRoomIndex(
                currentID: "first",
                roomIDs: rooms
            ) == 1
        )
        #expect(
            LivePreloadWindow.nextRoomIndex(
                currentID: "next",
                roomIDs: rooms
            ) == 2
        )
        #expect(
            LivePreloadWindow.nextRoomIndex(
                currentID: "later",
                roomIDs: rooms
            ) == nil
        )
    }
}
