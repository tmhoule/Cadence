import SwiftUI

/// A titled section inside a `Form`, shared by the editor, reset sheet, and
/// settings screens so the headers stay consistent.
@ViewBuilder
func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
    Section(content: content, header: { Text(title) })
}