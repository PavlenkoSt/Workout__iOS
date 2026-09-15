import SwiftUI
import SafariServices

struct PaywallSheet: View {
    @ObservedObject var viewModel: MonetizationViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PaywallContent(
            state: viewModel.state,
            onClose: { dismiss() },
            onPurchase: { Task { await viewModel.purchase() } },
            onRestore: { Task { await viewModel.restore() } },
            onRetry: { Task { await viewModel.refresh() } }
        )
        .task { await viewModel.refresh() }
        // Unlocking Pro closes the paywall; the rest of the app is already unlocked.
        .onChange(of: viewModel.state.isPro) { _, isPro in
            if isPro { dismiss() }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

struct PaywallContent: View {
    @State private var legalDocument: PaywallLegalDocument?
    let state: MonetizationState
    var onClose: () -> Void
    var onPurchase: () -> Void
    var onRestore: () -> Void
    var onRetry: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header
                benefits
                if !state.isPro { price }
                if let message = state.message {
                    VStack(spacing: 10) {
                        Text(message)
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                        if state.canRetry {
                            Button("Retry", action: onRetry)
                                .disabled(state.isBusy)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityIdentifier("paywall.message")
                }
                purchaseControls
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background {
            Color(uiColor: .systemBackground)
                .overlay(alignment: .top) {
                    LinearGradient(colors: [.indigo.opacity(0.16), .clear],
                        startPoint: .top, endPoint: .bottom)
                        .frame(height: 400)
                }
                .ignoresSafeArea()
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 36)
                    .background(.regularMaterial, in: Circle())
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close paywall")
            .accessibilityIdentifier("paywall.close")
            .padding(.top, 12)
            .padding(.trailing, 16)
        }
        .tint(.indigo)
        .fullScreenCover(item: $legalDocument) { document in
            PaywallLegalBrowser(url: document.url)
                .ignoresSafeArea()
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            Image(systemName: state.isPro ? "checkmark.seal.fill" : "dumbbell.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(
                    LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 25, style: .continuous)
                )
                .shadow(color: .indigo.opacity(0.18), radius: 14, y: 8)
                .accessibilityHidden(true)
                .padding(.bottom, 6)
            Text("REPSTATION PRO")
                .font(.caption.weight(.bold))
                .tracking(2)
                .foregroundStyle(.indigo)
            Text(state.isPro ? "Pro is yours." : "More room to grow.")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("Build your routine. Track your progress.\nMake every workout count.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 22) {
            benefit("Unlimited presets", detail: "A routine for every kind of training day.", icon: "square.stack.3d.up")
            benefit("Unlimited goals", detail: "Set your next milestones without limits.", icon: "target")
            benefit("Unlimited records", detail: "Save every personal best along the way.", icon: "trophy")
            benefit("Training statistics", detail: "See the numbers behind each workout.", icon: "chart.bar.xaxis")
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26))
        .overlay {
            RoundedRectangle(cornerRadius: 26).strokeBorder(.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private func benefit(_ title: LocalizedStringKey, detail: LocalizedStringKey, icon: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.indigo)
                .frame(width: 26, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var price: some View {
        VStack(spacing: 8) {
            Text("Lifetime Pro access").font(.headline)
            if let product = state.product {
                Text(product.displayPrice)
                    .font(.largeTitle.weight(.bold))
                    .accessibilityIdentifier("paywall.price")
            } else if state.isLoading {
                ProgressView("Loading price…").padding(.vertical, 8)
            } else {
                Text("Price unavailable").foregroundStyle(.secondary)
            }
            Text("One payment. No subscription.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }

    private var purchaseControls: some View {
        VStack(spacing: 12) {
            if state.isPro {
                Button("Continue with Pro", action: onClose)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.extraLarge)
                    .buttonSizing(.flexible)
            } else {
                Button(action: onPurchase) {
                    HStack(spacing: 10) {
                        if state.isPurchasing { ProgressView().tint(.white) }
                        Text(purchaseLabel).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .disabled(!state.canPurchase)
                .accessibilityIdentifier("paywall.buy")
            }
            Text("Purchased through the App Store. Restore with the same Apple Account.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 0) {
                Button(state.isRestoring ? "Restoring…" : "Restore purchases", action: onRestore)
                    .disabled(state.isBusy)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("paywall.restore")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) { legalLinks }
                    VStack(spacing: 0) { legalLinks }
                }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder
    private var legalLinks: some View {
        Button("Privacy Policy") { legalDocument = .privacy }
            .frame(minHeight: 44)
            .accessibilityAddTraits(.isLink)
            .accessibilityIdentifier("paywall.privacy")
        Button("Terms of Use") { legalDocument = .terms }
            .frame(minHeight: 44)
            .accessibilityAddTraits(.isLink)
            .accessibilityIdentifier("paywall.terms")
    }

    private var purchaseLabel: String {
        if state.isPurchasing { return "Opening the App Store…" }
        if state.isPending { return "Payment pending" }
        if let product = state.product { return "Unlock Pro · \(product.displayPrice)" }
        return "Unlock Pro"
    }
}

private enum PaywallLegalDocument: String, Identifiable {
    case privacy, terms
    var id: String { rawValue }
    var url: URL {
        self == .privacy ? MonetizationConfig.privacyURL : MonetizationConfig.termsURL
    }
}

private struct PaywallLegalBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = .systemIndigo
        controller.dismissButtonStyle = .done
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

}

#Preview("Lifetime Pro") {
    PaywallContent(state: MonetizationState(isLoading: false,
        product: StoreProduct(id: MonetizationConfig.proProductID, displayPrice: "$4.99")),
        onClose: {}, onPurchase: {}, onRestore: {}, onRetry: {})
}

#Preview("Pro — Dark") {
    PaywallContent(state: MonetizationState(isLoading: false, isPro: true),
        onClose: {}, onPurchase: {}, onRestore: {}, onRetry: {})
        .preferredColorScheme(.dark)
}
