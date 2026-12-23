//
//  HealthConnectSheet.swift
//  Workout__iOS
//

import SwiftUI

/// One-time offer to save finished workouts to Apple Health.
/// The caller treats every dismissal that is not "Connect" (including a swipe-down) as "Not now".
struct HealthConnectSheet: View {
    var onConnect: () -> Void = {}
    var onNotNow: () -> Void = {}

    @State private var detentHeight: CGFloat = 0

    var body: some View {
        ParkSheet(title: "Save workouts to Apple Health?", confirmTitle: "Connect", onConfirm: onConnect) {
            VStack(alignment: .leading, spacing: ParkTheme.grid) {
                Text("Each finished workout appears in Health as Functional Strength Training. Rep Station only writes; it reads nothing.")
                    .font(ParkTheme.label(.body))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: onNotNow) {
                    Text("Not now")
                        .font(ParkTheme.label(.body, weight: .semibold))
                        .foregroundStyle(ParkTheme.text)
                        .frame(maxWidth: .infinity, minHeight: ParkTheme.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .parkSheetDetent($detentHeight)
    }
}

/// Health store for previews: available, never touches HealthKit.
nonisolated struct PreviewHealthStore: HealthWorkoutStoring {
    var isAvailable: Bool { true }
    func isAuthorized() -> Bool { false }
    func requestAuthorization() async throws {}
    func deleteWorkouts(dayKey: String) async throws {}
    func saveWorkout(_ request: HealthWorkoutRequest) async throws {}
}

#Preview("HealthConnectSheet light") {
    Color.clear.sheet(isPresented: .constant(true)) { HealthConnectSheet() }
        .preferredColorScheme(.light)
}

#Preview("HealthConnectSheet dark") {
    Color.clear.sheet(isPresented: .constant(true)) { HealthConnectSheet() }
        .preferredColorScheme(.dark)
}
