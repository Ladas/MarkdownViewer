import Testing
import Foundation
@testable import MarkdownViewerLib

@Suite("PathClickTracker")
struct PathClickTrackerTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func firstClickIsSingle() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        let click = tracker.registerClick(at: start)
        #expect(!click)
    }

    @Test func secondClickWithinIntervalIsDouble() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        let first = tracker.registerClick(at: start)
        let second = tracker.registerClick(at: start.addingTimeInterval(0.2))
        #expect(!first)
        #expect(second)
    }

    @Test func secondClickAfterIntervalIsSingle() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        let first = tracker.registerClick(at: start)
        let second = tracker.registerClick(at: start.addingTimeInterval(0.6))
        #expect(!first)
        #expect(!second)
    }

    @Test func clickExactlyAtIntervalIsSingle() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        let first = tracker.registerClick(at: start)
        let second = tracker.registerClick(at: start.addingTimeInterval(0.5))
        #expect(!first)
        #expect(!second)
    }

    @Test func thirdClickStartsOverAfterDouble() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        let first = tracker.registerClick(at: start)
        let second = tracker.registerClick(at: start.addingTimeInterval(0.1))
        // The tracker reset on the double-click, so this one counts as a single.
        let third = tracker.registerClick(at: start.addingTimeInterval(0.15))
        let fourth = tracker.registerClick(at: start.addingTimeInterval(0.2))
        #expect(!first)
        #expect(second)
        #expect(!third)
        #expect(fourth)
    }

    @Test func rapidClicksAlternateSingleDouble() {
        var tracker = PathClickTracker(doubleClickInterval: 0.5)
        let first = tracker.registerClick(at: start)
        let second = tracker.registerClick(at: start.addingTimeInterval(0.1))
        let third = tracker.registerClick(at: start.addingTimeInterval(0.2))
        let fourth = tracker.registerClick(at: start.addingTimeInterval(0.3))
        #expect(!first)
        #expect(second)
        #expect(!third)
        #expect(fourth)
    }
}
