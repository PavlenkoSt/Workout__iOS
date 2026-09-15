import Foundation

struct StoreProduct: Equatable, Sendable {
    let id: String
    let displayPrice: String
}

struct StoreTransaction: Sendable {
    let id: UInt64
    let productID: String
    let isVerified: Bool
    let isRevoked: Bool
}

enum StorePurchaseResult {
    case success(StoreTransaction)
    case pending
    case cancelled
}

@MainActor
protocol StoreBillingRepository {
    var updates: AsyncStream<StoreTransaction> { get }
    func loadProduct() async throws -> StoreProduct
    func currentEntitlements() async throws -> [StoreTransaction]
    func purchase() async throws -> StorePurchaseResult
    func sync() async throws
    func finish(transactionID: UInt64) async
}
