//
//  Goals.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftData
import SwiftUI
import Toasts
import _SwiftData_SwiftUI

enum GoalsFilter {
    case all
    case completed
    case pending
}

struct Goals: View {
    @Environment(\.presentToast) var presentToast

    @ObservedObject var viewModel: GoalsViewModel
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    /// The Anton headline. The Progress tab passes "PROGRESS".
    var title: String = "GOALS"
    /// A view under the headline (the Progress tab's Records | Goals picker).
    var accessory: AnyView? = nil

    @Query var goals: [Goal]
    @Query var records: [RecordModel]

    @State var filter: GoalsFilter = .all
    @State var goalToUpdate: Goal? = nil

    var body: some View {
        GoalsContent(
            filter: $filter,
            goalToUpdate: $goalToUpdate,
            goals: goals,
            records: records,
            monetizationState: monetizationState,
            presentPaywall: presentPaywall,
            title: title,
            accessory: accessory,
            addGoal: { result in
                viewModel.addGoal(goalSubmitResult: result)
            },
            updateGoal: { goalToUpdate, result in
                viewModel.updateGoal(
                    goalToUpdate: goalToUpdate,
                    goalSubmitResult: result
                )
            },
            deleteGoal: { goal in
                viewModel.deleteGoal(goal: goal)
            },
            moveToRecords: { goal in
                Task {
                    try await presentToast(
                        message: "Loading...",
                        task: {
                            try await viewModel.moveToRecords(goal: goal)
                        },
                        onSuccess: { result in
                            ToastValue(
                                icon: Image(systemName: "checkmark.circle"),
                                message: "Record has been added"
                            )
                        },
                        onFailure: { error in
                            ToastValue(
                                icon: Image(systemName: "xmark.circle"),
                                message: "This record already exists"
                            )
                        }
                    )
                }
            },
            saveChanges: {
                viewModel.saveChanges()
            }
        )
    }
}

struct GoalsContent: View {
    @Binding var filter: GoalsFilter
    @Binding var goalToUpdate: Goal?

    @State var isShowingSheet: Bool = false
    @State private var detentHeight: CGFloat = 0

    var goals: [Goal]
    var records: [RecordModel]
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    var title: String = "GOALS"
    var accessory: AnyView? = nil

    var addGoal: (GoalSubmitResult) -> Void = { _ in }
    var updateGoal: (Goal, GoalSubmitResult) -> Void = { _, _ in }
    var deleteGoal: (Goal) -> Void = { _ in }
    var moveToRecords: (Goal) -> Void = { _ in }
    var saveChanges: () -> Void = {}

    private var shouldGatePro: Bool {
        !monetizationState.isPro
    }

    private var filterOptions: [GoalsFilter] { [.all, .pending, .completed] }

    /// Sections to show: All gives Pending then Completed; empty ones are left out.
    private var groups: [(title: String, goals: [Goal])] {
        let pending = GoalsLogic.pending(goals)
        let completed = GoalsLogic.completed(goals)
        let all: [(title: String, goals: [Goal])]
        switch filter {
        case .all:
            all = [("Pending", pending), ("Completed", completed)]
        case .pending:
            all = [("Pending", pending)]
        case .completed:
            all = [("Completed", completed)]
        }
        return all.filter { !$0.goals.isEmpty }
    }

    private func requestMoveToRecords(_ goal: Goal) {
        if shouldGatePro
            && GoalsLogic.wouldCreateNewRecord(for: goal, records: records)
            && records.count >= MonetizationConfig.freeRecordLimit
        {
            presentPaywall()
        } else {
            moveToRecords(goal)
        }
    }

    private func edit(_ goal: Goal) {
        goalToUpdate = goal
        isShowingSheet = true
    }

