import InputDataUI
import XCTest
import FoundationUtils; import Colors
import ColorPalette
import LoomCore
import TelegramTheme
@testable import LoomUI
@testable import ChatListUI

final class ChatListSearchFieldTests: XCTestCase {
    private lazy var field = ChatListSearchField(frame: CGRect(x: 0, y: 0, width: 280, height: 30))
    override func setUp() { super.setUp(); TestTheme.scaledOnce }

    func testTheHeaderSlotIsTheLoomDrawnFieldAroundTheNativeEditor() {
        let field = ChatListSearchField(frame: CGRect(x: 10, y: 0, width: 280, height: 30))
        #if canImport(AppKit)
        XCTAssertNil(field.loom.host)
        #endif
        XCTAssertEqual(field.searchView.frame, CGRect(x: 10, y: 0, width: 280, height: 30))
        field.searchView.frame = CGRect(x: 10, y: 0, width: 300, height: 30)
        XCTAssertEqual(field.searchView.frame, CGRect(x: 10, y: 0, width: 300, height: 30))
    }

    func testEmbeddingTheFieldPreservesTheQueryAndRestoresTheStyle() throws {
        let view = field.loom
        let background = view.style.background
        field.setString("hello")
        field.embeddedInPill = true
        XCTAssertTrue(view.isLeftOriented)
        XCTAssertEqual(view.style.background.alpha, 0)
        field.embeddedInPill = false
        XCTAssertFalse(view.isLeftOriented)
        XCTAssertEqual(view.style.background, background)
        XCTAssertEqual(field.query, "hello")
    }

    func testTheFieldReportsQueryAndFocusThroughLoom() {
        field.setString("hello")
        XCTAssertEqual(field.query, "hello")
        XCTAssertFalse(field.isEmpty)
        field.change(state: .Focus, false)
        XCTAssertEqual(field.state, .Focus)
        field.cancelSearch()
        XCTAssertEqual(field.query, "")
        field.cancel(false)
        XCTAssertEqual(field.state, .None)
    }

    func testTheBoxPlacementReachesTheChromeDocument() {
        for placement in [3.0, 1] {
            field.place(placement)
            XCTAssertEqual(field.searchView.runtime.value(of: "placement"), .double(placement))
        }
    }

    func testASkinWaitsWithItsPageUntilTheCaretHasLeft() {
        var page = field.searchView.runtime.document
        page.nodes.append(Node(kind: .spacer))
        LoomScreenResolver.activeSkin = { .init(prelude: nil, source: URL(fileURLWithPath: "/skin"), isLocked: { _ in false }, replacement: { _ in page }, failed: { _ in false }) }
        defer { LoomScreenResolver.activeSkin = nil }
        for state in [SearchFieldState.Focus, .None] {
            field.change(state: state, false)
            field.attach(LoomUIEnvironment(overrides: nil) { LoomUIContext(theme: .light, localize: { $0 }) })
            XCTAssertEqual(field.searchView.runtime.document == page, state == .None)
        }
    }
}
