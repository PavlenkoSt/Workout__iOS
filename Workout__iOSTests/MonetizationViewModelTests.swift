import XCTest
@testable import Workout__iOS

@MainActor
final class MonetizationViewModelTests: XCTestCase {
    private let productID = "com.stanislav_pav.repstation.pro"

    private func transaction(verified: Bool = true, revoked: Bool = false,
                             productID: String = "com.stanislav_pav.repstation.pro") -> StoreTransaction {
        StoreTransaction(id: 42, productID: productID, isVerified: verified, isRevoked: revoked)
    }

    func testEntitlementCheck_isMarkedDoneBeforeTheProductLoads() async {
        let store = FakeStore()
        store.entitlements = [transaction()]
        let model = MonetizationViewModel(billingRepository: store)
        XCTAssertFalse(model.state.hasCheckedEntitlements)
        var checkedAtProductLoad: Bool?
        store.beforeProductResult = { checkedAtProductLoad = model.state.hasCheckedEntitlements }
        await model.refresh()
        XCTAssertEqual(checkedAtProductLoad, true)
        XCTAssertTrue(model.state.hasCheckedEntitlements)
        XCTAssertTrue(model.state.isPro)
    }

    func testFailedEntitlementCheck_stillCountsAsChecked() async {
        let store = FakeStore()
        store.entitlementError = URLError(.notConnectedToInternet)
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        XCTAssertTrue(model.state.hasCheckedEntitlements)
        XCTAssertFalse(model.state.isPro)
    }

    func testVerifiedPurchaseUnlocksAndFinishes() async {
        let store = FakeStore()
        store.purchaseResult = .success(transaction())
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        await model.purchase()
        XCTAssertTrue(model.state.isPro)
        XCTAssertEqual(store.finished, [42])
    }

    func testUnverifiedPurchaseNeverUnlocksOrFinishes() async {
        let store = FakeStore()
        store.purchaseResult = .success(transaction(verified: false))
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        await model.purchase()
        XCTAssertFalse(model.state.isPro)
        XCTAssertTrue(store.finished.isEmpty)
        XCTAssertNotNil(model.state.message)
    }

    func testRevokedPurchaseDoesNotUnlock() async {
        let store = FakeStore()
        store.entitlements = [transaction(revoked: true)]
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        XCTAssertFalse(model.state.isPro)
    }

    func testUnrelatedProductDoesNotUnlock() async {
        let store = FakeStore()
        store.entitlements = [transaction(productID: "other")]
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        XCTAssertFalse(model.state.isPro)
        XCTAssertTrue(store.finished.isEmpty)
    }

    func testPendingDoesNotUnlock() async {
        let store = FakeStore()
        store.purchaseResult = .pending
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        await model.purchase()
        XCTAssertFalse(model.state.isPro)
        XCTAssertTrue(model.state.isPending)
        XCTAssertFalse(model.state.isPurchasing)
    }

    func testCancelledPurchaseCanBeRetried() async {
        let store = FakeStore()
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        await model.purchase()
        await model.purchase()
        XCTAssertEqual(store.purchaseCount, 2)
        XCTAssertFalse(model.state.isPro)
        XCTAssertFalse(model.state.isPurchasing)
    }

    func testRestoreQueriesAppleAndUnlocks() async {
        let store = FakeStore()
        store.entitlements = [transaction()]
        let model = MonetizationViewModel(billingRepository: store)
        await model.restore()
        XCTAssertEqual(store.syncCount, 1)
        XCTAssertTrue(model.state.isPro)
    }

    func testPriceFailureDoesNotPreventRestoration() async {
        let store = FakeStore()
        store.entitlements = [transaction()]
        store.productError = TestError.offline
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        XCTAssertTrue(model.state.isPro)
        XCTAssertNil(model.state.product)
    }

