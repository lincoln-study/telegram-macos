import XCTest
@testable import FeatureScreensUI

final class DatabaseUpgradeProgressTests: XCTestCase {
    private func next(_ progress: Float, shown: Double? = 0, percent: Int? = 0) -> DatabaseUpgradeProgress? {
        DatabaseUpgradeProgress(progress, shown: shown, percent: percent)
    }

    func testProgressStaysBetweenEmptyAndFull() {
        for (progress, fraction, percent) in [(1.5, 1, 100), (.infinity, 1, 100), (-1, 0, 0), (-.infinity, 0, 0), (.nan, 0, 0)] as [(Float, Double, Int)] {
            let limited = next(progress, shown: 0.5, percent: 50)
            XCTAssertEqual(limited?.fraction, fraction, "\(progress)")
            XCTAssertEqual(limited?.percent, percent, "\(progress)")
        }
    }

    func testTheShownValueIsNotSetAgain() {
        XCTAssertNil(next(0))
        XCTAssertNil(next(-0.2))
        XCTAssertNil(next(0.25, shown: 0.25, percent: 25))
        XCTAssertNil(next(3, shown: 1, percent: 100))
        XCTAssertNotNil(next(0, shown: nil, percent: nil))
    }

    func testPercentIsRounded() {
        for (progress, percent) in [(0.004, 0), (0.006, 1), (0.254, 25), (0.256, 26), (0.994, 99), (0.996, 100)] as [(Float, Int)] {
            XCTAssertEqual(next(progress)?.percent, percent, "\(progress)")
        }
    }

    func testOnlyAChangeBetweenShownPercentsIsAnimated() {
        XCTAssertEqual(next(0.6, shown: 0.5, percent: 50)?.isAnimated, true)
        XCTAssertEqual(next(0.5)?.isAnimated, false)
        XCTAssertEqual(next(0.5, shown: nil, percent: nil)?.isAnimated, false)
        XCTAssertEqual(next(0.001, shown: 0.5, percent: 50)?.isAnimated, false)
    }
}
