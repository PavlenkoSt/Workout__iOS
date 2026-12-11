import SwiftUI

/// Labelled text field: caption label above, 50 pt field on `ParkTheme.surface` with a 1 pt
/// `ParkTheme.rule` border and 12 pt continuous corners, Archivo body text, and an error line in
/// systemRed that always reserves its height.
struct ParkField: View {
    let label: String
    @Binding var text: String
    @Binding var error: String?
    var keyboard: UIKeyboardType = .default
    var inputFilter: (String) -> String = { $0 }
    var onValueChange: (String) -> Void = { _ in }

    @FocusState private var isFocused: Bool

    init(_ label: String, text: Binding<String>, error: Binding<String?>,
         keyboard: UIKeyboardType = .default, inputFilter: @escaping (String) -> String = { $0 },
         onValueChange: @escaping (String) -> Void = { _ in }) {
        self.label = label
        self._text = text
        self._error = error
        self.keyboard = keyboard
        self.inputFilter = inputFilter
        self.onValueChange = onValueChange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(ParkTheme.label(.caption, weight: .semibold))
                .foregroundStyle(ParkTheme.secondaryText)

            ZStack(alignment: .leading) {
                // Fills the whole field so a tap anywhere focuses the text field.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { isFocused = true }

                TextField(
                    "",
                    text: Binding(
                        get: { text },
                        set: { newValue in
                            let filtered = inputFilter(newValue)
                            guard filtered != text else { return }
                            text = filtered
                            onValueChange(filtered)
                        }
                    )
                )
                .font(ParkTheme.label(.body))
                .foregroundStyle(ParkTheme.text)
                .accessibilityLabel(label)
                .keyboardType(keyboard)
                .focused($isFocused)
                .padding(.horizontal, 12)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(error != nil ? Color(.systemRed) : ParkTheme.rule, lineWidth: 1)
            )
            .accessibilityElement(children: .contain)

            Text(error ?? " ")
                .font(ParkTheme.label(.caption))
                .foregroundStyle(Color(.systemRed))
                .opacity(error != nil ? 1 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(error == nil)
        }
    }
}

#Preview("ParkField light") {
    ParkFieldPreview()
        .preferredColorScheme(.light)
}

#Preview("ParkField dark") {
    ParkFieldPreview()
        .preferredColorScheme(.dark)
}

private struct ParkFieldPreview: View {
    @State private var name = "Pull-ups"
    @State private var empty = ""
    @State private var nameError: String? = nil
    @State private var emptyError: String? = FormValidation.emptyMessage

    var body: some View {
        VStack(spacing: 8) {
            ParkField("Name", text: $name, error: $nameError)
            ParkField("Reps", text: $empty, error: $emptyError, keyboard: .numberPad)
        }
        .padding(ParkTheme.margin)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(ParkTheme.ground)
    }
}
