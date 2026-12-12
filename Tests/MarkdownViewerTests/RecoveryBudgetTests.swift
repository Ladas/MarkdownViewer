import Testing
import Foundation
@testable import MarkdownViewerLib

@Suite("RecoveryBudget")
struct RecoveryBudgetTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func allowsAttemptsUpToLimit() {
        var budget = RecoveryBudget(maxAttempts: 3, window: 60)
        #expect(budget.consume(at: start))
        #expect(budget.consume(at: start.addingTimeInterval(1)))
        #expect(budget.consume(at: start.addingTimeInterval(2)))
    }

    @Test func refusesAttemptsOverLimit() {
        var budget = RecoveryBudget(maxAttempts: 2, window: 60)
        #expect(budget.consume(at: start))
        #expect(budget.consume(at: start.addingTimeInterval(1)))
        #expect(!budget.consume(at: start.addingTimeInterval(2)))
    }

    @Test func failedAttemptsDoNotCount() {
        var budget = RecoveryBudget(maxAttempts: 1, window: 60)
        #expect(budget.consume(at: start))
        #expect(!budget.consume(at: start.addingTimeInterval(1)))
        #expect(!budget.consume(at: start.addingTimeInterval(2)))
    }

    @Test func refillsAfterWindow() {
        var budget = RecoveryBudget(maxAttempts: 1, window: 60)
        #expect(budget.consume(at: start))
        #expect(!budget.consume(at: start.addingTimeInterval(30)))
        // The first attempt has aged out.
        #expect(budget.consume(at: start.addingTimeInterval(61)))
    }

    @Test func resetRestoresBudget() {
        var budget = RecoveryBudget(maxAttempts: 1, window: 60)
        #expect(budget.consume(at: start))
        #expect(!budget.consume(at: start))
        budget.reset()
        #expect(budget.consume(at: start))
    }

    @Test func defaultsAreBounded() {
        let budget = RecoveryBudget()
        #expect(budget.maxAttempts == 3)
        #expect(budget.window == 60)
    }
}
