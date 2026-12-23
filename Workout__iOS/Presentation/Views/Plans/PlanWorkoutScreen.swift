import SwiftUI
import Toasts

/// A ready one-session workout: the coloured hero, its exercises in the Home row style
/// (warm-up first, a ladder as one row), "Do it today", "Add to another day" and, in the ···
/// menu, "Save a copy". Locked: one "Unlock with Pro" button.
struct PlanWorkoutScreen: View {
    let workout: PlanWorkout
    /// The colour of its row in the Plans list, so the row and the screen match.
    let station: StationColor
    @ObservedObject var programService: ProgramService
    let monetizationState: MonetizationState
    /// The user's own workouts now: past the free limit, "Save a copy" opens the paywall.
    let presetCount: Int
    var presentPaywall: () -> Void = {}
    /// Selects Today, selects today's date and opens the workout screen.
    var openWorkoutToday: () -> Void = {}

    @Environment(\.presentToast) private var presentToast

    @State private var isPickingDay = false
    @State private var pickerHeight: CGFloat = 0

    /// While entitlements load nothing shows as locked, so a Pro user never sees the lock flash.
    private var isLocked: Bool {
        !monetizationState.isLoading && PlansSections.isLocked(isFree: workout.isFree, isPro: monetizationState.isPro)
    }

    /// A Pro workout waits for the entitlements before any action.
    private var isWaitingForEntitlements: Bool {
        monetizationState.isLoading && !workout.isFree
    }

    private var rows: [PlanExerciseText.Row] {
        PlanExerciseText.rows(for: workout.exercises, includeWarmup: true)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ParkTheme.margin) {
                PlanHero(
                    fill: station.fill, onFill: station.onFill, hasDarkText: station.hasDarkText,
                    chips: workout.equipment.map(\.title) + [PlansSections.minutesText(workout)],
                    name: workout.name,
                    summary: workout.summary
                )

                exerciseList
            }
            .padding(.horizontal, ParkTheme.margin)
            .padding(.top, ParkTheme.grid)
            .padding(.bottom, ParkTheme.margin * 2)
            .frame(maxWidth: ParkTheme.columnWidth)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { bottomArea }
        .background {
            SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.speck, density: 0.06)
                .drawingGroup()
                .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if !isLocked && !isWaitingForEntitlements {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(action: saveCopy) {
                            Label("Save a copy", systemImage: "square.on.square")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.bold))
                    }
                    .accessibilityLabel("Workout actions")
                    .accessibilityIdentifier("workout_actions")
                }
            }
        }
        .sheet(isPresented: $isPickingDay) {
            PlanDatePickerSheet(onPick: addToDay)
                .presentationDragIndicator(.visible)
                .parkSheetDetent($pickerHeight)
        }
    }

    private var exerciseList: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                if row.id > 0 {
                    Rectangle().fill(ParkTheme.rule).frame(height: 1)
                        .padding(.leading, 44 + ParkTheme.grid * 1.5)
                }
                PlanExerciseRow(row: row)
            }
        }
        .padding(.horizontal, ParkTheme.margin)
        .padding(.vertical, 4)
        .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private var bottomArea: some View {
        PlanBottomBar {
            if isLocked {
                PlanPrimaryButton(title: "Unlock with Pro", systemImage: "lock.fill", action: presentPaywall)
                    .accessibilityIdentifier("workout_unlock")
            } else {
                Group {
                    PlanPrimaryButton(title: "Do it today", systemImage: "play.fill", action: doItToday)
                        .accessibilityIdentifier("workout_today")
                    PlanSecondaryButton(title: "Add to another day") { isPickingDay = true }
                        .accessibilityIdentifier("workout_another_day")
                }
                .disabled(isWaitingForEntitlements)
                .opacity(isWaitingForEntitlements ? 0.5 : 1)
            }
        }
    }

    // MARK: - Actions

    private func doItToday() {
        do {
            try programService.addWorkout(workout, to: Date())
            openWorkoutToday()
        } catch {
            showFailure("Could not add the workout")
        }
    }

    private func addToDay(_ date: Date) {
        isPickingDay = false
        do {
            try programService.addWorkout(workout, to: date)
            let day = Calendar.current.isDateInToday(date) ? "today" : ProgramDaysSelection.dateText(date)
            presentToast(ToastValue(icon: Image(systemName: "checkmark.circle"), message: "Added to \(day)"))
        } catch {
            showFailure("Could not add the workout")
        }
    }

    /// The free plan keeps its limit of own workouts, as "+ New" in Plans does.
    private func saveCopy() {
        if !monetizationState.isPro && presetCount >= MonetizationConfig.freePresetLimit {
            presentPaywall()
            return
        }
        do {
            try programService.saveCopy(of: workout)
            presentToast(ToastValue(icon: Image(systemName: "checkmark.circle"), message: "Saved to my workouts"))
        } catch {
            showFailure("Could not save the copy")
        }
    }

    private func showFailure(_ message: String) {
        presentToast(ToastValue(icon: Image(systemName: "xmark.circle"), message: message))
    }
}

/// One exercise of a ready workout, as a Home plan row without progress.
private struct PlanExerciseRow: View {
    let row: PlanExerciseText.Row

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: ParkTheme.grid * 1.5) {
            StationChip(station: row.station, icon: row.icon, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                Text(row.line)
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, ParkTheme.grid)
        .accessibilityElement(children: .combine)
    }
}
