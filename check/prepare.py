"""prepare.py TREE: the temporary test that reads and writes the clipboard for board.ps1"""
import pathlib, sys

(pathlib.Path(sys.argv[1]) / "Sources/ClientAppTests/BoardProof.swift").write_text("""#if os(Windows)
@testable import ClientApp
import Foundation
import PlatformServices
import WinSDK
import XCTest

final class BoardProof: XCTestCase {
    private var handles: String {
        var kernel: DWORD = 0
        GetProcessHandleCount(GetCurrentProcess(), &kernel)
        return "\\(kernel) kernel, \\(GetGuiResources(GetCurrentProcess(), DWORD(GR_USEROBJECTS))) user, \\(GetGuiResources(GetCurrentProcess(), DWORD(GR_GDIOBJECTS))) GDI"
    }

    private func say(_ parts: Any...) { print("BOARD", parts.map { "\\($0)" }.joined(separator: " ")) }

    func testBoard() throws {
        ClientServices.install()
        let environment = ProcessInfo.processInfo.environment, board = Platform.current.pasteboard, before = board.changeCount
        let fixture = try Data(contentsOf: URL(fileURLWithPath: environment["FIXTURE"] ?? ""))
        switch environment["BOARD"] ?? "" {
        case "files":
            let paths = board.filePaths ?? []
            say("read:", paths.map { ($0 as NSString).lastPathComponent }.joined(separator: " | "))
            say("types:", board.types.map(\\.rawValue).joined(separator: ", "))
            say("written back:", board.writeFileURLs(paths.map { URL(fileURLWithPath: $0) }), "and the count changed:", board.changeCount != before)
        case "png":
            say("the client reads the fixture byte for byte:", HostPasteboard().data(forType: .png) == fixture, "and through Platform.current:", board.data(forType: .png) == fixture)
            board.declareTypes([.png])
            say("the client writes the fixture:", board.setData(fixture, forType: .png), "and the count changed:", board.changeCount != before)
        case "failed":
            say("text before:", board.string(forType: .string) ?? "none")
            say("a PNG of 16 MB and 1 byte is taken:", board.setData(Data(count: (16 << 20) + 1), forType: .png), "a damaged link:", board.setString("no link", forType: .fileURL))
            say("text after:", board.string(forType: .string) ?? "none", "and the count is the same:", board.changeCount == before)
        case "named":
            let find = Platform.current.pasteboard(named: "find"), other = Platform.current.pasteboard(named: "other")
            say("written to a named board:", find.copy("only for the search"), "and read there:", find.string(forType: .string) ?? "none")
            say("another board has:", other.string(forType: .string) ?? "none", "and the clipboard of Windows:", board.string(forType: .string) ?? "none", "with the same count:", board.changeCount == before)
        case "cycles":
            let files = [URL(fileURLWithPath: environment["FIXTURE"] ?? "")]
            func cycle() -> Bool {
                board.copy("Saturday \\u{1F381}") && HostPasteboard().string(forType: .string) == "Saturday \\u{1F381}"
                    && board.writeFileURLs(files) && HostPasteboard().filePaths?.count == 1
                    && board.declareTypes([.png]) != 0 && board.setData(fixture, forType: .png) && HostPasteboard().data(forType: .png) == fixture
            }
            for _ in 0 ..< 5 { _ = cycle() }
            let start = handles
            var good = 0
            for _ in 0 ..< 100 where cycle() { good += 1 }
            say(good, "of 100 cycles are right (text, files and a PNG of", fixture.count, "bytes, each written and read), handles", start, "->", handles)
        default: say("nothing to do")
        }
    }
}
#endif
""", encoding="utf-8", newline="\n")
print("BoardProof is in the tree")
