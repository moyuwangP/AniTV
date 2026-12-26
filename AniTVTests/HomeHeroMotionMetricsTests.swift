//
//  HomeHeroMotionMetricsTests.swift
//  AniTVTests
//
//  Created by Feiran Yang on 2026/12/27.
//

import XCTest
@testable import AniTV

final class HomeHeroMotionMetricsTests: XCTestCase {
    func testHeroStageAlignmentAt1080p() {
        let metrics = HomeHeroMotionMetrics(screenHeight: 1080)

        XCTAssertEqual(metrics.heroStageOffset(for: .hero), 0, accuracy: 0.001)
        XCTAssertEqual(
            metrics.browseStageOffset(for: .hero) + metrics.browseIndicatorTopY,
            metrics.heroOverlayHeight,
            accuracy: 0.001
        )
        XCTAssertEqual(metrics.heroBrowseDismissOffset(browseScrollOffset: 0), 0, accuracy: 0.001)
    }

    func testBrowseStageParallaxPeekAboveIndicator() {
        for height in [CGFloat(720), CGFloat(1080), CGFloat(1440)] {
            let metrics = HomeHeroMotionMetrics(screenHeight: height)
            let heroStageOffset = metrics.heroStageOffset(for: .browse)
            let heroBottomY = metrics.screenHeight + heroStageOffset

            // Hero bottom edge sits strictly above the indicator by indicatorHeroGap
            XCTAssertEqual(heroBottomY, metrics.browseIndicatorTopY - metrics.indicatorHeroGap, accuracy: 0.001)
            XCTAssertLessThan(heroBottomY, metrics.browseIndicatorTopY)
            XCTAssertEqual(metrics.browseStageOffset(for: .browse), 0, accuracy: 0.001)

            // Parallax travel is faster than foreground (depth feel) yet restrained (< 2.0x)
            let heroTravel = abs(heroStageOffset)
            let foregroundTravel = metrics.browsePeekOffsetY
            XCTAssertGreaterThan(heroTravel, foregroundTravel)
            XCTAssertLessThan(heroTravel / foregroundTravel, 2.0)

            // Hero overlay slides completely above the top edge of the screen in browse stage
            XCTAssertEqual(metrics.heroOverlayOffset(for: .hero), 0, accuracy: 0.001)
            XCTAssertLessThan(metrics.heroOverlayHeight + metrics.heroOverlayOffset(for: .browse), 0)
        }
    }

    func testSecondaryScrollDismissalIsNonlinearEaseOutAndClamped() {
        let metrics = HomeHeroMotionMetrics(screenHeight: 1080)
        let d = metrics.heroDismissScrollDistance

        // Negative overscroll bounce is clamped to 0
        XCTAssertEqual(metrics.heroBrowseDismissOffset(browseScrollOffset: -80), 0, accuracy: 0.001)
        XCTAssertEqual(metrics.heroBrowseDismissOffset(browseScrollOffset: 0), 0, accuracy: 0.001)

        // Ease-out quadratic curve: first half moves strictly more than second half
        let atQuarter = metrics.heroBrowseDismissOffset(browseScrollOffset: d * 0.25)
        let atHalf = metrics.heroBrowseDismissOffset(browseScrollOffset: d * 0.50)
        let atThreeQuarter = metrics.heroBrowseDismissOffset(browseScrollOffset: d * 0.75)
        let atEnd = metrics.heroBrowseDismissOffset(browseScrollOffset: d)
        let beyondEnd = metrics.heroBrowseDismissOffset(browseScrollOffset: d * 2.5)

        XCTAssertLessThan(atQuarter, 0)
        XCTAssertLessThan(atHalf, atQuarter)
        XCTAssertLessThan(atThreeQuarter, atHalf)
        XCTAssertLessThan(atEnd, atThreeQuarter)

        let firstHalfDelta = abs(atHalf - 0)
        let secondHalfDelta = abs(atEnd - atHalf)
        XCTAssertGreaterThan(firstHalfDelta, secondHalfDelta)

        // Fully dismissed at d and clamped beyond d (total offset == -screenHeight)
        XCTAssertEqual(atEnd, -metrics.heroBrowsePeekHeight, accuracy: 0.001)
        XCTAssertEqual(beyondEnd, -metrics.heroBrowsePeekHeight, accuracy: 0.001)
        XCTAssertEqual(
            metrics.heroStageOffset(for: .browse) + atEnd,
            -metrics.screenHeight,
            accuracy: 0.001
        )
    }
}
