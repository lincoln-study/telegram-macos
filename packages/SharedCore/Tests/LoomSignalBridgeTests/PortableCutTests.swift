import Foundation
import LoomUI
import PlatformServices
@testable import LoomSignalBridge
import XCTest

final class PortableCutTests: XCTestCase {
    private final class Field: PlatformTextEditorHost {
        var copiesItself = true
        var copied: [NSAttributedString] = []
        weak var editor: PlatformTextEditor?

        func copySelection(native: () -> Void) {
            guard copiesItself, let editor else { return native() }
            copied.append(editor.attributedString().attributedSubstring(from: editor.selectedRange()))
        }
    }

    private let field = Field()
    private var plain: [String] = []
    private var editor: PlatformTextEditor!
    private let previous = LoomTypesetEditor.copiesText

    override func setUp() {
        super.setUp()
        editor = PortableTextEditors().makeEditor(size: CGSize(width: 300, height: 80), attributes: [:], rules: field)
        editor.host = field
        field.editor = editor
        LoomTypesetEditor.copiesText = { [weak self] in self?.plain.append($0); return true }
        editor.insertText("bold words", replacementRange: NSRange(location: 0, length: 0))
        editor.setSelectedRange(NSRange(location: 0, length: 4))
    }

    override func tearDown() {
        LoomTypesetEditor.copiesText = previous
        super.tearDown()
    }

    private func perform(_ command: String) {
        _ = (editor.surface as? LoomView)?.documentTextInput?.performCommand(command)
    }

    func testACutIsCopiedByTheField() {
        editor.layout.text.addAttribute(.init("mark"), value: "bold", range: editor.selectedRange())
        let selected = editor.attributedString().attributedSubstring(from: editor.selectedRange())
        perform("cut:")
        XCTAssertEqual(field.copied, [selected])
        XCTAssertEqual(selected.attribute(.init("mark"), at: 0, effectiveRange: nil) as? String, "bold")
        XCTAssertEqual(plain, [])
        XCTAssertEqual(editor.string, " words")
        perform("undo:")
        XCTAssertEqual(editor.string, "bold words")
    }

    func testACutThatTheFieldDoesNotTakeIsPlainText() {
        field.copiesItself = false
        perform("cut:")
        XCTAssertEqual(plain, ["bold"])
        XCTAssertEqual(editor.string, " words")
    }

    func testACutThatNobodyCopiesKeepsTheText() {
        field.copiesItself = false
        LoomTypesetEditor.copiesText = { _ in false }
        perform("cut:")
        XCTAssertEqual(editor.string, "bold words")
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: 4))
    }

    func testACopyGoesToOnePlace() {
        perform("copy:")
        XCTAssertEqual(field.copied.map(\.string), ["bold"])
        XCTAssertEqual(plain, [])
        field.copiesItself = false
        perform("copy:")
        XCTAssertEqual(field.copied.map(\.string), ["bold"])
        XCTAssertEqual(plain, ["bold"])
        XCTAssertEqual(editor.string, "bold words")
    }

    func testACutWithNothingSelectedChangesNothing() {
        editor.setSelectedRange(NSRange(location: 4, length: 0))
        perform("cut:")
        XCTAssertEqual(field.copied, [])
        XCTAssertEqual(plain, [])
        XCTAssertEqual(editor.string, "bold words")
    }
}
