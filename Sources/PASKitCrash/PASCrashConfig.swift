//
//  PASCrashConfig.swift
//  PASKitCrash
//
//  Per-app crash reporting configuration. The privacy floor (no PII, no
//  screenshots, no view hierarchy, no session replay, no network
//  breadcrumbs) is hardcoded in `PASCrash` and deliberately not part of
//  this struct, so an app cannot turn it on by accident.
//

import Foundation

/// Configuration passed to `PASCrash.start(_:)`.
public struct PASCrashConfig: Sendable {

    /// Sentry DSN. Public, not a secret; apps inject it per build configuration.
    public let dsn: String

    /// Sentry environment tag (for example `production`, `staging`).
    public let environment: String

    /// Release name. `nil` keeps the SDK default (`bundleID@version+build`),
    /// which matches `sentry-cli` dSYM uploads.
    public let releaseName: String?

    /// Performance tracing sample rate. `0` leaves tracing off.
    public let tracesSampleRate: Double

    /// Verbose SDK logging. Keep off outside DEBUG builds.
    public let debug: Bool

    /// Sentry's MetricKit integration: hang, CPU and disk-write diagnostics
    /// from the system. When on, Sentry's own app-hang tracker is switched
    /// off, since the SDK deprecates it in favour of MetricKit. Off by default.
    public let enableMetricKit: Bool

    /// MetricKit diagnostics whose reporting period began before this date are
    /// dropped instead of sent. MetricKit delivers a payload up to a day late,
    /// so set this to the moment crash reports were last switched back on:
    /// nothing from a period with reporting off then leaves the device.
    /// `nil` sends every diagnostic. Only used when `enableMetricKit` is on;
    /// other events are never filtered.
    public let metricKitNotBefore: Date?

    public init(
        dsn: String,
        environment: String = "production",
        releaseName: String? = nil,
        tracesSampleRate: Double = 0,
        debug: Bool = false,
        enableMetricKit: Bool = false,
        metricKitNotBefore: Date? = nil
    ) {
        self.dsn = dsn
        self.environment = environment
        self.releaseName = releaseName
        self.tracesSampleRate = tracesSampleRate
        self.debug = debug
        self.enableMetricKit = enableMetricKit
        self.metricKitNotBefore = metricKitNotBefore
    }
}
