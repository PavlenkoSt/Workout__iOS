# StoreKit migration tests

```yaml
test_strategy:
  artifact: "Lifetime Pro purchase and SwiftUI paywall"
  rationale: "Replacing the payment provider changes paid access and purchase recovery."
  criticality: "HIGH"
  selected_types:
    - rationale: "Verify entitlement and checkout transitions deterministically."
      type: "unit"
      size: "small"
      framework: "XCTest"
      dependencies: ["In-memory StoreKit repository fake"]
      gate: "Gate 1"
    - rationale: "Exercise Apple's actual product, transaction, verification, and refund APIs."
      type: "integration"
      size: "medium"
      framework: "XCTest and StoreKitTest"
      dependencies: ["iOS simulator", "Local StoreKit configuration"]
      gate: "Gate 2"
    - rationale: "Check paywall controls and layout on the purchase path."
      type: "component"
      size: "medium"
      framework: "SwiftUI simulator inspection"
      dependencies: ["iOS simulator"]
      gate: "Gate 3"
  rejected_types:
    - reason: "There is no separately deployed custom billing API."
      type: "contract"
    - reason: "Finite purchase states have explicit transition coverage."
      type: "property-based"
    - reason: "No deployment pipeline is configured here."
      type: "smoke"
  deliberately_skipped:
    - why: "The user supplied a connected device and sandbox account; no upload was requested."
      what: "TestFlight distribution"
    - why: "Apple requests the sandbox password, which the user must enter on-device."
      what: "Successful authenticated explicit restore (automatic restoration is verified)"
```

## Cases to cover

- [unit] Verified, active lifetime purchases unlock Pro and finish after delivery.
- [unit] Unverified, revoked, or unrelated purchases never unlock Pro.
- [unit] Pending payments remain locked; transaction updates unlock after approval.
- [unit] Cancellation and errors release the purchase button for retry.
- [unit] Restore syncs with Apple and replaces ownership with current entitlements.
- [unit] Product-load failure does not block restoration.
- [unit] Temporary entitlement-query failure preserves previously verified in-memory access.
- [unit] Successful empty entitlement query removes access; stale queries cannot overwrite new purchases.
- [unit] Price changes require reviewing the new price before purchase.
- [integration] Load the non-consumable product and complete a verified StoreKit purchase.
- [integration] Recreate the repository and restore existing ownership without RevenueCat.
- [integration] Refund a transaction and verify Pro is removed.
- [component] Inspect the paywall in light/dark mode with accessible text, restore, privacy, and terms.

## Results

See [STOREKIT_SETUP.md](STOREKIT_SETUP.md#verification-september-2026) for the device, build,
unit, layout, and blocked local StoreKitTest results.
