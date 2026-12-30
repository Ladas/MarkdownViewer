import AppKit
import SwiftUI
import Testing
@testable import MarkdownViewerLib

@MainActor
@Suite("Panel toggles")
struct PanelTogglesTests {
    private final class PanelState: ObservableObject {
        @Published var chat = false
        @Published var comments = false
    }

    private struct Host: View {
        @ObservedObject var state: PanelState
        var body: some View {
            PanelToggles(showChat: $state.chat, showComments: $state.comments, commentsLabel: "3/1")
        }
    }

    private let state = PanelState()
    private let window: NSWindow

    init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 60),
                          styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Host(state: state))
    }

    private func control() throws -> NSSegmentedControl {
        window.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        func find(_ view: NSView) -> NSSegmentedControl? {
            (view as? NSSegmentedControl) ?? view.subviews.lazy.compactMap(find).first
        }
        return try #require(window.contentView.flatMap(find))
    }

    private func selection() throws -> [Bool] {
        let control = try control()
        return (0..<control.segmentCount).map(control.isSelected(forSegment:))
    }

    @Test("Segments show which panels are open, independently")
    func selectionFollowsState() throws {
        #expect(try selection() == [false, false])
        state.chat = true
        #expect(try selection() == [true, false])
        state.comments = true
        #expect(try selection() == [true, true])
        state.chat = false
        #expect(try selection() == [false, true])
    }

    @Test("The comments segment shows the given label")
    func commentsLabel() throws {
        #expect(try control().label(forSegment: 1) == "3/1")
    }

    @Test("Contents is a segment of its own that shows whether the sidebar is open")
    func contentsToggle() throws {
        for isOn in [false, true] {
            window.contentView = NSHostingView(rootView: ContentsToggle(showContents: .constant(isOn)))
            #expect(try selection() == [isOn])
            #expect(try control().label(forSegment: 0) == "Contents")
        }
    }
}
