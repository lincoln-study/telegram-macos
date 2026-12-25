import ChatModeTypes
import Foundation
import InputDataUI
import InputTextView
import LoomCore
import LoomUI
import TelegramCore
import XCTest
@testable import ChatUI

extension ChatHistoryMediaModeTests {
    func testTheHistoryStaysClearOfAFieldThatANewWidthMakesTaller() throws {
        let shared = try sharedCardAccount()
        let context = LoomMediaTestContext(account: shared.account, accountManager: shared.accountManager)
        let wide = CGSize(width: 900, height: 420)
        let window = UITestBootstrap.window(size: wide, deferred: false)
        context.playbackWindow = window
        defer { window.close() }
        let interaction = ChatInteraction(chatLocation: .peer(context.peerId), context: context, mode: .history)
        let chat = ChatControllerView(frame: CGRect(origin: .zero, size: wide), chatInteraction: interaction)
        window.mount(chat.view)
        window.showChanges()
        chat.inputView.textView.inputView.insertText("We meet at the old boat house by the lake on Friday evening, bring the map with you", replacementRange: NSRange(location: NSNotFound, length: 0))
        func inset(at size: CGSize) -> CGFloat {
            chat.view.frame.size = size
            chat.view.needsLayout = true
            window.showChanges()
            return interaction.bottomInset.with { $0 }
        }
        func insetAfterAKey() -> CGFloat {
            chat.inputView.inputDidUpdateLayout(animated: false)
            return interaction.bottomInset.with { $0 }
        }
        let line = inset(at: wide)
        XCTAssertEqual(line, insetAfterAKey())
        let lines = inset(at: CGSize(width: 420, height: 420))
        XCTAssertGreaterThan(lines, line)
        XCTAssertEqual(lines, insetAfterAKey())
        XCTAssertEqual(inset(at: wide), line)
    }
}
