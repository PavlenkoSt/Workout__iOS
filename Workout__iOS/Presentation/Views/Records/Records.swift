//
//  Goals.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftUI
import _SwiftData_SwiftUI

struct Records: View {
    @ObservedObject var viewModel: RecordsViewModel
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    /// The Anton headline. The Progress tab passes "PROGRESS".
    var title: String = "RECORDS"
    /// A view under the headline (the Progress tab's Records | Goals picker).
    var accessory: AnyView? = nil

    @Query var records: [RecordModel]

    @State var sort: RecordsSorting = RecordsSorting(
        field: FieldsSort.date,
        order: SortDirection.desc
    )

    @State var recordToUpdate: RecordModel? = nil

    var sortedRecords: [RecordModel] {
        RecordsSorting.sorted(records, by: sort)
    }

    var body: some View {
        RecordsContent(
            records: sortedRecords,
            sort: $sort,
            recordToUpdate: $recordToUpdate,
            monetizationState: monetizationState,
            presentPaywall: presentPaywall,
            title: title,
            accessory: accessory,
            addRecord: { record in
                viewModel.addRecord(record)
            },
            updateRecord: { recordToUpdate, formResult in
                viewModel.updateRecord(
                    recordToUpdate: recordToUpdate,
                    submitedForm: formResult
                )
            },
            deleteExercise: { record in
                viewModel.deleteRecord(record)
            }
        )
    }
}

struct RecordsContent: View {
    var records: [RecordModel]

    @Binding var sort: RecordsSorting
    @Binding var recordToUpdate: RecordModel?

    @State var isShowingSheet: Bool = false
    @State private var detentHeight: CGFloat = 0
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    var title: String = "RECORDS"
    var accessory: AnyView? = nil

    var addRecord: (RecordModel) -> Void = { _ in }
    var updateRecord: (RecordModel, RecordSubmitResult) -> Void = { _, _ in }
    var deleteExercise: (RecordModel) -> Void = { _ in }

    private var shouldGatePro: Bool {
        !monetizationState.isPro
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func sortBy(_ field: FieldsSort) {
        if reduceMotion {
            sort = sort.toggled(field: field)
        } else {
            withAnimation { sort = sort.toggled(field: field) }
        }
    }

    private func sortItem(_ title: String, field: FieldsSort) -> some View {
        Button {
            sortBy(field)
        } label: {
            if sort.field == field {
                Label {
                    Text(title)
                    Text(sort.order == .asc ? "Ascending" : "Descending")
                } icon: {
                    Image(systemName: "checkmark")
                }
            } else {
                Text(title)
            }
        }
    }

    private var sortMenu: some View {
        Menu {
            sortItem("Exercise", field: .exercise)
            sortItem("Result", field: .count)
            sortItem("Date", field: .date)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ParkTheme.text)
                .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                .background(ParkTheme.surface, in: Circle())
                .overlay(Circle().strokeBorder(ParkTheme.rule, lineWidth: 1))
        }
        .accessibilityLabel("Sort records")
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
                sortMenu
            }
            if let accessory {
                accessory
            }
        }
    }

    private func row(_ record: RecordModel) -> some View {
        RecordItem(record: record)
            .listRowBackground(ParkTheme.surface)
            .listRowSeparatorTint(ParkTheme.rule)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    deleteExercise(record)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button {
                    recordToUpdate = record
                    isShowingSheet = true
                } label: {
                    Label("Edit", systemImage: "square.and.pencil")
                }
                .tint(ParkTheme.steelDark)
            }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            SpeckleGround(
                base: ParkTheme.ground,
                speck: ParkTheme.speck,
                density: 0.06
            )
            .drawingGroup()
            .ignoresSafeArea()

            List {
                Section {
                    if records.isEmpty {
                        Text("No records yet")
                            .font(ParkTheme.label(.headline, weight: .semibold))
                            .foregroundStyle(ParkTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, ParkTheme.grid)
                            .listRowBackground(ParkTheme.surface)
                    } else {
                        ForEach(records, id: \.id) { record in
                            row(record)
                        }
                    }
                } header: {
                    headline
                        .textCase(nil)
                        .listRowInsets(EdgeInsets())
                        .padding(.bottom, ParkTheme.margin)
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.top, ParkTheme.grid, for: .scrollContent)
            .contentMargins(.bottom, ParkTheme.floatingClearance, for: .scrollContent)
            .scrollContentBackground(.hidden)

            Button {
                if shouldGatePro && records.count >= MonetizationConfig.freeRecordLimit {
                    presentPaywall()
                } else {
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
        }.sheet(isPresented: $isShowingSheet) {
            RecordSheet(
                onSubmit: { result in
                    if let recordToUpdate = self.recordToUpdate {
                        self.updateRecord(recordToUpdate, result)
                    } else {
                        self.addRecord(
                            RecordModel(
                                exercise: result.exercise,
                                count: result.count,
                                unit: result.units,
                                date: Date()
                            )
                        )
                    }
                    isShowingSheet = false
                },
                recordToUpdate: recordToUpdate
            )
            .presentationDragIndicator(.visible)
            .parkSheetDetent($detentHeight)
            .onDisappear {
                recordToUpdate = nil
            }

        }
    }
}

#Preview {
    @Previewable @State var sort: RecordsSorting = .init(
        field: .exercise,
        order: .desc
    )
    @Previewable @State var recordToUpdate: RecordModel? = nil

    RecordsContent(
        records: [
            RecordModel(
                exercise: "Pull ups",
                count: 10,
                unit: RecordUnit.reps,
                date: Date()
            ),
            RecordModel(
                exercise: "Push ups",
                count: 20,
                unit: RecordUnit.reps,
                date: Date()
            ),
        ],
        sort: $sort,
        recordToUpdate: $recordToUpdate,
        monetizationState: MonetizationState(isLoading: false)
    )
}
