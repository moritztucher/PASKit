//
//  PASPaywallView.swift
//  PASKitPurchasesUI
//
//  The dashboard-designed RevenueCat paywall for a placement, reduced to
//  the two outcomes an app acts on: the entitlement became active, or the
//  learner left without it. Mechanism only — layout, copy, prices and the
//  close button's look all come from the RevenueCat dashboard.
//

import PASKitPurchases
import RevenueCat
import RevenueCatUI
import SwiftUI

/// How a `PASPaywallView` presentation left the entitlement active, with
/// the `CustomerInfo` RevenueCat reported for it. Lets an app tell a new
/// purchase (and, from the entitlement's `periodType`, a trial start) apart
/// from a restore, e.g. for analytics.
@available(tvOS, unavailable)
public enum PASPaywallEntitlement {
    case purchased(CustomerInfo)
    case restored(CustomerInfo)

    public var customerInfo: CustomerInfo {
        switch self {
        case .purchased(let info), .restored(let info): info
        }
    }
}

/// A step inside a purchase attempt on a `PASPaywallView`, for analytics
/// between "the paywall was shown" and its outcome. Not an outcome: these
/// fire zero or more times per presentation (a learner can start and
/// cancel several times) and never affect `onEntitlement` / `onClose`.
///
/// RevenueCat reports the package only when a purchase starts, so
/// `.cancelled` and `.failed` carry the package of the attempt the view saw
/// start, and `nil` if it saw none.
@available(tvOS, unavailable)
public enum PASPaywallPurchaseEvent {
    /// The learner picked a package and the store purchase began.
    case started(Package)
    /// The learner cancelled the store's purchase sheet.
    case cancelled(Package?)
    /// The purchase failed. RevenueCat reports a pending payment (Ask to
    /// Buy) here too, as its `paymentPendingError`.
    case failed(Package?, NSError)
}

/// Renders the RevenueCat paywall attached to the offering a placement
/// resolves to (`PASPurchases.offering(forPlacement:)`, falling back to the
/// current offering), or to one offering named by its identifier
/// (`init(offeringID:…)`, e.g. a debug screen that previews every paywall).
///
/// ```swift
/// enum Entitlement: String { case premium }
/// enum Placement: String { case onboarding, lockedFeature }
///
/// PASPaywallView(placement: Placement.onboarding,
///                entitlement: Entitlement.premium,
///                onEntitled: { … },
///                onClose: { … })
/// ```
///
/// `onEntitled` fires once, after a purchase or restore leaves the
/// entitlement active. `onClose` fires when the paywall asks to be dismissed
/// without that — its close button, or an error the learner acknowledged.
/// Exactly one of the two fires per presentation. The view never dismisses
/// itself: the caller decides what each outcome means, which is what lets it
/// be embedded directly (a non-swipeable "hard" paywall) as well as shown in
/// a `.sheet`. Pass `onEntitlement:` instead of `onEntitled:` to learn
/// whether the entitlement came from a purchase or a restore.
///
/// `init(offeringID:…)` skips the placement targeting and shows the paywall
/// of that offering (`PASPurchases.offering(identifier:)`), with the same
/// outcomes and fallback.
///
/// Chain `.onPurchaseEvent { … }` to also hear the steps of each purchase
/// attempt (started, cancelled, failed). Those are not outcomes: they fire
/// zero or more times and do not change the once-only `onEntitlement` /
/// `onClose`.
@available(tvOS, unavailable)
public struct PASPaywallView: View {

    private let source: Source
    private let entitlementID: String
    private let displayCloseButton: Bool
    private let fonts: PaywallFontProvider
    private let onEntitlement: (PASPaywallEntitlement) -> Void
    private let onClose: () -> Void
    /// Set through `onPurchaseEvent(_:)`.
    private var purchaseEventHandler: ((PASPaywallPurchaseEvent) -> Void)?

