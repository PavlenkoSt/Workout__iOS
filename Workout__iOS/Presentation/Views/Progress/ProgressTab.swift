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

    var body: some View {
        switch segment {
        case .records:
            Records(
                viewModel: recordsViewModel,
                monetizationState: monetizationState,
                presentPaywall: presentPaywall,
                title: "PROGRESS",
                accessory: picker
            )
        case .goals:
            Goals(
                viewModel: goalsViewModel,
                monetizationState: monetizationState,
                presentPaywall: presentPaywall,
                title: "PROGRESS",
                accessory: picker
            )
        }
    }
}
