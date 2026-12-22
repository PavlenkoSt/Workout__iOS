import SwiftUI

/// Full-width confirm button: inverse slab, 56 pt, Archivo title3 bold.
struct ParkConfirmButton: View {
    static let height: CGFloat = 56

    let title: String
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ParkTheme.label(.title3, weight: .bold))
                .foregroundStyle(isEnabled ? ParkTheme.onInverse : ParkTheme.secondaryText)
                .frame(maxWidth: .infinity, minHeight: Self.height)
                // Off: the slab turns to a rule-coloured fill, so it no longer reads as the action.
                .background(isEnabled ? ParkTheme.inverse : ParkTheme.rule,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

/// The natural height of a `ParkSheet`, reported up to `parkSheetDetent`.
struct ParkSheetHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct ParkSheetDetentModifier: ViewModifier {
    @Binding var height: CGFloat

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(ParkSheetHeightKey.self) { measured in
                if measured > 0, abs(measured - height) > 0.5 { height = measured }
            }
            // Until the first measurement arrives, open at medium. A height of 0 would flash a
            // sliver of a sheet. The binding keeps the last height, so later opens are exact.
            .presentationDetents([height > 0 ? .height(height) : .medium])
    }
}

extension View {
    /// For a sheet built on `ParkSheet`: sets the detent to the sheet's natural height. The
    /// sheet itself fills the real height, so it scrolls when the keyboard or a small screen
    /// leaves less space. Use in place of a manual `presentationDetents` with a measured height.
    func parkSheetDetent(_ height: Binding<CGFloat>) -> some View {
        modifier(ParkSheetDetentModifier(height: height))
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
    /// False dims the confirm button and turns it off (a form error the user must fix first).
    let confirmEnabled: Bool
    let content: Content

    init(title: String, confirmTitle: String? = nil, confirmEnabled: Bool = true,
         onConfirm: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.confirmEnabled = confirmEnabled
        self.onConfirm = onConfirm
        self.content = content()
    }

    /// Height of everything around the scrolled content: padding, and the confirm button with its gap.
    private var naturalChromeHeight: CGFloat {
        let hasButton = confirmTitle != nil && onConfirm != nil
        return ParkTheme.margin * 2 + (hasButton ? ParkTheme.margin + ParkConfirmButton.height : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ParkTheme.margin) {
            // The visible layout fills the sheet's real height. The scroll view takes the space
            // left by the confirm button and scrolls when the keyboard or the screen makes the
            // sheet shorter than the content.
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
                // The natural height is measured here, inside the scroll view, where the layout
                // is never constrained. It does not change when the keyboard shows.
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ParkSheetHeightKey.self,
                            value: proxy.size.height + naturalChromeHeight
                        )
                    }
                )
            }
            .scrollBounceBehavior(.basedOnSize)

            if let confirmTitle, let onConfirm {
                ParkConfirmButton(title: confirmTitle, isEnabled: confirmEnabled, action: onConfirm)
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