    @State private var phase: Phase = .loading
    /// Set once either outcome has been reported, so RevenueCat's
    /// post-purchase dismissal request does not also report a close.
    @State private var isFinished = false
    /// The package of the purchase attempt in progress. RevenueCat names
    /// the package only when a purchase starts, so cancel and failure
    /// events read it from here.
    @State private var packageInFlight: Package?

    /// Where the offering comes from.
    private enum Source {
        /// The offering the placement resolves to; `nil` is the current one.
        case placement(String?)
        /// One offering, by its dashboard identifier.
        case offering(String)
    }

    private enum Phase {
        case loading
        case offering(Offering)
        /// The lookup failed (offline, misconfigured, an unknown offering
        /// identifier). RevenueCat's own current-offering paywall takes over
        /// and shows its error UI.
        case fallback
    }

    /// - Parameters:
    ///   - placementID: Dashboard placement identifier; `nil` shows the
    ///     current offering's paywall.
    ///   - entitlementID: The entitlement a purchase must activate.
    ///   - displayCloseButton: Whether RevenueCat adds its close button.
    ///     Keep it on for an embedded paywall — it is the only way out.
    ///   - fonts: Custom fonts for paywalls that use the app's typeface.
    ///   - onEntitlement: Fires once, with how the entitlement became
    ///     active.
    public init(
        placementID: String?,
        entitlementID: String,
        displayCloseButton: Bool = true,
        fonts: PaywallFontProvider = DefaultPaywallFontProvider(),
        onEntitlement: @escaping (PASPaywallEntitlement) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.source = .placement(placementID)
        self.entitlementID = entitlementID
        self.displayCloseButton = displayCloseButton
        self.fonts = fonts
        self.onEntitlement = onEntitlement
        self.onClose = onClose
    }

    /// Variant for callers that only need to know the entitlement is active.
    public init(
        placementID: String?,
        entitlementID: String,
        displayCloseButton: Bool = true,
        fonts: PaywallFontProvider = DefaultPaywallFontProvider(),
        onEntitled: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.init(placementID: placementID, entitlementID: entitlementID,
                  displayCloseButton: displayCloseButton, fonts: fonts,
                  onEntitlement: { _ in onEntitled() }, onClose: onClose)
    }

    /// Typed variant for the app's `String`-backed placement and
    /// entitlement enums, reporting how the entitlement became active.
    public init<P: RawRepresentable, E: RawRepresentable>(
        placement: P,
        entitlement: E,
        displayCloseButton: Bool = true,
        fonts: PaywallFontProvider = DefaultPaywallFontProvider(),
        onEntitlement: @escaping (PASPaywallEntitlement) -> Void,
        onClose: @escaping () -> Void
    ) where P.RawValue == String, E.RawValue == String {
        self.init(placementID: placement.rawValue, entitlementID: entitlement.rawValue,
                  displayCloseButton: displayCloseButton, fonts: fonts,
                  onEntitlement: onEntitlement, onClose: onClose)
    }

    /// Typed variant for the app's `String`-backed placement and
    /// entitlement enums.
    public init<P: RawRepresentable, E: RawRepresentable>(
        placement: P,
        entitlement: E,
        displayCloseButton: Bool = true,
        fonts: PaywallFontProvider = DefaultPaywallFontProvider(),
        onEntitled: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) where P.RawValue == String, E.RawValue == String {
        self.init(placementID: placement.rawValue, entitlementID: entitlement.rawValue,
                  displayCloseButton: displayCloseButton, fonts: fonts,
                  onEntitled: onEntitled, onClose: onClose)
    }

