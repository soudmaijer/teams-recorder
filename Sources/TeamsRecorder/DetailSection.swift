import SwiftUI

/// A titled block in the detail view. Heading and content share the leading edge of the page title.
struct DetailSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(title).font(.headline)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
