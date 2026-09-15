import XCTest
import StoreKit
import StoreKitTest
@testable import Workout__iOS

@MainActor
final class StoreKitIntegrationTests: XCTestCase {
    private func session() async throws -> SKTestSession {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "RepStation", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        // This StoreKitTest-only purchase cannot charge an Apple Account. Confirm
        // the local test service works before invoking the app's checkout API.
        let probe = try await session.buyProduct(identifier: MonetizationConfig.proProductID)
        await probe.finish()
        session.clearTransactions()
        return session
    }

    func testPurchaseUsesVerifiedStoreKitTransactionAndFinishes() async throws {
        let session = try await session()
        defer { session.clearTransactions() }
        let model = MonetizationViewModel(billingRepository: StoreKitBillingRepository())
        await model.refresh()
        XCTAssertEqual(model.state.product?.id, "com.stanislav_pav.repstation.pro")
        XCTAssertNotNil(model.state.product?.displayPrice)
        await model.purchase()
        XCTAssertTrue(model.state.isPro, model.state.message ?? "Purchase did not unlock")
        var unfinished: [UInt64] = []
        for await result in StoreKit.Transaction.unfinished {
            if case .verified(let transaction) = result,
               transaction.productID == "com.stanislav_pav.repstation.pro" {
                unfinished.append(transaction.id)
            }
        }
        XCTAssertTrue(unfinished.isEmpty, "Delivered transactions must be finished")
    }

    func testExistingPurchaseRestoresInNewRepository() async throws {
        let session = try await session()
        defer { session.clearTransactions() }
        let transaction = try await session.buyProduct(identifier: "com.stanislav_pav.repstation.pro")
        await transaction.finish()
        let model = MonetizationViewModel(billingRepository: StoreKitBillingRepository())
        await model.refresh()
        XCTAssertTrue(model.state.isPro)
    }

    func testRefundRemovesAccessThroughTransactionListener() async throws {
        let session = try await session()
        defer { session.clearTransactions() }
        let model = MonetizationViewModel(billingRepository: StoreKitBillingRepository())
        await model.refresh()
        await model.purchase()
        XCTAssertTrue(model.state.isPro)
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: transaction.identifier)
        for _ in 0..<100 where model.state.isPro {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertFalse(model.state.isPro)
    }

    func testAskToBuyApprovalUnlocksThroughTransactionListener() async throws {
        let session = try await session()
        defer { session.clearTransactions() }
        session.askToBuyEnabled = true
        let model = MonetizationViewModel(billingRepository: StoreKitBillingRepository())
        await model.refresh()
        await model.purchase()
        XCTAssertTrue(model.state.isPending)
        XCTAssertFalse(model.state.isPro)
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: transaction.identifier)
        for _ in 0..<100 where !model.state.isPro {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(model.state.isPro)
        XCTAssertFalse(model.state.isPending)
    }
}
