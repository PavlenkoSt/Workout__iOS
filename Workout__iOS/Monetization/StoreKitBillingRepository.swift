import Foundation
import StoreKit

@MainActor
final class StoreKitBillingRepository: StoreBillingRepository {
    let updates: AsyncStream<StoreTransaction>
    private let continuation: AsyncStream<StoreTransaction>.Continuation
    private var listener: Task<Void, Never>?
    private var product: Product?
    private var transactions: [UInt64: StoreKit.Transaction] = [:]

    init() {
        (updates, continuation) = AsyncStream.makeStream()
        listener = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { break }
                guard let self else { break }
                if let transaction = self.record(result) {
                    self.continuation.yield(transaction)
                }
            }
        }
    }

    deinit {
        listener?.cancel()
        continuation.finish()
    }

    func loadProduct() async throws -> StoreProduct {
        let products = try await Product.products(for: [MonetizationConfig.proProductID])
        guard let product = products.first(where: {
            $0.id == MonetizationConfig.proProductID && $0.type == .nonConsumable
        }) else {
            self.product = nil
            throw BillingError.productUnavailable
        }
        self.product = product
        return StoreProduct(id: product.id, displayPrice: product.displayPrice)
    }

    func currentEntitlements() async throws -> [StoreTransaction] {
        var entitlements: [StoreTransaction] = []
        // StoreKit includes cached, signed entitlements when offline. Do not replace this
        // with a UserDefaults flag or call sync() during ordinary app launches.
        for await result in StoreKit.Transaction.currentEntitlements {
            try Task.checkCancellation()
            if let transaction = record(result) { entitlements.append(transaction) }
        }
        return entitlements
    }

    func purchase() async throws -> StorePurchaseResult {
        guard let product else { throw BillingError.productUnavailable }
        switch try await product.purchase() {
        case .success(let result):
            guard let transaction = record(result) else { throw BillingError.unexpectedProduct }
            return .success(transaction)
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            throw BillingError.unknownResult
        }
    }

    func sync() async throws { try await AppStore.sync() }

    func finish(transactionID: UInt64) async {
        guard let transaction = transactions[transactionID] else { return }
        await transaction.finish()
        transactions.removeValue(forKey: transactionID)
    }

    private func record(_ result: VerificationResult<StoreKit.Transaction>) -> StoreTransaction? {
        let transaction: StoreKit.Transaction
        let verified: Bool
        switch result {
        case .verified(let value):
            transaction = value
            verified = value.productType == .nonConsumable
            #if DEBUG
            if value.productID == MonetizationConfig.proProductID {
                print("[StoreKit] Verified Pro entitlement; environment=\(value.environment.rawValue); revoked=\(value.revocationDate != nil)")
            }
            #endif
        case .unverified(let value, _):
            transaction = value
            verified = false
        }
        guard transaction.productID == MonetizationConfig.proProductID else { return nil }
        if verified { transactions[transaction.id] = transaction }
        return StoreTransaction(id: transaction.id, productID: transaction.productID,
            isVerified: verified, isRevoked: transaction.revocationDate != nil)
    }
}

private enum BillingError: LocalizedError {
    case productUnavailable, unexpectedProduct, unknownResult

    var errorDescription: String? {
        switch self {
        case .productUnavailable:
            "Pro is currently unavailable in the App Store. Please try again later."
        case .unexpectedProduct:
            "The App Store returned an unexpected purchase. Please try restoring your purchases."
        case .unknownResult:
            "The App Store could not complete this purchase. Please try again."
        }
    }
}
