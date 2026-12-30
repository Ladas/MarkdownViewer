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
