import LoomUI
import PlatformServices
import XCTest
@testable import ChatHeaderPanels

final class ChatSearchViewTests: XCTestCase {
    func testCancelCommandClearsTheQuery() {
        let search = ChatSearchView(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
        var closed = false; search.onClose = { closed = true }
        search.change(state: .Focus, false)
        search.setString("query")
        XCTAssertEqual(search.query, "query")
        XCTAssertEqual(search.field.onEditCommand?(.cancel), true)
        XCTAssertEqual(search.query, "")
        XCTAssertTrue(search.state == .Focus && !closed)
        XCTAssertTrue(search.field.onEditCommand?(.cancel) == true && closed)
    }

    func testSubmitCommandStaysWithTheField() {
        let search = ChatSearchView(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
        search.setString("query")
        XCTAssertEqual(search.field.onEditCommand?(.submit), false)
        XCTAssertEqual(search.query, "query")
    }

    func testSearchIsNotRetainedByItsField() {
        weak var released: ChatSearchView?
        autoreleasepool {
            let search = ChatSearchView(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
            search.setString("query")
            released = search
        }
        XCTAssertNil(released)
    }
}
