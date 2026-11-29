//
//  PASAnalytics.swift
//  PASKitAnalytics
//
//  Thin concrete facade over PostHogSDK. PASKit owns the generic surface
//  (configure, identify, register, reset, capture, screen, opt in/out,
//  flush, feature flags); each app owns its event vocabulary as a thin
//  extension over `capture`.
//

import Foundation
import PASKitCore
import PostHog

/// PostHog facade. `PASAnalytics.shared.setup(...)` once at launch, then
/// `capture` / `identify` / `register` / `reset` / `screen` from anywhere.
///
/// Apps grow their typed vocabulary as an extension:
/// ```swift
/// extension PASAnalytics {
///     func captureOnboardingCompleted() { capture("onboarding_completed") }
/// }
/// ```
@MainActor
@Observable
public final class PASAnalytics {

    public static let shared = PASAnalytics()

    public private(set) var isConfigured = false

    private let log = PASLogger.make(category: "analytics")

    private init() {}

    // MARK: - Setup

    /// Configure the PostHog SDK. Safe to call once; subsequent calls log a
    /// warning and no-op.
    public func setup(_ config: PASAnalyticsConfig) {
        guard !isConfigured else {
            log.warning("PASAnalytics.setup called twice — ignoring the second call.")
            return
        }
        let posthog = PostHogConfig(apiKey: config.apiKey, host: config.host)
        posthog.captureApplicationLifecycleEvents = config.captureApplicationLifecycleEvents
        posthog.captureScreenViews = config.captureScreenViews
        posthog.debug = config.debug
        #if os(iOS)
        posthog.sessionReplay = config.sessionReplay
        let options = config.sessionReplayOptions
        let replay = posthog.sessionReplayConfig
        replay.screenshotMode = options.screenshotMode
        replay.maskAllTextInputs = options.maskAllTextInputs
        replay.maskAllImages = options.maskAllImages
        replay.maskAllSandboxedViews = options.maskAllSandboxedViews
        replay.captureNetworkTelemetry = options.captureNetworkTelemetry
        replay.captureLogs = options.captureLogs
        replay.throttleDelay = options.throttleDelay
        #endif
        PostHogSDK.shared.setup(posthog)
        isConfigured = true
        log.info("PostHog configured.")
    }

    // MARK: - Events

    /// Capture an event. Event names are app-owned — keep them snake_case
    /// for consistency with the PostHog ecosystem.
    public func capture(_ event: String, properties: [String: Any]? = nil) {
        PostHogSDK.shared.capture(event, properties: properties)
    }

    /// Track a screen view. Use for top-level screens, not every subview.
    public func screen(_ name: String, properties: [String: Any]? = nil) {
        PostHogSDK.shared.screen(name, properties: properties)
    }

    // MARK: - Identity

    /// Associate the anonymous session with a known user. Use the same ID
    /// passed to `PASKitPurchases.logIn` so analytics and revenue join.
    public func identify(userId: String, traits: [String: Any]? = nil) {
        PostHogSDK.shared.identify(userId, userProperties: traits)
    }

    /// `identify`, but first `reset` when this install is already identified
    /// as a *different* user. PostHog ignores `identify` on an identified
    /// install, so without this an install that carries an older user ID
    /// (an earlier app version's own ID scheme, an account switch that
    /// skipped `reset`) keeps reporting under that ID forever. An anonymous
    /// install is identified directly, so its pre-sign-in events still merge
    /// into the person.
    ///
    /// "Identified" is read as the current distinct ID differing from the
    /// anonymous ID, which holds while `reuseAnonymousId` is off (PASKit's
    /// default).
    public func identifyReplacingPreviousUser(userId: String, traits: [String: Any]? = nil) {
        let sdk = PostHogSDK.shared
        let current = sdk.getDistinctId()
        if current != userId, current != sdk.getAnonymousId() {
            sdk.reset()
        }
        sdk.identify(userId, userProperties: traits)
    }

    /// The distinct ID events are currently sent under.
    public var distinctId: String {
        PostHogSDK.shared.getDistinctId()
    }

    /// Register super-properties — sent with every subsequent event.
    public func register(_ properties: [String: Any]) {
        PostHogSDK.shared.register(properties)
    }

    /// Clear the current user — call on logout.
    public func reset() {
        PostHogSDK.shared.reset()
    }

    // MARK: - Consent

    public func optIn() {
        PostHogSDK.shared.optIn()
    }

    public func optOut() {
        PostHogSDK.shared.optOut()
    }

    // MARK: - Lifecycle

    /// Force-flush the pending queue. PostHog batches by default — apps
    /// rarely need to call this.
    public func flush() {
        PostHogSDK.shared.flush()
    }

    // MARK: - Session Replay

    /// Starts (or resumes) session replay recording, with the
    /// `sessionReplayOptions` passed to `setup`. Works with
    /// `PASAnalyticsConfig.sessionReplay` off, so an app can record only
    /// part of a run. Idempotent. A no-op before `setup`, while opted out,
    /// and outside iOS. PostHog records only while session replay is on in
    /// the PostHog project, and only once its remote config has loaded, so
    /// the first moments after a fresh install's `setup` may be missing.
    public func startSessionReplay() {
        guard isConfigured else { return }
        #if os(iOS)
        PostHogSDK.shared.startSessionRecording()
        #endif
    }

    /// Stops session replay recording. Idempotent. A no-op before `setup`
    /// and outside iOS.
    public func stopSessionReplay() {
        guard isConfigured else { return }
        #if os(iOS)
        PostHogSDK.shared.stopSessionRecording()
        #endif
    }

    /// Whether session replay is recording right now: started, with a
    /// session, and allowed by the PostHog project. `false` before `setup`
    /// and outside iOS.
    public var isSessionReplayActive: Bool {
        guard isConfigured else { return false }
        #if os(iOS)
        return PostHogSDK.shared.isSessionReplayActive()
        #else
        return false
        #endif
    }

    // MARK: - Feature Flags

    public func isFeatureEnabled(_ key: String) -> Bool {
        PostHogSDK.shared.isFeatureEnabled(key)
    }

    public func featureFlagPayload(_ key: String) -> Any? {
        PostHogSDK.shared.getFeatureFlag(key)
    }
}
