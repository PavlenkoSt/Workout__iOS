//
//  CoverStatusBar.swift
//  Workout__iOS
//

import SwiftUI
import UIKit

/// Sets the status bar text colour of the full-screen cover that contains this view.
///
/// It sets the interface style of the cover's own view controller only, so the window and
/// the Home screen under the cover keep their scheme (`preferredColorScheme` switched the
/// whole window and made Home flicker). SwiftUI content inside the cover keeps the colour
/// scheme from its environment.
struct CoverStatusBar: UIViewRepresentable {
    /// True for dark status bar text (on lime and orange), false for light text.
    let darkContent: Bool

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.isHidden = true
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.darkContent = darkContent
        view.apply()
    }

    final class ProbeView: UIView {
        var darkContent = true

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        func apply() {
            guard let cover = coverController() else { return }
            let style: UIUserInterfaceStyle = darkContent ? .light : .dark
            cover.modalPresentationCapturesStatusBarAppearance = true
            guard cover.overrideUserInterfaceStyle != style else { return }
            cover.overrideUserInterfaceStyle = style
            cover.setNeedsStatusBarAppearanceUpdate()
        }

        /// The nearest view controller up the responder chain that was itself presented.
        /// A child controller inside the cover also reports a `presentingViewController`
        /// (its parent's), so the check is that the presenter presents this very controller.
        private func coverController() -> UIViewController? {
            var responder: UIResponder? = next
            while let current = responder {
                if let controller = current as? UIViewController,
                   controller.presentingViewController?.presentedViewController === controller {
                    return controller
                }
                responder = current.next
            }
            return nil
        }
    }
}
