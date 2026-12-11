//
//  RecordsSort.swift
//  Workout__iOS
//

import Foundation

enum SortDirection {
    case asc
    case desc
}

enum FieldsSort {
    case exercise
    case count
    case date
}

struct RecordsSorting: Equatable {
    var field: FieldsSort
    var order: SortDirection

    /// The same field flips the order. A new field starts descending.
    func toggled(field newField: FieldsSort) -> RecordsSorting {
        if field == newField {
            return RecordsSorting(field: field, order: order == .asc ? .desc : .asc)
        }
        return RecordsSorting(field: newField, order: .desc)
    }

    static func sorted(_ records: [RecordModel], by sort: RecordsSorting) -> [RecordModel] {
        records.sorted { first, second in
            let ascending: Bool
            let descending: Bool
            switch sort.field {
            case .exercise:
                ascending = first.exercise < second.exercise
                descending = first.exercise > second.exercise
            case .count:
                ascending = first.count < second.count
                descending = first.count > second.count
            case .date:
                ascending = first.date < second.date
                descending = first.date > second.date
            }
            return sort.order == .asc ? ascending : descending
        }
    }
}
