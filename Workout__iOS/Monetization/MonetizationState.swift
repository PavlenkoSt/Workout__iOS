struct MonetizationState {
    var isLoading = true
    var isPro = false
    var isPurchasing = false
    var isRestoring = false
    var isPending = false
    var product: StoreProduct?
    var message: String?
    var canRetry = false

    var isBusy: Bool { isLoading || isPurchasing || isRestoring }
    var canPurchase: Bool { !isBusy && !isPro && !isPending && product != nil }
}
