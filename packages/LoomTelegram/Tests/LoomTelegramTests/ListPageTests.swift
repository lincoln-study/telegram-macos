import LoomTelegram
import XCTest
@testable import LoomCompiler
@testable import LoomCore

final class ListPageTests: XCTestCase {
    func testASearchWithoutAMatchKeepsTheTextsAroundTheList() throws {
        let document = try LoomCompiler.compile("""
        state query = "harbour"
        ListPage(items: [["id": "one", "title": "Garden"]], query: $query, match: ["title"], header: "Languages", footer: "The app needs a restart.")
        """, prelude: LoomPrelude.telegram)
        let runtime = LoomRuntime(document: document, initialState: [:])
        for (query, found) in [("harbour", false), ("gard", true)] {
            runtime.set("query", .string(query))
            _ = runtime.flush()
            var texts: [String] = [], ids: [String] = []
            runtime.root.forEachDescendant {
                texts.append($0.style.text)
                ids.append($0.style.id)
            }
            XCTAssertEqual(ids.contains("searchEmpty"), !found)
            XCTAssertTrue(texts.contains { $0.lowercased() == "languages" }, query)
            XCTAssertTrue(texts.contains("The app needs a restart."), query)
        }
    }
}
