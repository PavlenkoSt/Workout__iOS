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
                            .font(ParkTheme.label(.subheadline))
                            .foregroundStyle(ParkTheme.text)
                            .multilineTextAlignment(.center)
                        if state.canRetry {
                            Button(action: onRetry) {
                                Text("Retry")
                                    .font(ParkTheme.label(.subheadline, weight: .bold))
                                    .foregroundStyle(ParkTheme.text)
                                    .frame(minHeight: ParkTheme.minTap)
                                    .padding(.horizontal, ParkTheme.margin)
                            }
                            .disabled(state.isBusy)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(ParkTheme.margin)
                    .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityIdentifier("paywall.message")
                }
                purchaseControls
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background {
            SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.speck)
                .ignoresSafeArea()
        }
        // The close button sits in its own bar above the scroll view, so the content never
        // scrolls under it.
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(ParkTheme.text)
                        .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                        .background(ParkTheme.surface, in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel("Close paywall")
                .accessibilityIdentifier("paywall.close")
            }
            .padding(.top, 12)
            .padding(.trailing, 16)
            .padding(.bottom, 4)
            .background {
                SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.speck)
            }
        }
        .fullScreenCover(item: $legalDocument) { document in
            PaywallLegalBrowser(url: document.url)
                .ignoresSafeArea()
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            Group {
                if state.isPro {
                    benefitTile(icon: "checkmark.seal.fill", station: .lime, size: 76)
                } else {
                    StationChip(station: .lime, icon: .reps, size: 76)
                }
            }
            .padding(.bottom, 6)
            Text("REP STATION PRO")
                .font(ParkTheme.label(.caption, weight: .bold))
                .tracking(2)
                .foregroundStyle(ParkTheme.secondaryText)
            Text(state.isPro ? "PRO IS YOURS." : "MORE ROOM TO GROW.")
                .font(ParkTheme.display(40))
                .foregroundStyle(ParkTheme.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("Build your routine. Track your progress.\nMake every workout count.")
                .font(ParkTheme.label(.body))
                .foregroundStyle(ParkTheme.secondaryText)
                .multilineTextAlignment(.center)
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 20) {
            benefit("All programs and workouts", detail: "4 more programs and 3 more workouts.", icon: "square.stack.3d.up.fill", station: .lime)
            benefit("Unlimited custom workouts", detail: "A routine for every kind of training day.", icon: "rectangle.stack.fill", station: .orange)
            benefit("Unlimited goals", detail: "Set your next milestones without limits.", icon: "target", station: .green)
            benefit("Unlimited records", detail: "Save every personal best along the way.", icon: "trophy.fill", station: .steel)
            benefit("Training statistics", detail: "See the numbers behind each workout.", icon: "chart.bar.fill", station: .lime)
        }
        .padding(ParkTheme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Station-coloured rounded tile with an SF Symbol in the tile's ink colour. Decorative.
    private func benefitTile(icon: String, station: StationColor, size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: size * 12 / 56, style: .continuous)
            .fill(station.fill)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: icon)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(station.onFill)
            }
            .accessibilityHidden(true)
    }

    private func benefit(_ title: LocalizedStringKey, detail: LocalizedStringKey, icon: String, station: StationColor) -> some View {
        HStack(alignment: .top, spacing: 16) {
            benefitTile(icon: icon, station: station, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(ParkTheme.label(.subheadline, weight: .bold))
                    .foregroundStyle(ParkTheme.text)
                Text(detail)
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var price: some View {
        VStack(spacing: 8) {
            Text("Lifetime Pro access")
                .font(ParkTheme.label(.headline, weight: .bold))
                .foregroundStyle(ParkTheme.text)
            if let product = state.product {
                Text(product.displayPrice)
                    .font(ParkTheme.display(44))
                    .foregroundStyle(ParkTheme.text)
                    .accessibilityIdentifier("paywall.price")
            } else if state.isLoading {
                ProgressView {
                    Text("Loading price…")
                        .font(ParkTheme.label(.subheadline))
                        .foregroundStyle(ParkTheme.secondaryText)
                }
                .padding(.vertical, 8)
            } else {
                Text("Price unavailable")
                    .font(ParkTheme.label(.body))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
            Text("One payment. No subscription.")
                .font(ParkTheme.label(.subheadline))
                .foregroundStyle(ParkTheme.secondaryText)
        }
        .multilineTextAlignment(.center)
    }

    private func slab(_ label: String, busy: Bool = false) -> some View {
        HStack(spacing: 10) {
            if busy { ProgressView().tint(ParkTheme.onInverse) }
            Text(label)
                .font(ParkTheme.label(.title3, weight: .bold))
                .foregroundStyle(ParkTheme.onInverse)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: ParkConfirmButton.height)
        .background(ParkTheme.inverse, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var purchaseControls: some View {
        VStack(spacing: 12) {
            if state.isPro {
                Button(action: onClose) { slab("Continue with Pro") }
                    .buttonStyle(.plain)
            } else {
                Button(action: onPurchase) { slab(purchaseLabel, busy: state.isPurchasing) }
                    .buttonStyle(.plain)
                    .disabled(!state.canPurchase)
                    .opacity(state.canPurchase || state.isPurchasing ? 1 : 0.5)
                    .accessibilityIdentifier("paywall.buy")
            }
            Text("Purchased through the App Store. Restore with the same Apple Account.")
                .font(ParkTheme.label(.footnote))
                .foregroundStyle(ParkTheme.secondaryText)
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
            .font(ParkTheme.label(.subheadline, weight: .semibold))
            .foregroundStyle(ParkTheme.text)
            .tint(ParkTheme.text)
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
