@testable import EntertainmentUI
import TelegramHelpers
import XCTest

final class EmojiCategoriesTests: XCTestCase {
    func testThePickerShowsTheCategoriesOfTheSharedStore() {
        let read = expectation(description: "categories")
        DispatchQueue.global().async {
            let shown = emojiesInstance
            XCTAssertEqual((1...8).map { shown[$0] ?? [] }, EmojiPanelStore.shared.panel().categories)
            XCTAssertEqual(shown.count, EmojiCategory.allCases.count)
            read.fulfill()
        }
        wait(for: [read], timeout: 60)
    }
}
