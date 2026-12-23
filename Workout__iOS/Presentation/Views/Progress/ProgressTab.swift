import SwiftUI

/// The two parts of the Progress tab.
enum ProgressSegment: Hashable, CaseIterable {
    case records, goals

    var title: String {
        switch self {
        case .records: return "Records"
        case .goals: return "Goals"
        }
    }
}

/// The Progress tab: the "PROGRESS" headline, a "Records" | "Goals" picker under it, and the
/// existing Records or Goals list with its own add button, sort and filter.
struct ProgressTab: View {
    @ObservedObject var recordsViewModel: RecordsViewModel
    @ObservedObject var goalsViewModel: GoalsViewModel
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    @Binding var segment: ProgressSegment

    private var picker: AnyView {
        AnyView(
            Picker("Progress", selection: $segment) {
                ForEach(ProgressSegment.allCases, id: \.self) { segment in
                    Text(segment.title).tag(segment)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("progress_segment")
        )
    }

    /// Both lists stay alive: switching the segment keeps the Records sort, the Goals filter
    /// and each scroll position. Only the shown one takes taps and VoiceOver.
    var body: some View {
        ZStack {
            Records(
                viewModel: recordsViewModel,
                monetizationState: monetizationState,
                presentPaywall: presentPaywall,
                title: "PROGRESS",
                accessory: picker
            )
            .shown(segment == .records)

            Goals(
                viewModel: goalsViewModel,
                monetizationState: monetizationState,
                presentPaywall: presentPaywall,
                title: "PROGRESS",
                accessory: picker
            )
            .shown(segment == .goals)
        }
    }
}

private extension View {
    func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}
