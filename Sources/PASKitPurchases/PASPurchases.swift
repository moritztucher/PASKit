//
//  PASPurchases.swift
//  PASKitPurchases
//
//  Thin concrete facade over the RevenueCat SDK — a convenience wrapper,
//  not a vendor abstraction. RevenueCat types (`Offering`, `Package`,
//  `CustomerInfo`, `StoreProduct`) pass through unwrapped; PASKit owns the
//  mechanism (configure, observe, purchase, restore, identity), each app
//  owns its vocabulary (entitlement IDs, product IDs, paywall UI).
//

import Foundation
import PASKitCore
import RevenueCat

/// RevenueCat facade. `PASPurchases.shared.configure(...)` once at launch,
/// then observe `customerInfo` / `isEntitled` for gating and call
/// `offerings` / `purchase` / `restore` from the app's paywall and shop.
///
/// Entitlement checks accept any `String`-backed enum, so apps keep their
/// entitlement vocabulary typed:
/// ```swift
/// enum Entitlement: String { case premium }
/// if PASPurchases.shared.isEntitled(Entitlement.premium) { … }
/// ```
@MainActor
@Observable
public final class PASPurchases {

    public static let shared = PASPurchases()

    /// Latest customer info from RevenueCat. Starts from the SDK's device
    /// cache at `configure`, then kept current by its customer-info stream —
    /// purchases, renewals, refunds, restores, and other-device changes all
    /// land here. Observable; gate features on it rather than caching booleans.
    public private(set) var customerInfo: CustomerInfo?

    public private(set) var isConfigured = false

    private let log = PASLogger.make(category: "purchases")
    @ObservationIgnored private var customerInfoTask: Task<Void, Never>?

    private init() {}

    // MARK: - Setup

    /// Configure the RevenueCat SDK and start observing customer info.
    /// Call once, early at launch, before any paywall or purchase UI.
    /// Subsequent calls log a warning and no-op.
    public func configure(_ config: PASPurchasesConfig) {
        guard !isConfigured else {
            log.warning("PASPurchases.configure called twice — ignoring the second call.")
            return
        }
        Purchases.logLevel = config.debugLogs ? .debug : .warn
        Purchases.configure(withAPIKey: config.apiKey, appUserID: config.appUserID)
        isConfigured = true
        if config.collectsAppleAdsAttribution {
            Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
        }
        // Made before the seed: the stream registers its observer as it is
        // created, so the launch fetch's answer can't land between the two.
        let updates = Purchases.shared.customerInfoStream
        // The stream re-sends the cached info only after a fetch succeeds, so
        // without this a subscriber who launches offline reads as not
        // entitled until the network returns and the app is foregrounded.
        customerInfo = Purchases.shared.cachedCustomerInfo
        customerInfoTask = Task { [weak self] in
            for await info in updates {
                self?.customerInfo = info
            }
        }
        log.info("RevenueCat configured.")
    }

    // MARK: - Entitlements

    /// Whether the entitlement is currently active. `false` while there is no
    /// customer info yet (a first launch before the first fetch answers) —
    /// treat as "not entitled yet", not as an error.
    public func isEntitled(_ entitlementID: String) -> Bool {
        customerInfo?.entitlements[entitlementID]?.isActive == true
    }

    /// Typed variant for the app's `String`-backed entitlement enum.
    public func isEntitled<E: RawRepresentable>(_ entitlement: E) -> Bool where E.RawValue == String {
        isEntitled(entitlement.rawValue)
    }

    /// Fetches the customer's record from RevenueCat now, past the device cache,
    /// and publishes it as `customerInfo`.
    ///
    /// The customer-info stream announces a record only when it differs from
    /// the last one, and the request date does not count as a difference. A
    /// refetch that confirms the cached record is therefore silent: an app
    /// can't tell "still lapsed" from "not checked yet". Use this where that
    /// matters, for example before a win-back offer. The answer is fresh by
    /// itself; no date has to be compared.
    ///
    /// Throws when RevenueCat can't be reached; `customerInfo` then keeps its
    /// value. Not needed for ordinary gating, which the stream keeps current.
    @discardableResult
    public func refreshCustomerInfo() async throws -> CustomerInfo {
        try ensureConfigured()
        let info = try await Purchases.shared.customerInfo(fetchPolicy: .fetchCurrent)
        customerInfo = info
        return info
    }

    // MARK: - Offerings & products

    /// All offerings configured in the RevenueCat dashboard.
    public func offerings() async throws -> Offerings {
        try ensureConfigured()
        return try await Purchases.shared.offerings()
    }

