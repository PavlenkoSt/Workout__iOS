import SwiftUI

/// The running workout: one card per page, paged vertically, with "Undo last set" and
/// "End workout" in the toolbar menu. Shows the Finished screen once the workout ends.
struct WorkoutPagerView: View {
    @Bindable var workout: WatchWorkout
    /// False while a Health workout recovery runs: the workout's session is not known yet.
    let canEnd: Bool
    let onEnd: () -> Void
    let onClose: () -> Void

    @State private var showsMenu = false

    var body: some View {
        if let summary = workout.summary {
            FinishedView(summary: summary, onDone: onClose)
        } else {
            pager
        }
    }

    private var pager: some View {
        Group {
            if !workout.day.cards.isEmpty {
                TabView(selection: $workout.currentCardID) {
                    ForEach(workout.day.cards, id: \.id) { card in
                        WatchCardPage(card: card, workout: workout)
                            .tag(Optional(card.id))
                            .containerBackground(WatchTheme.ink.gradient, for: .tabView)
                    }
                }
                .tabViewStyle(.verticalPage)
            } else {
                Text("This workout has no exercises.")
                    .font(WatchTheme.label(15, semibold: true))
                    .foregroundStyle(WatchTheme.chalk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .containerBackground(WatchTheme.ink.gradient, for: .navigation)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsMenu = true
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Workout menu")
            }
        }
        .confirmationDialog("Workout", isPresented: $showsMenu, titleVisibility: .hidden) {
            Button("Undo last set") { workout.undoLastSet() }
                .disabled(workout.undoable == nil)
            Button("End workout", role: .destructive, action: onEnd)
                .disabled(!canEnd)
        }
    }
}