    @ViewBuilder
    func contextMenuItems(for goal: Goal) -> some View {
        Button {
            edit(goal)
        } label: {
            Label("Update", systemImage: "pencil")
        }

        Button {
            requestMoveToRecords(goal)
        } label: {
            Label("Move to records", systemImage: "star")
        }.disabled(goal.status != .completed)

        Button(role: .destructive) {
            deleteGoal(goal)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func row(_ goal: Goal) -> some View {
        GoalItem(goal: goal, onGoalChanged: saveChanges)
            .listRowBackground(ParkTheme.surface)
            .listRowSeparatorTint(ParkTheme.rule)
            .contextMenu {
                contextMenuItems(for: goal)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    deleteGoal(goal)
                } label: {
                    Label("Delete", systemImage: "trash")
                }

                if goal.status == .completed {
                    Button {
                        requestMoveToRecords(goal)
                    } label: {
                        Label("Move to records", systemImage: "star.fill")
                    }
                    .tint(ParkTheme.parkGreen)
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button {
                    edit(goal)
                } label: {
                    Label("Edit", systemImage: "square.and.pencil")
                }
                .tint(ParkTheme.steelDark)
            }
    }

    private var emptyText: String {
        filter == .all
            ? "No goals yet"
            : filter == .completed
                ? "No completed goals yet"
                : "No pending goals yet"
    }

    /// Filter button in the title row: the same circle as the Records sort button.
    private var filterMenu: some View {
        Menu {
            ForEach(filterOptions, id: \.self) { option in
                Button {
                    filter = option
                } label: {
                    if filter == option {
                        Label(getGoalsFilterName(filter: option), systemImage: "checkmark")
                    } else {
                        Text(getGoalsFilterName(filter: option))
                    }
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(filter == .all ? ParkTheme.text : ParkTheme.onInverse)
                .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                // A filled circle shows that a filter hides some goals.
                .background(filter == .all ? ParkTheme.surface : ParkTheme.inverse, in: Circle())
                .overlay(Circle().strokeBorder(ParkTheme.rule, lineWidth: 1))
        }
        .accessibilityLabel("Filter goals")
        .accessibilityValue(getGoalsFilterName(filter: filter))
        .accessibilityIdentifier("goals_filter")
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: ParkTheme.margin) {
            HStack(alignment: .center, spacing: ParkTheme.grid) {
                Text(title)
                    .font(ParkTheme.display(34, relativeTo: .largeTitle))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                filterMenu
            }

            if let accessory {
                accessory
            }

            if filter != .all {
                Text("Showing \(getGoalsFilterName(filter: filter).lowercased()) goals")
                    .font(ParkTheme.label(.footnote, weight: .semibold))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
        }
    }

    private func sectionCaption(_ title: String) -> some View {
        Text(title)
            .font(ParkTheme.label(.footnote, weight: .semibold))
            .foregroundStyle(ParkTheme.secondaryText)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            SpeckleGround(
                base: ParkTheme.ground,
                speck: ParkTheme.speck,
                density: 0.06
            )
            // One flattened layer: the list scrolls over it without redrawing the speckles.
            .drawingGroup()
            .ignoresSafeArea()

            List {
                if groups.isEmpty {
                    Section {
                        Text(emptyText)
                            .font(ParkTheme.label(.headline, weight: .semibold))
                            .foregroundStyle(ParkTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, ParkTheme.grid)
                            .listRowBackground(ParkTheme.surface)
                    } header: {
                        headline
                            .textCase(nil)
                            .listRowInsets(EdgeInsets())
                            .padding(.bottom, ParkTheme.margin)
                    }
                }

                ForEach(Array(groups.enumerated()), id: \.element.title) { index, group in
                    Section {
                        ForEach(group.goals) { goal in
                            row(goal)
                        }
                    } header: {
                        // The headline sits in the first section's header, not in a row:
                        // inset-grouped rows are clipped to the section's rounded corners.
                        VStack(alignment: .leading, spacing: ParkTheme.grid) {
                            if index == 0 {
                                headline
                                    .padding(.bottom, ParkTheme.grid)
                            }
                            if filter == .all {
                                sectionCaption(group.title)
                            }
                        }
                        .textCase(nil)
                        .listRowInsets(EdgeInsets())
                        .padding(.bottom, index == 0 && filter != .all ? ParkTheme.margin : 0)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.top, ParkTheme.grid, for: .scrollContent)
            // Clearance for the add button when the list is scrolled to its end.
            .contentMargins(.bottom, ParkTheme.floatingClearance, for: .scrollContent)
            .scrollContentBackground(.hidden)

            Button {
                if shouldGatePro && goals.count >= MonetizationConfig.freeGoalLimit {
                    presentPaywall()
                } else {
                    goalToUpdate = nil
                    isShowingSheet = true
                }
            } label: {
                FloatingBtn()
            }
            .padding()

            ProIndicator(
                monetizationState: monetizationState,
                presentPaywall: presentPaywall
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding()
        }
        .sheet(isPresented: $isShowingSheet) {
            GoalSheet(
                onSubmit: { result in
                    if let goalToUpdate = goalToUpdate {
                        updateGoal(goalToUpdate, result)
                    } else {
                        addGoal(result)
                    }
                    isShowingSheet = false
                },
                goalToUpdate: goalToUpdate
            )
            .presentationDragIndicator(.visible)
            .parkSheetDetent($detentHeight)
            .onDisappear {
                goalToUpdate = nil
            }

        }
    }
}

#Preview {
    @Previewable @State var filter: GoalsFilter = .all
    @Previewable @State var goalToUpdate: Goal? = nil

    GoalsContent(
        filter: $filter,
        goalToUpdate: $goalToUpdate,
        goals: [
            Goal(name: "Test", count: 10, targetCount: 20, unit: GoalUnit.reps),
            Goal(
                name: "Test 2",
                count: 10,
                targetCount: 20,
                unit: GoalUnit.reps
            ),
            Goal(
                name: "Test 3",
                count: 10,
                targetCount: 20,
                unit: GoalUnit.reps
            ),
        ],
        records: [],
        monetizationState: MonetizationState(isLoading: false)
    )
}
