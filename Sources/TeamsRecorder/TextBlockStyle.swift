import AppKit
import SwiftUI

extension View {
    /// The transcript and the summary use the same font size.
    /// A framed box with a lighter background, so a transcript or summary reads as one block of text.
    func textBlockStyle() -> some View {
        font(.body)
            .padding(12)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)))
    }
}
