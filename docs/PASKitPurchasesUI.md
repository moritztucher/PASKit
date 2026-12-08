# PASKitPurchasesUI

> **Status: Shipped (0.7.0; `onEntitlement:` in 0.7.1; `onPurchaseEvent(_:)` in 0.8.5; `init(offeringID:…)` in 0.8.6).** Built when XueTang moved its paywall design into the RevenueCat dashboard (2026-10-04).

**Dependencies:** `PASKitPurchases`, `RevenueCat` + `RevenueCatUI` (`purchases-ios-spm`). **Not part of the `PASKit` umbrella** — see [ADR-0007](adr/ADR-0007-paskitpurchasesui-hosted-paywall.md).

## Purpose

Render the paywall an app designs in the RevenueCat dashboard, for a placement, and report the outcome. The companion to `PASKitPurchases`' custom-paywall flow (`PASPaywallFlow`): an app uses one or the other per paywall.

## Surface

| API | Purpose |
|---|---|
| `PASPaywallView(placementID:entitlementID:displayCloseButton:fonts:onEntitled:onClose:)` | The dashboard paywall for the offering the placement resolves to. `onEntitled` once the entitlement is active after a purchase or restore; `onClose` on a dismissal request without it (close button, acknowledged error). Exactly one outcome per presentation; never dismisses itself. |
| `PASPaywallView(placement:entitlement:…)` | Typed variant for `String`-backed placement and entitlement enums. |
| `PASPaywallView(…, onEntitlement:onClose:)` | Same, but the entitlement callback carries a `PASPaywallEntitlement`: `.purchased(CustomerInfo)` or `.restored(CustomerInfo)`. Lets an app tell a purchase (and, via the entitlement's `periodType`, a trial start) from a restore. Available on both the untyped and typed initialisers. (0.7.1) |
| `PASPaywallView(offeringID:entitlementID:…onEntitlement:onClose:)` / `(offeringID:entitlement:…)` | The paywall of one offering, by its dashboard identifier, bypassing placement targeting: for a debug or preview screen that opens every paywall the dashboard has. Same outcomes as the placement initialisers; an unknown identifier falls back to RevenueCat's current-offering paywall. (0.8.6) |
| `.onPurchaseEvent(_:)` | Chainable. Reports each step of a purchase attempt as a `PASPaywallPurchaseEvent`: `.started(Package)`, `.cancelled(Package?)`, `.failed(Package?, NSError)`. Not an outcome: fires zero or more times per presentation (each retry fires again), never for a restore, and never changes the once-only `onEntitlement` / `onClose`. Cancel and failure carry the package of the attempt the view saw start (RevenueCat names it only on start); a pending payment (Ask to Buy) arrives as `.failed` with RevenueCat's `paymentPendingError`. (0.8.5) |
| `PASPurchases.offering(forPlacement:)` *(in PASKitPurchases)* | Placement → offering lookup with current-offering fallback; usable without this module. |

## Design decisions

- **Outcome callbacks, not dismissal.** RevenueCatUI dismisses itself through `@Environment(\.dismiss)` unless a dismissal handler is set. The wrapper always sets one, so the caller decides what "done" means — required for paywalls embedded directly in a flow rather than presented.
- **Entitlement, not purchase success.** A completed purchase or restore only counts when the passed entitlement is active, matching the `PASPaywallFlow` rule.
- **Fallback over failure.** A failed placement lookup renders RevenueCat's current-offering paywall, which carries its own error and retry UI, instead of a PASKit error view (PASKit ships no design layer).
- **Outcome detail is opt-in.** `onEntitled` stays the simple form; `onEntitlement` is a separate label (not an overload on closure arity) so existing call sites compile unchanged.
- **Purchase steps are not outcomes.** `onPurchaseEvent` sits beside the outcome callbacks rather than in them, so the "exactly one outcome" rule stays simple. It is a chainable method, not another initialiser label, so the four initialisers stay as they are.
- **Offering by identifier is the exception.** Apps send placements so the dashboard decides which paywall a learner sees; `init(offeringID:)` exists so a debug screen can show a paywall the current user's targeting would never pick (a variant, an unmapped offering). It only has the `onEntitlement:` form.
- **Separate product.** RevenueCatUI is a UI framework with bundled resources; an app drawing its own paywall should not link it.

## Future work

- [ ] Paywall footer / `presentPaywallIfNeeded` helpers — when an app wants them.
