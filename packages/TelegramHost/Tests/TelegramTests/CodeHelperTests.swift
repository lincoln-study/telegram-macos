import Foundation
import InstantPageRendering
import IsolatedProcess
import LoomCore
import PlatformServices
import XCTest

final class CodeHelperTests: XCTestCase {
    private var previousPlatform: PlatformServicing?

    override func setUp() {
        super.setUp()
        previousPlatform = Platform.current
        Platform.install(Platform.headless(isolatedHelpers: ProcessIsolatedBackend(directory: Bundle.main.bundleURL)))
    }

    override func tearDown() {
        previousPlatform.map(Platform.install)
        super.tearDown()
    }

    func testTheHelperNextToTheProgramReadsCode() throws {
        let keyword = PlatformColor(red: 0, green: 0, blue: 1, alpha: 1), number = PlatformColor(red: 0, green: 1, blue: 0, alpha: 1), comment = PlatformColor(red: 1, green: 0, blue: 0, alpha: 1)
        let font = LoomFont.code(13), code = "let value = 1 // one"
        let theme = SyntaxterTheme(dark: false, textColor: .black, textFont: font, italicFont: font, mediumFont: font, themeKeys: ["keyword": keyword, "number": number, "comment": comment])
        var highlight: CodeSyntax.Highlight?
        let answered = expectation(description: "answered")
        CodeSyntax.syntax(code: code, language: "swift", theme: theme) { highlight = $0; answered.fulfill() }
        wait(for: [answered], timeout: 60)
        let spans = try XCTUnwrap(highlight).spans
        XCTAssertEqual(spans.map { (code as NSString).substring(with: $0.range) }, ["let", "1", "// one"])
        XCTAssertEqual(spans.map(\.color), [keyword, number, comment])
    }
}
