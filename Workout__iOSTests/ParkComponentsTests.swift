import XCTest
import SwiftUI
import UIKit
@testable import Workout__iOS

@MainActor
final class ParkComponentsTests: XCTestCase {
    func testEveryPictogramHasAnAsset() {
        for pictogram in Pictogram.allCases {
            let image = UIImage(named: pictogram.assetName)
            XCTAssertNotNil(image, "missing asset \(pictogram.assetName)")
            XCTAssertEqual(image?.renderingMode, .alwaysTemplate, "\(pictogram.assetName) must be a template image")
        }
    }

    func testChalkStrokeJitterIsDeterministic() {
        let geometry = (CGPoint(x: 2, y: 1), CGPoint(x: 2, y: 21))
        let rect = CGRect(x: 0, y: 0, width: 40, height: 22)
        let first = ChalkStroke(geometry: geometry, seed: 3).path(in: rect)
        let second = ChalkStroke(geometry: geometry, seed: 3).path(in: rect)
        let other = ChalkStroke(geometry: geometry, seed: 4).path(in: rect)
        XCTAssertEqual(first.description, second.description)
        XCTAssertNotEqual(first.description, other.description)
    }

    func testEmptyLadderHasNoSize() {
        let host = UIHostingController(rootView: SteelLadderBar(steps: [], currentIndex: nil, station: .lime))
        let size = host.sizeThatFits(in: CGSize(width: 390, height: 400))
        XCTAssertEqual(size, .zero)
    }

    func testEmptyTallyHasNoSize() {
        let host = UIHostingController(rootView: ChalkTally(done: 0, total: 0, color: .black))
        let size = host.sizeThatFits(in: CGSize(width: 390, height: 400))
        XCTAssertEqual(size, .zero)
    }
}
