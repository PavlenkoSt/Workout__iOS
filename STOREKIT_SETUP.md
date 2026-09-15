# Direct StoreKit purchases

RepStation's iOS app uses StoreKit 2 directly for one lifetime **non-consumable** product:
`com.stanislav_pav.repstation.pro`.
The app bundle ID remains `com.stanislav-pav.repstation` (the hyphen is intentional;
it is independent of the product identifier).

The SwiftUI paywall replaces RevenueCat's remote `PaywallView`. It includes live App Store
pricing, the four Pro benefits, purchase/restore controls, and the existing privacy and
terms URLs in an in-app Safari browser. The Pro badge remains available after purchase
for restore and legal information. No RevenueCat configuration or credentials are required.

## App Store Connect

Keep the existing app and product. Confirm the product is a non-consumable with pricing,
availability, and localization configured. Paid Apps agreements, tax, and banking setup
must be complete. No subscription or consumable product should use this product ID.

Existing App Store purchases of this product are restored from Apple's transaction history.
RevenueCat-only promotional grants are not App Store purchases and need separate handling
if any were issued. The old local RevenueCat access flag is no longer an authority for Pro;
StoreKit's verified current entitlements determine access, including on offline launches.

## Local Xcode testing

Select the **Workout__iOS StoreKit** scheme and an iPhone simulator, then Run.
This separate scheme uses `StoreKit/RepStation.storekit`. Its $4.99 price is example test
data, independent of App Store Connect. It never charges real money and does not apply
to archives or the normal scheme.

1. Open Pro and check the price and all benefits.
2. Buy and confirm the Apple test payment sheet. Pro should unlock immediately.
3. Close/reopen the app: Pro remains available through StoreKit's cached verified transactions.
4. Use Xcode's transaction manager to refund/revoke and verify access is removed.
5. Enable Ask to Buy in the StoreKit test settings; remain free while pending, then approve
   the transaction in the transaction manager and check that Pro unlocks.
6. Cancel a purchase and confirm the button can be used again.
7. Check Restore purchases and both legal links, including large text and dark mode.

## Sandbox and TestFlight

Use the normal **Workout__iOS** scheme (StoreKit Configuration: None) for a real product
lookup. Test a signed device build with a Sandbox Apple Account, or upload a signed archive
to TestFlight. The regular App Store Connect product determines the price and availability.
If you previously ran the local StoreKit scheme on this device, switch to the normal scheme
and Run from Xcode once. Merely reinstalling/relaunching over USB can leave the device's
local StoreKit configuration active. Debug logs identify verified entitlements as `Xcode`,
`Sandbox`, or `Production`; use `Sandbox` for this check.

Test successful/cancelled/pending purchase, restore on another installation using the same
Apple Account, offline relaunch, and refund/revocation before production rollout.

Restore explicitly calls `AppStore.sync()` and may prompt for Apple Account authentication.
Normal startup/resume only reads verified current entitlements and loads the product.
A transaction update listener handles approvals, purchases on other devices, and refunds.
Only verified matching non-consumable transactions can unlock access. Transactions are
finished after access has been updated. Product-price errors cannot prevent restoration.

The implementation uses Apple's on-device StoreKit verification. No custom purchase server
is required for these local app features. App Store purchases do not automatically unlock
the Android app, and Google Play purchases do not unlock iOS.

## RevenueCat retirement

After the direct-billing release replaces older installed versions, retire the RevenueCat
project if it is no longer needed. Old app versions still call RevenueCat. Keep the App
Store Connect app/product and Apple purchase agreements active.

## Automated tests

Run Product → Test with the **Workout__iOS StoreKit** scheme for the complete suite, or:

```sh
xcodebuild test -project Workout__iOS.xcodeproj -scheme 'Workout__iOS StoreKit' \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -parallel-testing-enabled NO
```

The suite includes 15 deterministic entitlement/checkout tests, one layout attachment test,
and four StoreKit integration tests. For the deterministic tests and layout attachments only,
add these options to the command:

```sh
-only-testing:Workout__iOSTests/MonetizationViewModelTests \
-only-testing:Workout__iOSTests/PaywallRenderingTests
```

The rendering test attaches light, dark, large-text, and tablet-width screenshots to the
Xcode test report for manual review; it is not a pixel comparison test. Local StoreKit tests
do not verify App Store Connect readiness.

## Verification (September 2026)

- Signed Debug build installed and launched on the connected iPhone SE (iOS 26.6.2).
- Real App Store product loaded a localized 5.99 USD price. Apple's sheet explicitly
  identified Sandbox and stated that the purchase would not charge the account.
- Cancel and retry passed. The sandbox purchase completed after account authentication;
  subsequent cold launches verified the active `Sandbox` entitlement and retained Pro.
- Privacy and Terms pages loaded on the phone in the in-app browser. Its Done button
  returns to the paywall without dismissing purchase details (verified on the final build).
- The explicit Restore action reached Apple's password prompt. Cancelling it released the
  controls and retained verified Pro access. Successful authenticated `AppStore.sync()`
  remains a manual check until the sandbox password is entered.
- 15 purchase-state tests and one layout-attachment test passed. Layouts were inspected
  in light/dark mode, large text, and tablet width.
- Release device compilation passed. No local `.storekit` fixture or RevenueCat dependency
  is included in the release app.
- Four local StoreKitTest integration tests remain blocked by the host test service:
  `SKInternalErrorDomain Code=3` / `notEntitled` on iOS 26.4 and 26.5, including Xcode IDE
  execution. This is separate from the real-device sandbox checks above. Local Run with
  the StoreKit scheme was observed working on the iPhone.

References:
- https://developer.apple.com/documentation/storekit/transaction
- https://developer.apple.com/documentation/storekit/appstore/sync()
- https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode
