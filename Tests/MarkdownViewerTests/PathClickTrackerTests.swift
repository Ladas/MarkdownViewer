import Testing
import Foundation
@testable import MarkdownViewerLib

@Suite("PathClickTracker")
struct PathClickTrackerTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func firstClickIsSingle() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        #expect(!tracker.registerClick(at: start))
    }

    @Test func secondClickWithinIntervalIsDouble() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        #expect(!tracker.registerClick(at: start))
        #expect(tracker.registerClick(at: start.addingTimeInterval(0.2)))
    }

    @Test func secondClickAfterIntervalIsSingle() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        #expect(!tracker.registerClick(at: start))
        #expect(!tracker.registerClick(at: start.addingTimeInterval(0.6)))
    }

    @Test func clickExactlyAtIntervalIsSingle() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        #expect(!tracker.registerClick(at: start))
        #expect(!tracker.registerClick(at: start.addingTimeInterval(0.5)))
    }

    @Test func thirdClickStartsOverAfterDouble() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        #expect(!tracker.registerClick(at: start))
        #expect(tracker.registerClick(at: start.addingTimeInterval(0.1)))
        // Tracker reset by the double-click, so this one counts as a single.
        #expect(!tracker.registerClick(at: start.addingTimeInterval(0.15)))
        #expect(tracker.registerClick(at: start.addingTimeInterval(0.2)))
    }

    @Test func rapidClicksAlternateSingleDouble() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        let results = (0..<4).map { tracker.registerClick(at: start.addingTimeInterval(Double($0) * 0.1)) }
        #expect(results == [false, true, false, true])
    }
}
