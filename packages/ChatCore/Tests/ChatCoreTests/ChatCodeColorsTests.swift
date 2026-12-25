import ChatCore
import ChatHistoryModel
import ColorPalette
import Colors
import InstantPageRendering
import LoomCore
import LoomUI
import PlatformServices
import Postbox
import TelegramCore
import TelegramTheme
import ThemeSettings
import XCTest

final class ChatCodeColorsTests: XCTestCase {
    private static let keyword = Data([0, 0, 0, 0, 3, 0, 0, 0, 25, 0, 0, 0])
    private let text = "Look:\nlet value = 1", code = NSRange(location: 6, length: 13)
    private let id = MessageId(peerId: PeerId(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(820)), namespace: Namespaces.Message.Cloud, id: 1)
    private let helpers = HeadlessIsolatedHelpers()
    private var previousPlatform: PlatformServicing?

    override class func setUp() {
        super.setUp()
        let image = LoomImage(size: CGSize(width: 16, height: 16))
        TelegramThemeHooks.install(.init(image: { _ in image }, icons: { generateIcons(from: $0, bubbled: $1) }, setDefaultTheme: { _ in }, liteMode: { .standart }, darkAppearance: { theme }))
        telegramUpdateTheme(generateTheme(palette: dayClassicPalette, cloudTheme: nil, bubbled: false, fontSize: 13, wallpaper: ThemeWallpaper(), liquidGlass: false), window: nil, animated: false)
    }

    override func setUp() {
        super.setUp()
        previousPlatform = Platform.current
        helpers.handle("CodeHighlightService") { _, reply in reply(.reply(Self.keyword)) }
        Platform.install(Platform.headless(isolatedHelpers: helpers))
    }

    override func tearDown() {
        previousPlatform.map(Platform.install)
        super.tearDown()
    }

    private func style(_ incoming: Bool = true) -> SyntaxterTheme { ChatCodeColors.style(theme, bubbled: true, isIncoming: incoming, textColor: theme.colors.text, fontSize: 13) }

    func testAMessageAsksForItsCodeOnceAndPaintsTheAnswer() throws {
        var asked: [CodeSyntaxKey] = [], answer: CodeSyntax.Highlight?
        let answered = expectation(description: "answered")
        XCTAssertTrue(ChatCodeColors.spans(in: text, range: code, language: "Swift", style: style(), messageId: id) { key, style in
            asked.append(key)
            CodeSyntax.syntax(code: key.code, language: key.language, theme: style) { answer = $0; answered.fulfill() }
        }.isEmpty)
        wait(for: [answered], timeout: 10)
        XCTAssertEqual(asked.map(\.code), ["let value = 1"])
        XCTAssertEqual(asked.first?.language, "swift")
        let loaded = try [XCTUnwrap(asked.first): CodeSyntaxResult(highlight: answer)]
        let spans = ChatCodeColors.spans(in: text, range: code, language: "Swift", style: style(), messageId: id, loaded: loaded)
        XCTAssertEqual(spans.map(\.range), [NSRange(location: 6, length: 3)])
        XCTAssertEqual(spans.first?.color, ChatCodeColors.palette(theme, bubbled: true, isIncoming: true)["keyword"])
        XCTAssertNotEqual(spans.first?.color, theme.colors.text)
    }

    func testATextWithoutAMessageIsPaintedOnceTheHelperHasAnswered() {
        func spans() -> [(range: NSRange, color: PlatformColor)] { ChatCodeColors.spans(in: text, range: code, language: "python", style: style()) }
        let answered = expectation(forNotification: instantPageCodeHighlightDidUpdate, object: nil)
        XCTAssertTrue(spans().isEmpty)
        wait(for: [answered], timeout: 10)
        XCTAssertEqual(spans().map(\.range), [NSRange(location: 6, length: 3)])
    }

    func testTextThatIsNoCodeOfAKnownLanguageStaysAsItIs() {
        let long = String(repeating: "x", count: 64 * 1024 + 1)
        let cases: [(String, NSRange, String?)] = [(text, code, nil), (text, code, "../../swift"), (text, NSRange(location: 6, length: 0), "swift"), (text, NSRange(location: 6, length: 14), "swift"),
                                                   (text, NSRange(location: 20, length: 1), "swift"), (long, NSRange(location: 0, length: 64 * 1024 + 1), "swift")]
        for (text, range, language) in cases {
            XCTAssertTrue(ChatCodeColors.spans(in: text, range: range, language: language, style: style(), messageId: id) { _, _ in XCTFail("asked for \(range) \(language ?? "")") }.isEmpty)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        XCTAssertEqual(helpers.receivedPayloads(of: "CodeHighlightService"), [])
    }
}
