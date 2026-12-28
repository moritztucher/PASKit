# PASKitPurchases

> **Status: Shipped.** Built when XueTang V2 became the first consuming app to take payment (premium subscription + consumable coin packs).

**Dependencies:** `RevenueCat` SDK (`purchases-ios-spm`, from 5.67.0) + `PASKitCore`. `RevenueCatUI` is **not** linked here — the hosted paywall is the separate `PASKitPurchasesUI` product ([spec](PASKitPurchasesUI.md), [ADR-0007](adr/ADR-0007-paskitpurchasesui-hosted-paywall.md)).

## Purpose

A thin, concrete wrapper over RevenueCat — configuration, live entitlement state, offerings/products, the purchase + restore flow, and user identity. A convenience wrapper, **not** a vendor-abstraction layer: RevenueCat is the committed vendor, RevenueCat types (`Offering`, `Package`, `CustomerInfo`, `StoreProduct`) pass through unwrapped.

## Surface

| API | Purpose |
|---|---|
| `PASPurchases.shared.configure(PASPurchasesConfig)` | One-time SDK setup at launch (public SDK key, optional `appUserID`, `debugLogs`, and `collectsAppleAdsAttribution`, opt-in: RevenueCat collects the AdServices token once per install and attributes Apple Ads campaigns and keywords; no ATT prompt, but the privacy policy should name it). Idempotent. Seeds `customerInfo` from the SDK's device cache, then starts the customer-info stream, so an offline launch keeps a subscriber entitled. |
| `customerInfo` | Observable. Starts from the device cache (`Purchases.shared.cachedCustomerInfo`), then kept live by RevenueCat's customer-info stream — purchases, renewals, refunds, restores, other-device changes. The single source of truth for gating. The stream alone re-sends cached info only after a successful fetch, which is why `configure` seeds it. |
| `isEntitled(_:)` | Entitlement check; accepts a raw `String` or any `String`-backed enum so apps keep a typed entitlement vocabulary. |
| `offerings()` / `currentOffering()` / `offering(identifier:)` | Dashboard offerings for custom paywall UI. |
| `products(_:)` | Direct `StoreProduct` fetch by product ID — for consumables addressed outside an offering. |
| `purchase(_ package:)` / `purchase(_ product:)` → `PASPurchaseResult` | Purchase flow; result carries `customerInfo`, `transaction`, `userCancelled`. |
| `restorePurchases()` | Wire to an explicit "Restore Purchases" control (App Review requirement). |
| `logIn(userId:)` / `logOut()` | Identity. **Shares one identity with `PASKitAnalytics`** — pass the same app-supplied user ID to both so revenue and analytics join on one key (convention, not code coupling — the modules stay independent). |
| `refreshCustomerInfo()` | Fetches the record from RevenueCat now (`fetchPolicy: .fetchCurrent`), publishes and returns it (0.9.4). The stream announces only records that differ from the last one, request date excluded, so a refetch that confirms the cache is silent; an app that must tell "still lapsed" from "not checked yet" asks here. Throws when unreachable and leaves `customerInfo` as it was. |
| `setPostHogUserID(_:)` | Hands RevenueCat the customer's PostHog distinct ID as the reserved subscriber attribute `$posthogUserId` (0.9.3). RevenueCat's PostHog integration then reports its server-side events (trial conversion, renewal, cancellation) under that ID, so a customer who never signed in joins the app's own events. `nil` or an empty string clears it; ignored before `configure`. The module takes the ID as a plain string, so it does not depend on `PASKitAnalytics`. |
| `offering(forPlacement:)` | Offering the dashboard targeting assigns to a placement, else `current`. Placement IDs are app vocabulary (typed `String`-enum overload). Used by `PASKitPurchasesUI`; works for custom paywalls too. |
| `offering(firstOf:)` | Offering fallback chain: first existing identifier, else `currentOffering()` — the "campaign offering, else default" pattern. |
| `StoreProduct.pasSavingsPercent(comparedToMonthly:)` / `PASPricingMath.savingsPercent` | Honest savings-%: yearly per-month price against the **live** monthly price, so the badge stays correct per storefront and after price changes. `nil` when ≤ 0 — never a "save 0%" badge. Pure math is public for tests. |
| `Package.pasHasFreeTrial` / `StoreProduct.pasHasFreeTrial` | Intro offer is a free trial — drives "Start N-day free trial" CTAs and fine print. |
| `PASPaywallFlow` | `@Observable` purchase/restore state machine for app-owned paywall UI: `isPurchasing`, `errorMessage` + alert-friendly `isShowingError` binding, user-cancel swallowed silently, `nil`-package → unreachable message, clean-but-unentitled restore → "no purchase found". Copy parameterizable at init (English defaults). **Writes no app state** — returns whether the entitlement is active (for dismissal flow); gating stays on `customerInfo`. |

## Out of scope

- Custom paywall layouts — each app owns its paywall UI and merchandising copy.
- Wallet/virtual-currency state — RevenueCat's server-side Virtual Currencies require a backend (secret key) to debit. Backend-less apps sell **consumable products** through `purchase` and keep the wallet client-side; the app credits coins after a non-cancelled purchase. PASKit owns the purchase mechanism, the app owns the wallet.
- Code-level Apple-compliance enforcement — paywall layout is app territory; compliance is a checklist (below).

## Design decisions

- **Custom-paywall-first.** The original spec planned hosted-paywall-only. The first real consumer (XueTang V2) ships a locked, custom-designed paywall — so the module's surface is the purchase *flow* (offerings → purchase → entitlement), not paywall rendering. The hosted paywall (`RevenueCatUI`) landed in 0.7.0 as the separate `PASKitPurchasesUI` product when XueTang moved its paywall into the dashboard; the flow surface here did not change.
- **No vendor abstraction.** RevenueCat types pass through. Apps `import PASKitPurchases` and use `Package` / `CustomerInfo` directly.
- **Entitlements as app vocabulary.** The module takes `String`-backed enums; entitlement IDs live in the app.
- **Unified identity.** `PASPurchases.logIn` and `PASAnalytics.identify` consume the same app-supplied user ID — by documented convention, not a cross-module dependency.
- **The PostHog ID is the app's to send.** `setPostHogUserID` (0.9.3, first needed by XueTang's goal funnel) is a pass-through: the app reads `PASAnalytics.shared.distinctId` and decides when it may leave the device. PASKit does not link the two modules and does not send the ID by itself, because consent, test installs and debug builds are app policy.

## Apple 2026 paywall compliance checklist (for consuming apps)

- [ ] Billed amount is the visually dominant number (no oversized weekly-equivalent).
- [ ] No stacked-discount paywall; no decline → downsell modal (bannable under 3.1.2c).
- [ ] IAP present alongside any external payment link (external links US-only).
- [ ] Explicit "Restore Purchases" control wired to `restorePurchases()`.

## Future work

- [x] Hosted-paywall presentation helper (`RevenueCatUI`) — shipped as `PASKitPurchasesUI` (0.7.0).
- [ ] Promo-code / win-back offer helpers — when the first app runs them.
