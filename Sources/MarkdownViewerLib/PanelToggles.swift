import SwiftUI

/// Chat and Comments switches, drawn like the view mode picker. Both can be on at once.
struct PanelToggles: View {
    @Binding var showChat: Bool
    @Binding var showComments: Bool
    let commentsLabel: String

    var body: some View {
        ControlGroup {
            Toggle(isOn: $showChat) {
                Label("Chat", systemImage: "ellipsis.message")
                    .labelStyle(.titleAndIcon)
            }
            .help("Show/hide Claude Chat (Cmd+Shift+K)")
            Toggle(isOn: $showComments) {
                Label(commentsLabel, systemImage: "list.bullet.clipboard")
                    .labelStyle(.titleAndIcon)
            }
            .help("Show/hide review comments panel with active and resolved notes")
        }
        .fixedSize()
    }
}

/// Contents sidebar switch, drawn like `PanelToggles`.
struct ContentsToggle: View {
    @Binding var showContents: Bool

    var body: some View {
        ControlGroup {
            Toggle(isOn: $showContents) {
                Label("Contents", systemImage: "list.bullet.indent")
                    .labelStyle(.titleAndIcon)
            }
            .help("Show/hide table of contents sidebar (Ctrl+Cmd+T)")
        }
        .fixedSize()
    }
}
