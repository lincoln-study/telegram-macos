import XCTest
@testable import TelegramCore
@testable import TelegramEngineBackend

final class StoryViewersTests: XCTestCase {
    func testViewersAreStillOnTheirWayWhileAPageIsMissingAndNoneIsShown() {
        func waits(shown: Int, more: Bool, forTheSearch: Bool = false) -> Bool {
            let state = EngineStoryViewListContext.State(totalCount: 3, totalReactedCount: 0, items: [], loadMoreToken: more ? .init(value: "next") : nil)
            return LoomAppDataAccountBackend.StoryAudience.isPending(state, shown: shown, search: forTheSearch)
        }
        XCTAssertTrue(waits(shown: 0, more: true))
        XCTAssertFalse(waits(shown: 0, more: false))
        XCTAssertFalse(waits(shown: 2, more: true))
        XCTAssertTrue(waits(shown: 2, more: false, forTheSearch: true))
    }
}
