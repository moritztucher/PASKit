//
//  PASAnalyticsConfig.swift
//  PASKitAnalytics
//
//  Config passed to `PASAnalytics.setup`. API key is injected, never read
//  from Info.plist — apps source it from their secrets layer.
//

import Foundation

/// Config passed to `PASAnalytics.setup`. API key is injected, never read
/// from Info.plist — apps source it from their secrets layer.
public struct PASAnalyticsConfig: Sendable {

    public let apiKey: String
    public let host: String
    public let captureApplicationLifecycleEvents: Bool
    public let captureScreenViews: Bool
    /// Record every session from `setup` on (iOS only). Leave it off and
    /// call `PASAnalytics.startSessionReplay()` to record only part of a run.
    public let sessionReplay: Bool
    /// How replay records, whichever way it starts. iOS only.
    public let sessionReplayOptions: PASSessionReplayOptions
    public let debug: Bool

    public init(
        apiKey: String,
        host: String = "https://us.i.posthog.com",
        captureApplicationLifecycleEvents: Bool = true,
        captureScreenViews: Bool = true,
        sessionReplay: Bool = false,
        sessionReplayOptions: PASSessionReplayOptions = .init(),
        debug: Bool = false
    ) {
        self.apiKey = apiKey
        self.host = host
        self.captureApplicationLifecycleEvents = captureApplicationLifecycleEvents
        self.captureScreenViews = captureScreenViews
        self.sessionReplay = sessionReplay
        self.sessionReplayOptions = sessionReplayOptions
        self.debug = debug
    }
}