    /// The paywall of one offering, by its dashboard identifier, whatever
    /// the placement targeting would pick, reporting how the entitlement
    /// became active. An identifier the dashboard does not have falls back
    /// to RevenueCat's current-offering paywall, as a failed placement
    /// lookup does.
    ///
    /// - Parameters:
    ///   - offeringID: Dashboard offering identifier.
    ///   - entitlementID: The entitlement a purchase must activate.
    ///   - displayCloseButton: Whether RevenueCat adds its close button.
    ///   - fonts: Custom fonts for paywalls that use the app's typeface.
    ///   - onEntitlement: Fires once, with how the entitlement became
    ///     active.
    public init(
        offeringID: String,
        entitlementID: String,
        displayCloseButton: Bool = true,
        fonts: PaywallFontProvider = DefaultPaywallFontProvider(),
        onEntitlement: @escaping (PASPaywallEntitlement) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.source = .offering(offeringID)
        self.entitlementID = entitlementID
        self.displayCloseButton = displayCloseButton
        self.fonts = fonts
        self.onEntitlement = onEntitlement
        self.onClose = onClose
    }

    /// Typed-entitlement variant of `init(offeringID:entitlementID:…)`.
    public init<E: RawRepresentable>(
        offeringID: String,
        entitlement: E,
        displayCloseButton: Bool = true,
        fonts: PaywallFontProvider = DefaultPaywallFontProvider(),
        onEntitlement: @escaping (PASPaywallEntitlement) -> Void,
        onClose: @escaping () -> Void
    ) where E.RawValue == String {
        self.init(offeringID: offeringID, entitlementID: entitlement.rawValue,
                  displayCloseButton: displayCloseButton, fonts: fonts,
                  onEntitlement: onEntitlement, onClose: onClose)
    }

    /// Reports each step of a purchase attempt (`PASPaywallPurchaseEvent`):
    /// started, cancelled, failed. Fires zero or more times per
    /// presentation, never for a restore, and does not affect the once-only
    /// `onEntitlement` / `onClose`.
    public func onPurchaseEvent(_ handler: @escaping (PASPaywallPurchaseEvent) -> Void) -> PASPaywallView {
        var copy = self
        copy.purchaseEventHandler = handler
        return copy
    }

    public var body: some View {
        content
            .onPurchaseStarted { (package: Package) in
                packageInFlight = package
                purchaseEventHandler?(.started(package))
            }
            .onPurchaseCompleted { info in
                packageInFlight = nil
                finishIfEntitled(.purchased(info))
            }
            .onPurchaseCancelled {
                let package = packageInFlight
                packageInFlight = nil
                purchaseEventHandler?(.cancelled(package))
            }
            .onPurchaseFailure { error in
                let package = packageInFlight
                packageInFlight = nil
                purchaseEventHandler?(.failed(package, error))
            }
            .onRestoreCompleted { info in finishIfEntitled(.restored(info)) }
            .onRequestedDismissal { finish(nil) }
            .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .offering(let offering):
            PaywallView(offering: offering, fonts: fonts, displayCloseButton: displayCloseButton)
        case .fallback:
            PaywallView(fonts: fonts, displayCloseButton: displayCloseButton)
        }
    }

    private func load() async {
        guard case .loading = phase else { return }
        do {
            if let offering = try await resolveOffering() {
                phase = .offering(offering)
            } else {
                phase = .fallback
            }
        } catch {
            phase = .fallback
        }
    }

    /// `nil` when there is nothing to look up or the lookup found nothing.
    private func resolveOffering() async throws -> Offering? {
        switch source {
        case .placement(nil):
            nil
        case .placement(let placementID?):
            try await PASPurchases.shared.offering(forPlacement: placementID)
        case .offering(let offeringID):
            try await PASPurchases.shared.offering(identifier: offeringID)
        }
    }

    /// A completed restore does not imply an entitlement; a clean restore
    /// with nothing to restore leaves the paywall up (RevenueCat shows its
    /// own "nothing found" message).
    private func finishIfEntitled(_ outcome: PASPaywallEntitlement) {
        guard outcome.customerInfo.entitlements[entitlementID]?.isActive == true else { return }
        finish(outcome)
    }

    /// `nil` reports a close.
    private func finish(_ outcome: PASPaywallEntitlement?) {
        guard !isFinished else { return }
        isFinished = true
        if let outcome { onEntitlement(outcome) } else { onClose() }
    }
}