    /// The dashboard's current offering, or `nil` if none is set.
    public func currentOffering() async throws -> Offering? {
        try await offerings().current
    }

    /// A specific offering by identifier, or `nil` if it doesn't exist.
    public func offering(identifier: String) async throws -> Offering? {
        try await offerings().offering(identifier: identifier)
    }

    /// The offering the dashboard's targeting assigns to a placement, else
    /// the current offering. Placements let one app serve a different
    /// paywall per moment (onboarding, a locked feature, settings) and run
    /// experiments per moment without an app update; the app owns the
    /// placement identifiers. A placement the dashboard explicitly maps to
    /// "no offering" also falls back to the current one.
    public func offering(forPlacement placementID: String) async throws -> Offering? {
        let all = try await offerings()
        return all.currentOffering(forPlacement: placementID) ?? all.current
    }

    /// Typed variant for the app's `String`-backed placement enum.
    public func offering<P: RawRepresentable>(forPlacement placement: P) async throws -> Offering?
    where P.RawValue == String {
        try await offering(forPlacement: placement.rawValue)
    }

    /// Store products by product ID — for products purchased outside an
    /// offering (e.g. consumable credit packs addressed directly).
    public func products(_ productIDs: [String]) async throws -> [StoreProduct] {
        try ensureConfigured()
        return await Purchases.shared.products(productIDs)
    }

    // MARK: - Purchase

    /// Purchase a package from an offering. Inspect `userCancelled` before
    /// treating a thrown-free return as success, and derive access from the
    /// entitlement — not from the absence of an error.
    @discardableResult
    public func purchase(_ package: Package) async throws -> PASPurchaseResult {
        try ensureConfigured()
        let (transaction, info, userCancelled) = try await Purchases.shared.purchase(package: package)
        customerInfo = info
        return PASPurchaseResult(customerInfo: info, transaction: transaction, userCancelled: userCancelled)
    }

    /// Purchase a store product directly (offering-less consumables).
    @discardableResult
    public func purchase(_ product: StoreProduct) async throws -> PASPurchaseResult {
        try ensureConfigured()
        let (transaction, info, userCancelled) = try await Purchases.shared.purchase(product: product)
        customerInfo = info
        return PASPurchaseResult(customerInfo: info, transaction: transaction, userCancelled: userCancelled)
    }

    /// Restore previous purchases — wire to an explicit "Restore Purchases"
    /// control (App Review requires one).
    @discardableResult
    public func restorePurchases() async throws -> CustomerInfo {
        try ensureConfigured()
        let info = try await Purchases.shared.restorePurchases()
        customerInfo = info
        return info
    }

    // MARK: - Identity

    /// Associate purchases with a known user. Use the same ID passed to
    /// `PASAnalytics.identify` so revenue and analytics join on one key.
    @discardableResult
    public func logIn(userId: String) async throws -> CustomerInfo {
        try ensureConfigured()
        let (info, _) = try await Purchases.shared.logIn(userId)
        customerInfo = info
        return info
    }

    /// Reset to a new anonymous user — call on logout.
    @discardableResult
    public func logOut() async throws -> CustomerInfo {
        try ensureConfigured()
        let info = try await Purchases.shared.logOut()
        customerInfo = info
        return info
    }

    // MARK: - Attribution

    /// Tells RevenueCat's PostHog integration which PostHog distinct ID this
    /// customer's subscription events belong to, as the reserved subscriber
    /// attribute `$posthogUserId`. RevenueCat sends its events (trial
    /// conversion, renewal, cancellation) from its server under the
    /// customer's RevenueCat ID; an anonymous customer's ID is no PostHog
    /// person, so without this the conversion of someone who never signed in
    /// joins none of the app's own events.
    ///
    /// Pass `PASAnalytics.shared.distinctId`, again whenever it changes (an
    /// `identify`, a `reset`). `nil` or an empty string clears the attribute.
    /// The app owns when the ID may leave the device: call it only while
    /// analytics consent holds and clear it when consent is withdrawn.
    /// Ignored before `configure`.
    public func setPostHogUserID(_ postHogUserID: String?) {
        guard isConfigured else {
            log.warning("PASPurchases.setPostHogUserID called before configure: ignored.")
            return
        }
        Purchases.shared.attribution.setPostHogUserID(postHogUserID)
    }

    // MARK: - Private

    private func ensureConfigured() throws {
        guard isConfigured else {
            log.error("PASPurchases used before configure — call configure(_:) at launch.")
            throw PASError.unexpected(description: "PASPurchases.configure(_:) was not called.")
        }
    }
}
