import Foundation
import InputDataUI
import InputTextView
import LoomCore
import LoomSignalBridge
import LoomUI
import PlatformServices
import SwiftSignalKit
import TelegramContext
import XCTest
@testable import ChatCore
@testable import ChatInputPanel
@testable import ChatUI
@testable import MediaRecorder

extension ChatHistoryMediaModeTests {
    func testAShortPressSendsOnceAndTheClosedRecorderHearsNothing() throws {
        try recording { stage, counts in
            try stage.point(at: 0)
            stage.recorder.levels.putNext(0)
            stage.settle()
            XCTAssertEqual(stage.level, 0)
            stage.recorder.levels.putNext(2)
            stage.settle()
            XCTAssertEqual(stage.level, 2)
            for _ in 0 ..< 2 {
                try stage.point(at: 0)
                stage.release()
            }
            XCTAssertEqual(counts().sent, 1)
            XCTAssertEqual(stage.recorder.stops, 1)
            stage.panel.animateOut {}
            stage.recorder.levels.putNext(4)
            stage.settle()
            XCTAssertEqual(stage.level, 2, "no microphone level reaches a dismissed recorder")
            stage.release()
            XCTAssertEqual(counts().sent, 1)
        }
    }

    func testARightClickIsJudgedByTheWindowItComesFrom() {
        let main = UITestBootstrap.pointerWindow(size: CGSize(width: 90, height: 60)), companion = UITestBootstrap.pointerWindow(size: CGSize(width: 90, height: 60))
        defer { main.close(); companion.close() }
        func passes(_ source: TestWindow, drawing: TestWindow?) -> [Bool] {
            let role = ChatInputRecordingPanel.PointerSource(source, main: main, companion: companion, drawing: drawing)
            return [(true, false), (false, true), (false, false)].map { role.passesRightClick(button: $0.0, field: $0.1) }
        }
        XCTAssertEqual(passes(main, drawing: companion), [false, true, false], "the window of the app lets only its field through")
        XCTAssertEqual(passes(companion, drawing: companion), [true, false, false], "a window over the app opens only the menu of its button")
        XCTAssertEqual(passes(companion, drawing: nil), [true, false, false])
        XCTAssertEqual(passes(main, drawing: main), [true, true, false], "one window does both")
    }

    func testReleasingAwayFromTheButtonDiscardsUntilTheRecordingIsLocked() throws {
        try recording { stage, counts in
            try stage.point(at: 160)
            stage.release()
            XCTAssertTrue(stage.recorder.isCancelled)
            XCTAssertEqual(counts().sent, 0)
            XCTAssertEqual(counts().cleared, 1)
        }
        try recording { stage, counts in
            try stage.point(at: 160)
            stage.panel.dragged(dx: 0, dy: 60)
            XCTAssertFalse(stage.recorder.isCancelled)
            stage.panel.dragged(dx: 0, dy: 120)
            stage.settle()
            stage.release()
            XCTAssertFalse(stage.recorder.isCancelled, "a locked recording survives the release")
            XCTAssertEqual(counts().sent, 0)
        }
    }
}
