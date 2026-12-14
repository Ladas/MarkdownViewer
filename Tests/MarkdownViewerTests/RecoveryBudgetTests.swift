import Testing
import Foundation
@testable import MarkdownViewerLib

@Suite("RecoveryBudget")
struct RecoveryBudgetTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func allowsAttemptsUpToLimit() {
        var budget = RecoveryBudget(maxAttempts: 3, window: 60)
        let first = budget.consume(at: start)
        let second = budget.consume(at: start.addingTimeInterval(1))
        let third = budget.consume(at: start.addingTimeInterval(2))
        #expect(first)
        #expect(second)
        #expect(third)
    }

    @Test func refusesAttemptsOverLimit() {
        var budget = RecoveryBudget(maxAttempts: 2, window: 60)
        let first = budget.consume(at: start)
        let second = budget.consume(at: start.addingTimeInterval(1))
        let third = budget.consume(at: start.addingTimeInterval(2))
        #expect(first)
        #expect(second)
        #expect(!third)
    }

    @Test func failedAttemptsDoNotCount() {
        var budget = RecoveryBudget(maxAttempts: 1, window: 60)
        let first = budget.consume(at: start)
        let second = budget.consume(at: start.addingTimeInterval(1))
        let third = budget.consume(at: start.addingTimeInterval(2))
        #expect(first)
        #expect(!second)
        #expect(!third)
    }

    @Test func refillsAfterWindow() {
        var budget = RecoveryBudget(maxAttempts: 1, window: 60)
        let first = budget.consume(at: start)
        let blocked = budget.consume(at: start.addingTimeInterval(30))
        // The first attempt has aged out.
        let afterWindow = budget.consume(at: start.addingTimeInterval(61))
        #expect(first)
        #expect(!blocked)
        #expect(afterWindow)
    }

    @Test func resetRestoresBudget() {
        var budget = RecoveryBudget(maxAttempts: 1, window: 60)
        let first = budget.consume(at: start)
        let blocked = budget.consume(at: start)
        budget.reset()
        let afterReset = budget.consume(at: start)
        #expect(first)
        #expect(!blocked)
        #expect(afterReset)
    }

    @Test func defaultsAreBounded() {
        let budget = RecoveryBudget()
        #expect(budget.maxAttempts == 3)
        #expect(budget.window == 60)
    }
}
