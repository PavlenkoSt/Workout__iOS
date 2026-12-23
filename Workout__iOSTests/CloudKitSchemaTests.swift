import XCTest
import SwiftData
@testable import Workout__iOS

/// CloudKit-backed SwiftData stores reject unique constraints, non-optional relationships,
/// and non-optional attributes without a default. These tests keep the schema inside those rules.
@MainActor
final class CloudKitSchemaTests: XCTestCase {
    private var schema: Schema { Schema(AppSchema.models) }

    func test_schemaHasAllTenModels() {
        XCTAssertEqual(Set(schema.entities.map(\.name)), [
            "TrainingDay", "TrainingExercise", "SetLog", "Goal", "RecordModel",
            "Preset", "PresetExercise", "GtgPlan", "GtgSet", "ProgramEnrollment",
        ])
    }

    func test_noEntityHasUniqueAttributes() {
        for entity in schema.entities {
            for attribute in entity.attributes {
                XCTAssertFalse(attribute.options.contains(.unique),
                               "\(entity.name).\(attribute.name) is unique")
            }
        }
    }

    func test_allRelationshipsAreOptional() {
        for entity in schema.entities {
            for relationship in entity.relationships {
                XCTAssertTrue(relationship.isOptional,
                              "\(entity.name).\(relationship.name) is a non-optional relationship")
            }
        }
    }

    func test_knownToOneRelationshipsAreOptional() {
        let expected: [String: String] = [
            "TrainingExercise": "trainingDay",
            "PresetExercise": "preset",
            "SetLog": "exercise",
            "GtgSet": "plan",
        ]
        for (entityName, relationshipName) in expected {
            let entity = schema.entities.first { $0.name == entityName }
            let relationship = entity?.relationships.first { $0.name == relationshipName }
            XCTAssertNotNil(relationship, "\(entityName).\(relationshipName) is missing")
            XCTAssertEqual(relationship?.isOptional, true, "\(entityName).\(relationshipName) is not optional")
        }
    }

    /// The to-many relationships were renamed in Swift (`exercisesStore` etc.) to become optional;
    /// `originalName` keeps the mapping to the old store name so existing stores migrate.
    func test_renamedToManyRelationshipsKeepTheirStoreNames() {
        let expected: [String: (name: String, originalName: String)] = [
            "TrainingDay": ("exercisesStore", "exercises"),
            "Preset": ("exercisesStore", "exercises"),
            "TrainingExercise": ("setLogsStore", "setLogs"),
            "GtgPlan": ("setsStore", "sets"),
        ]
        for (entityName, names) in expected {
            let entity = schema.entities.first { $0.name == entityName }
            let relationship = entity?.relationships.first { $0.name == names.name }
            XCTAssertNotNil(relationship, "\(entityName).\(names.name) is missing")
            XCTAssertEqual(relationship?.originalName, names.originalName)
            XCTAssertEqual(relationship?.isToOneRelationship, false)
        }
    }

    func test_everyAttributeIsOptionalOrDefaulted() {
        for entity in schema.entities {
            for attribute in entity.attributes where !attribute.isOptional {
                XCTAssertNotNil(attribute.defaultValue,
                                "\(entity.name).\(attribute.name) is non-optional without a default")
            }
        }
    }

    /// A synced day delete must not delete exercises on other devices (see `StoreMerger`).
    func test_trainingDayExercises_deleteRuleIsNullify() {
        let entity = schema.entities.first { $0.name == "TrainingDay" }
        let relationship = entity?.relationships.first { $0.name == "exercisesStore" }
        XCTAssertNotNil(relationship)
        XCTAssertEqual(relationship?.deleteRule, .nullify)
    }
}
