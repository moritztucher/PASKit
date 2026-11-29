//
//  PASSessionReplayOptions.swift
//  PASKitAnalytics
//
//  How PostHog session replay records, copied onto PostHog's
//  `sessionReplayConfig` by `PASAnalytics.setup`. Whether and when it
//  records is separate: `PASAnalyticsConfig.sessionReplay` for a whole
//  run, or `PASAnalytics.startSessionReplay()` / `stopSessionReplay()` at
//  runtime.
//

import Foundation

/// How PostHog session replay records. iOS only; ignored elsewhere.
///
/// The defaults follow PostHog's own, except `captureNetworkTelemetry`,
/// which PASKit turns off: request URLs and timings stay out of recordings
/// unless an app opts in.
///
/// SwiftUI screens need `screenshotMode: true`; without it PostHog records
/// nothing for them. With `maskAllTextInputs` on, PostHog masks all text
/// (labels and button titles too), not only text fields. Turn it off to keep
/// replays readable, and mask what must stay hidden with `pasReplayMask()`.
public struct PASSessionReplayOptions: Sendable {

    /// Record screenshots instead of the view hierarchy. Required for SwiftUI.
    public let screenshotMode: Bool
    /// Mask text inputs, and in PostHog's implementation all other text too.
    public let maskAllTextInputs: Bool
    /// Mask images.
    public let maskAllImages: Bool
    /// Mask out-of-process views (system sheets, web content).
    public let maskAllSandboxedViews: Bool
    /// Record network requests (URLs, status, timings) with the replay.
    public let captureNetworkTelemetry: Bool
    /// Record console logs with the replay.
    public let captureLogs: Bool
    /// Minimum seconds between snapshots.
    public let throttleDelay: TimeInterval

    public init(
        screenshotMode: Bool = false,
        maskAllTextInputs: Bool = true,
        maskAllImages: Bool = true,
        maskAllSandboxedViews: Bool = true,
        captureNetworkTelemetry: Bool = false,
        captureLogs: Bool = false,
        throttleDelay: TimeInterval = 1
    ) {
        self.screenshotMode = screenshotMode
        self.maskAllTextInputs = maskAllTextInputs
        self.maskAllImages = maskAllImages
        self.maskAllSandboxedViews = maskAllSandboxedViews
        self.captureNetworkTelemetry = captureNetworkTelemetry
        self.captureLogs = captureLogs
        self.throttleDelay = throttleDelay
    }
}
