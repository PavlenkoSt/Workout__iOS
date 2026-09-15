import XCTest
import SwiftUI
@testable import Workout__iOS

/// Attachments support manual layout review; these are not pixel-baseline assertions.
@MainActor
final class PaywallRenderingTests: XCTestCase {
    func testPaywallLayoutAttachments() async throws {
        for (name, width, height, style, textSize) in [
            ("iPhone-light", 393.0, 852.0, UIUserInterfaceStyle.light, UIContentSizeCategory.large),
            ("iPhone-dark-large-text", 393.0, 852.0, .dark, .accessibilityExtraLarge),
            ("iPad-light", 834.0, 1194.0, .light, .large)
        ] {
            let content = PaywallContent(state: MonetizationState(isLoading: false,
                product: StoreProduct(id: MonetizationConfig.proProductID, displayPrice: "$4.99")),
                onClose: {}, onPurchase: {}, onRestore: {}, onRetry: {})
            let controller = UIHostingController(rootView: content)
            controller.overrideUserInterfaceStyle = style
            controller.traitOverrides.preferredContentSizeCategory = textSize
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
            window.rootViewController = controller
            window.isHidden = false
            controller.view.frame = window.bounds
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(250))
            attach(controller.view, name: "\(name)-top")
            let scroll = try XCTUnwrap(scrollView(in: controller.view))
            scroll.setContentOffset(CGPoint(x: 0,
                y: max(-scroll.adjustedContentInset.top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)), animated: false)
            try await Task.sleep(for: .milliseconds(100))
            attach(controller.view, name: "\(name)-footer")
            window.isHidden = true
        }
    }

    private func scrollView(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView { return scroll }
        return view.subviews.lazy.compactMap { self.scrollView(in: $0) }.first
    }

    private func attach(_ view: UIView, name: String) {
        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
