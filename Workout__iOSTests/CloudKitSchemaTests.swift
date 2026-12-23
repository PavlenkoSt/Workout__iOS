import XCTest
import SwiftData
@testable import Workout__iOS

/// CloudKit-backed SwiftData stores reject unique constraints, non-optional relationships,
/// and non-optional attributes without a default. These tests keep the schema inside those rules.
@MainActor
final class CloudKitSchemaTests: XCTestCase {
    private var schema: Schema { Schema(AppSchema.models) }

    func test_schemaHasAllNineModels() {
        XCTAssertEqual(Set(schema.entities.map(\.name)), [
            "TrainingDay", "TrainingExercise", "SetLog", "Goal", "RecordModel",
            "Preset", "PresetExercise", "GtgPlan", "GtgSet",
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
            for relationship in entity.relationships where relationship.isToOneRelationship {
                XCTAssertTrue(relationship.isOptional,
                              "\(entity.name).\(relationship.name) is a non-optional to-one relationship")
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

    func test_everyAttributeIsOptionalOrDefaulted() {
        for entity in schema.entities {
            for attribute in entity.attributes where !attribute.isOptional {
                XCTAssertNotNil(attribute.defaultValue,
                                "\(entity.name).\(attribute.name) is non-optional without a default")
            }
        }
    }
}