    func testQueryFailurePreservesVerifiedAccess() async {
        let store = FakeStore()
        store.entitlements = [transaction()]
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        store.entitlementError = TestError.offline
        await model.refresh()
        XCTAssertTrue(model.state.isPro)
    }

    func testEmptyEntitlementsRemoveAccess() async {
        let store = FakeStore()
        store.entitlements = [transaction()]
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        store.entitlements = []
        await model.refresh()
        XCTAssertFalse(model.state.isPro)
    }

    func testChangedPriceRequiresAnotherTap() async {
        let store = FakeStore()
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        store.product = StoreProduct(id: productID, displayPrice: "$6.99")
        await model.purchase()
        XCTAssertEqual(store.purchaseCount, 0)
        XCTAssertEqual(model.state.product?.displayPrice, "$6.99")
        XCTAssertFalse(model.state.isPurchasing)
    }

    func testPurchaseErrorAllowsRetry() async {
        let store = FakeStore()
        store.purchaseError = TestError.offline
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        await model.purchase()
        XCTAssertFalse(model.state.isPurchasing)
        XCTAssertTrue(model.state.canRetry)
    }

    func testApprovalBeforePendingResultKeepsProWithoutPendingMessage() async {
        let store = FakeStore()
        store.purchaseResult = .pending
        let approved = transaction()
        store.beforePurchaseResult = {
            store.continuation.yield(approved)
            for _ in 0..<100 where store.finished.isEmpty { await Task.yield() }
        }
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        await model.purchase()
        XCTAssertTrue(model.state.isPro)
        XCTAssertFalse(model.state.isPending)
        XCTAssertNil(model.state.message)
    }

    func testStaleEntitlementSnapshotDoesNotOverwriteNewApproval() async {
        let store = FakeStore()
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        let approved = transaction()
        store.beforeEntitlementsResult = {
            store.continuation.yield(approved)
            for _ in 0..<100 where store.finished.isEmpty { await Task.yield() }
        }
        await model.refresh()
        XCTAssertTrue(model.state.isPro)
    }

    func testApprovedPendingTransactionUnlocksThroughListener() async {
        let store = FakeStore()
        store.purchaseResult = .pending
        let model = MonetizationViewModel(billingRepository: store)
        await model.refresh()
        await model.purchase()
        store.continuation.yield(transaction())
        for _ in 0..<100 where !model.state.isPro { await Task.yield() }
        XCTAssertTrue(model.state.isPro)
        XCTAssertFalse(model.state.isPending)
    }
}

private enum TestError: Error { case offline }

@MainActor
private final class FakeStore: StoreBillingRepository {
    var product = StoreProduct(id: "com.stanislav_pav.repstation.pro", displayPrice: "$4.99")
    var entitlements: [StoreTransaction] = []
    var purchaseResult: StorePurchaseResult = .cancelled
    var productError: Error?
    var entitlementError: Error?
    var purchaseError: Error?
    var beforePurchaseResult: (() async -> Void)?
    var beforeEntitlementsResult: (() async -> Void)?
    var beforeProductResult: (() -> Void)?
    var purchaseCount = 0
    var syncCount = 0
    var finished: [UInt64] = []
    let updates: AsyncStream<StoreTransaction>
    let continuation: AsyncStream<StoreTransaction>.Continuation

    init() { (updates, continuation) = AsyncStream.makeStream() }
    func loadProduct() async throws -> StoreProduct {
        beforeProductResult?()
        if let productError { throw productError }
        return product
    }
    func currentEntitlements() async throws -> [StoreTransaction] {
        if let entitlementError { throw entitlementError }
        let snapshot = entitlements
        await beforeEntitlementsResult?()
        return snapshot
    }
    func purchase() async throws -> StorePurchaseResult {
        purchaseCount += 1
        if let purchaseError { throw purchaseError }
        await beforePurchaseResult?()
        return purchaseResult
    }
    func sync() async throws { syncCount += 1 }
    func finish(transactionID: UInt64) async { finished.append(transactionID) }
}
