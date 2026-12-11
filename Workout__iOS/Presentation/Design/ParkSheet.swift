import SwiftUI

/// Sheet body: Anton 28 uppercase title, content, and a full-width confirm button (inverse slab, 56 pt).
/// Pads 16. The ground is the system sheet, so do not set `presentationBackground`.
struct ParkSheet<Content: View>: View {
    let title: String
    let confirmTitle: String
    let onConfirm: () -> Void
    let content: Content

    init(title: String, confirmTitle: String, onConfirm: @escaping () -> Void,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.onConfirm = onConfirm
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ParkTheme.margin) {
            Text(title.uppercased())
                .font(ParkTheme.display(28, relativeTo: .title))
                .foregroundStyle(ParkTheme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            content

            Button(action: onConfirm) {
                Text(confirmTitle)
                    .font(ParkTheme.label(.title3, weight: .bold))
                    .foregroundStyle(ParkTheme.onInverse)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(ParkTheme.inverse, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(ParkTheme.margin)
    }
}

#Preview("ParkSheet light") {
    ParkSheetPreview()
        .preferredColorScheme(.light)
}

#Preview("ParkSheet dark") {
    ParkSheetPreview()
        .preferredColorScheme(.dark)
}

private struct ParkSheetPreview: View {
    @State private var name = ""
    @State private var error: String? = nil

    var body: some View {
        ParkSheet(title: "New exercise", confirmTitle: "Add", onConfirm: {}) {
            ParkField("Name", text: $name, error: $error)
        }
    }
}
