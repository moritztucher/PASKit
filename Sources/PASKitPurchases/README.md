# PASKitPurchases

Thin facade over the RevenueCat SDK. PASKit owns the mechanism (`configure`, customer-info observation, `offerings`, `purchase`, `restorePurchases`, `logIn`/`logOut`); apps own their vocabulary — entitlement IDs, product IDs, and the paywall UI itself. RevenueCat types (`Offering`, `Package`, `CustomerInfo`, `StoreProduct`) pass through unwrapped: this is a convenience wrapper, not a vendor abstraction.

## API

- `PASPurchases` — `@MainActor @Observable` singleton (`PASPurchases.shared`). Observable `customerInfo`, seeded from the SDK's device cache at `configure` and kept live via RevenueCat's customer-info stream; `isEntitled(_:)` accepts a raw `String` or any `String`-backed enum. `offering(firstOf:)` is the "campaign offering, else default" fallback chain; `offering(forPlacement:)` resolves a dashboard placement to its offering, else the current one.
- `PASPurchases.refreshCustomerInfo()`: fetches the customer's record now, past the device cache, publishes and returns it. For the few places that must know the record was checked in this run (a win-back offer), because the stream stays silent when a refetch only confirms the cached record. Throws offline.
- `PASPurchases.setPostHogUserID(_:)`: hands RevenueCat the customer's PostHog distinct ID (`$posthogUserId`), so RevenueCat's own events (trial conversion, renewal) land on the same PostHog person as the app's events, guests included. `nil` clears it; ignored before `configure`.
- `PASPurchasesConfig` — config struct passed to `configure` (`apiKey` (public SDK key), `appUserID`, `debugLogs`, `collectsAppleAdsAttribution` (Apple Ads attribution token, opt-in)).
- `PASPurchaseResult` — named result of `purchase` (`customerInfo`, `transaction`, `userCancelled`).
- `PASPaywallFlow` — `@Observable` purchase/restore state machine for app-owned paywall UI: `isPurchasing`, `errorMessage` + alert-friendly `isShowingError` binding, user-cancel swallowed silently, `nil`-package → unreachable message, clean-but-unentitled restore → "no purchase found". Writes no app state — gate on `customerInfo`.
- `StoreProduct.pasSavingsPercent(comparedToMonthly:)` / `PASPricingMath.savingsPercent` — honest savings-% against the **live** monthly price (never a "save 0%" badge). `Package.pasHasFreeTrial` / `StoreProduct.pasHasFreeTrial` — intro-offer-is-a-trial, for CTA copy.

## Example

```swift
import PASKitPurchases

// At launch:
PASPurchases.shared.configure(.init(apiKey: AppKeys.revenueCat))

// App-level entitlement vocabulary:
enum Entitlement: String { case premium }

// Gate features (observable — SwiftUI views update automatically):
if PASPurchases.shared.isEntitled(Entitlement.premium) { … }

// Custom paywall flow:
let offering = try await PASPurchases.shared.currentOffering()
let result = try await PASPurchases.shared.purchase(offering!.availablePackages[0])
if !result.userCancelled, result.customerInfo.entitlements["premium"]?.isActive == true { … }

// Consumables addressed by product ID (e.g. coin packs):
let products = try await PASPurchases.shared.products(["app.coins.200"])
let outcome = try await PASPurchases.shared.purchase(products[0])
// App credits its own wallet after a non-cancelled purchase.
```

`configure` is idempotent — a second call logs a warning and no-ops. Every other call throws `PASError.unexpected` if `configure` hasn't run, except `setPostHogUserID`, which is ignored.

## Notes

- **Entitlement state**: gate on `customerInfo.entitlements[…]?.isActive` (via `isEntitled`) — never cache a boolean. The stream keeps it current across renewals, refunds, and other-device purchases.
- **Identity**: pass the same user ID to `logIn(userId:)` and `PASAnalytics.identify(userId:)` so revenue and analytics join on one key.
- **Guests in PostHog**: a customer who never signs in has an anonymous RevenueCat ID, so RevenueCat's server-side events reach PostHog under an ID no app event belongs to. `setPostHogUserID(PASAnalytics.shared.distinctId)` closes that gap when the RevenueCat PostHog integration is on. Call it only while analytics consent holds, again after every `identify` and `reset`, and with `nil` when consent is withdrawn.
- **Virtual currency**: RevenueCat's server-side Virtual Currencies need a backend (secret key) to debit. Backend-less apps sell consumable products through `purchase` and keep the wallet client-side.
- **Hosted paywall** (`RevenueCatUI`): lives in the separate `PASKitPurchasesUI` product (`PASPaywallView`), so apps with their own paywall UI never link RevenueCatUI.
