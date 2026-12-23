import Combine
import Foundation

@MainActor
final class MonetizationViewModel: ObservableObject {
    @Published private(set) var state = MonetizationState()

    private let billingRepository: any StoreBillingRepository
    private var observationTask: Task<Void, Never>?
    private var refreshing = false
    private var entitlementRevision = 0
    private var finishedTransactions: Set<UInt64> = []

    convenience init() {
        self.init(billingRepository: StoreKitBillingRepository())
    }

    init(billingRepository: any StoreBillingRepository) {
        self.billingRepository = billingRepository
        let updates = billingRepository.updates
        observationTask = Task { [weak self] in
            for await transaction in updates {
                guard !Task.isCancelled else { break }
                await self?.apply(transaction)
            }
        }
    }

    deinit { observationTask?.cancel() }

    func refresh() async {
        guard !refreshing, !state.isRestoring else { return }
        refreshing = true
        state.isLoading = true
        clearMessage()
        defer {
            refreshing = false
            state.isLoading = false
        }

        do {
            try await refreshEntitlements()
        } catch is CancellationError {
            return
        } catch {
            showError(error)
        }
        state.hasCheckedEntitlements = true
        // Ownership is independent of whether Apple's product/price service is reachable.
        do {
            state.product = try await billingRepository.loadProduct()
        } catch is CancellationError {
            return
        } catch {
            state.product = nil
            if state.message == nil { showError(error) }
        }
    }

    func purchase() async {
        guard state.canPurchase, let displayedProduct = state.product else { return }
        state.isPurchasing = true
        clearMessage()
        defer { state.isPurchasing = false }

        do {
            let freshProduct = try await billingRepository.loadProduct()
            state.product = freshProduct
            guard !state.isPro else { return }
            guard freshProduct == displayedProduct else {
                state.message = "The price has changed. Review the updated price and tap Unlock Pro again."
                return
            }
            switch try await billingRepository.purchase() {
            case .success(let transaction):
                await apply(transaction)
            case .pending:
                guard !state.isPro else { return }
                // Approval arrives through Transaction.updates, even after this sheet closes.
                state.isPending = true
                state.message = "Your purchase is awaiting approval. Pro will unlock when the App Store confirms it. You can check again with Restore purchases."
            case .cancelled:
                if !state.isPro { state.message = "Purchase cancelled." }
            }
        } catch is CancellationError {
            return
        } catch {
            showError(error)
        }
    }

    func restore() async {
        guard !state.isRestoring, !state.isPurchasing, !refreshing else { return }
        state.isRestoring = true
        clearMessage()
        defer {
            state.isRestoring = false
            state.isLoading = false
        }
        do {
            // Only an explicit user action should trigger Apple's authentication prompt.
            try await billingRepository.sync()
            try await refreshEntitlements()
            state.hasCheckedEntitlements = true
            state.isPending = false
            state.message = state.isPro ? "Purchase restored." : "No Pro purchase found for this Apple Account."
        } catch is CancellationError {
            return
        } catch {
            showError(error)
        }
    }

    private func refreshEntitlements() async throws {
        let revision = entitlementRevision
        let transactions = try await billingRepository.currentEntitlements()
        // A purchase/refund update can arrive while this asynchronous snapshot is loading.
        guard revision == entitlementRevision else { return }
        let matching = transactions.filter { $0.productID == MonetizationConfig.proProductID }
        let verified = matching.filter(\.isVerified)
        state.isPro = verified.contains { !$0.isRevoked }
        if state.isPro { state.isPending = false }
        if !state.isPro && matching.contains(where: { !$0.isVerified }) {
            throw VerificationError.unverified
        }
        for transaction in verified { await finishOnce(transaction) }
    }

    private func apply(_ transaction: StoreTransaction) async {
        guard transaction.productID == MonetizationConfig.proProductID else { return }
        entitlementRevision += 1
        guard transaction.isVerified else {
            // Never grant access or finish a transaction that StoreKit couldn't verify.
            state.isPro = false
            showError(VerificationError.unverified)
            return
        }
        state.isPro = !transaction.isRevoked
        state.hasCheckedEntitlements = true
        state.isPending = false
        clearMessage()
        if transaction.isRevoked { state.message = "This Pro purchase is no longer active." }
        // Deliver/revoke access first, then tell StoreKit the transaction was handled.
        await finishOnce(transaction)
    }

    private func finishOnce(_ transaction: StoreTransaction) async {
        guard finishedTransactions.insert(transaction.id).inserted else { return }
        await billingRepository.finish(transactionID: transaction.id)
    }

    private func clearMessage() {
        state.message = nil
        state.canRetry = false
    }

    private func showError(_ error: Error) {
        state.message = error.localizedDescription
        state.canRetry = true
    }
}

private enum VerificationError: LocalizedError {
    case unverified
    var errorDescription: String? {
        "The App Store purchase could not be verified. Reconnect and try Restore purchases."
    }
}
