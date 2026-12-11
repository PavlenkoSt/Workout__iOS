import SwiftUI

/// Full-width confirm button: inverse slab, 56 pt, Archivo title3 bold.
struct ParkConfirmButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ParkTheme.label(.title3, weight: .bold))
                .foregroundStyle(ParkTheme.onInverse)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(ParkTheme.inverse, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Sheet body: Anton 28 uppercase title and content in a scroll view (it scrolls only when it does
/// not fit), then an optional full-width confirm button (`ParkConfirmButton`) pinned below it.
/// Pads 16. The ground is the system sheet, so do not set `presentationBackground`.
/// Leave out `confirmTitle` and `onConfirm` when the content owns its own confirm button.
struct ParkSheet<Content: View>: View {
    let title: String
    let confirmTitle: String?
    let onConfirm: (() -> Void)?
    let content: Content

    @State private var contentHeight: CGFloat = 0

    init(title: String, confirmTitle: String? = nil, onConfirm: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.onConfirm = onConfirm
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ParkTheme.margin) {
            // The scroll view reports no ideal height. The content height is measured inside it and
            // used as the ideal height and the maximum height. With no height limit (as in
            // `readAndBindHeight`) the sheet measures its full natural height. With less space
            // (keyboard, small screen) the scroll view shrinks and scrolls.
            ScrollView {
                VStack(alignment: .leading, spacing: ParkTheme.margin) {
                    Text(title.uppercased())
                        .font(ParkTheme.display(28, relativeTo: .title))
                        .foregroundStyle(ParkTheme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)

                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { contentHeight = proxy.size.height }
                            .onChange(of: proxy.size.height) { _, new in contentHeight = new }
                    }
                )
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(idealHeight: contentHeight, maxHeight: contentHeight > 0 ? contentHeight : .infinity)

            if let confirmTitle, let onConfirm {
                ParkConfirmButton(title: confirmTitle, action: onConfirm)
            }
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
