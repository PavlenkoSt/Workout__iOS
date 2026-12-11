import XCTest
@testable import Workout__iOS

final class FormValidationTests: XCTestCase {
    func testNameTrimsAndRejectsBlank() {
        XCTAssertEqual(FormValidation.name("  Pull-ups \n"), "Pull-ups")
        XCTAssertNil(FormValidation.name("   "))
        XCTAssertNil(FormValidation.name(""))
    }

    func testPositiveInt() {
        XCTAssertEqual(FormValidation.positiveInt("12"), 12)
        XCTAssertNil(FormValidation.positiveInt("0"))
        XCTAssertNil(FormValidation.positiveInt(""))
        XCTAssertNil(FormValidation.positiveInt("-3"))
        XCTAssertNil(FormValidation.positiveInt("abc"))
    }
}
