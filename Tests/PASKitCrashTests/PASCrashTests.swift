import XCTest
@testable import PASKitCrash
import Sentry

final class PASCrashTests: XCTestCase {

    private struct SampleError: Error {}

    func test_config_defaults_matchBrief() {
        let sut = PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1")

        XCTAssertEqual(sut.environment, "production")
        XCTAssertNil(sut.releaseName)
        XCTAssertEqual(sut.tracesSampleRate, 0)
        XCTAssertFalse(sut.debug)
    }

    func test_makeOptions_privacyFloor_isEnforced() {
        let sut = PASCrash.makeOptions(PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1"))

        XCTAssertFalse(sut.sendDefaultPii)
        XCTAssertFalse(sut.enableNetworkBreadcrumbs)
        XCTAssertFalse(sut.enableCaptureFailedRequests)
        XCTAssertFalse(sut.enableLogs)
        #if os(iOS)
        XCTAssertFalse(sut.attachScreenshot)
        XCTAssertFalse(sut.attachViewHierarchy)
        XCTAssertFalse(sut.enableUserInteractionTracing)
        XCTAssertEqual(sut.sessionReplay.sessionSampleRate, 0)
        XCTAssertEqual(sut.sessionReplay.onErrorSampleRate, 0)
        #endif
    }

    func test_makeOptions_configValues_arePassedThrough() {
        let config = PASCrashConfig(
            dsn: "https://k@example.ingest.de.sentry.io/1",
            environment: "staging",
            releaseName: "app@1.0+1",
            debug: true
        )

        let sut = PASCrash.makeOptions(config)

        XCTAssertEqual(sut.dsn, config.dsn)
        XCTAssertEqual(sut.environment, "staging")
        XCTAssertEqual(sut.releaseName, "app@1.0+1")
        XCTAssertTrue(sut.debug)
    }

    func test_makeOptions_zeroTracesSampleRate_leavesTracingOff() {
        let sut = PASCrash.makeOptions(PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1"))

        XCTAssertNil(sut.tracesSampleRate)
    }

    func test_makeOptions_positiveTracesSampleRate_isApplied() {
        let config = PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1", tracesSampleRate: 0.25)

        let sut = PASCrash.makeOptions(config)

        XCTAssertEqual(sut.tracesSampleRate?.doubleValue, 0.25)
    }

    func test_makeOptions_nilReleaseName_leavesSDKDefault() {
        let defaultRelease = PASCrash.makeOptions(PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1")).releaseName
        let sut = PASCrash.makeOptions(PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1", releaseName: nil))

        XCTAssertEqual(sut.releaseName, defaultRelease)
    }

    func test_config_enableMetricKit_defaultsToOff() {
        let sut = PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1")

        XCTAssertFalse(sut.enableMetricKit)
    }

    func test_makeOptions_metricKitOff_keepsSDKDefaults() {
        let defaults = Options()
        let sut = PASCrash.makeOptions(PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1"))

        XCTAssertEqual(sut.enableMetricKit, defaults.enableMetricKit)
        XCTAssertEqual(sut.enableAppHangTracking, defaults.enableAppHangTracking)
    }

    func test_makeOptions_metricKitOn_enablesMetricKitAndDropsHangTracker() {
        let config = PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1", enableMetricKit: true)

        let sut = PASCrash.makeOptions(config)

        XCTAssertTrue(sut.enableMetricKit)
        XCTAssertFalse(sut.enableAppHangTracking)
    }

    func test_apply_setsExtrasTagsAndFingerprint() {
        let scope = Scope()

        PASCrash.apply(
            context: ["domain": "FIRFirestoreErrorDomain"],
            tags: ["area": "sync_push"],
            fingerprint: ["sync", "sync_push", "14"],
            to: scope
        )
        let sut = scope.serialize()

        XCTAssertEqual((sut["extra"] as? [String: Any])?["domain"] as? String, "FIRFirestoreErrorDomain")
        XCTAssertEqual((sut["tags"] as? [String: String])?["area"], "sync_push")
        XCTAssertEqual(sut["fingerprint"] as? [String], ["sync", "sync_push", "14"])
    }

    func test_apply_nilAndEmptyInputs_leaveScopeEmpty() {
        let scope = Scope()

        PASCrash.apply(context: nil, tags: nil, fingerprint: [], to: scope)
        let sut = scope.serialize()

        XCTAssertNil(sut["tags"])
        XCTAssertNil(sut["fingerprint"])
        XCTAssertNil(sut["extra"])
    }

    func test_capture_whenNotRunning_isNoOp() {
        let sut = PASCrash.shared

        sut.capture(error: SampleError(), context: ["k": "v"], tags: ["t": "v"], fingerprint: ["f"])
        sut.capture(message: "m", level: .fatal)
        sut.addBreadcrumb("b", category: "c", data: ["k": "v"])
        sut.setTag("v", forKey: "k")

        XCTAssertFalse(sut.isRunning)
    }

    // MARK: - MetricKit off-period filter

    private func metricKitEvent(type: String, at timestamp: Date) -> Event {
        let event = Event()
        let exception = Exception(value: "diagnostic", type: "MXHangDiagnostic")
        exception.mechanism = Mechanism(type: type)
        event.exceptions = [exception]
        event.timestamp = timestamp
        return event
    }

    func test_config_metricKitNotBefore_defaultsToNil() {
        let sut = PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1")

        XCTAssertNil(sut.metricKitNotBefore)
    }

    func test_makeOptions_metricKitWithoutNotBefore_setsNoFilter() {
        let config = PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1", enableMetricKit: true)

        let sut = PASCrash.makeOptions(config)

        XCTAssertNil(sut.beforeSend)
    }

    func test_makeOptions_notBeforeWithMetricKitOff_setsNoFilter() {
        let config = PASCrashConfig(dsn: "https://k@example.ingest.de.sentry.io/1", metricKitNotBefore: Date())

        let sut = PASCrash.makeOptions(config)

        XCTAssertNil(sut.beforeSend)
    }

    func test_beforeSend_metricKitDiagnosticFromBeforeCutoff_isDropped() throws {
        let cutoff = Date(timeIntervalSince1970: 1_800_000_000)
        let config = PASCrashConfig(
            dsn: "https://k@example.ingest.de.sentry.io/1", enableMetricKit: true, metricKitNotBefore: cutoff
        )
        let beforeSend = try XCTUnwrap(PASCrash.makeOptions(config).beforeSend)

        let result = beforeSend(metricKitEvent(type: "mx_hang_diagnostic", at: cutoff.addingTimeInterval(-60)))

        XCTAssertNil(result)
    }

    func test_beforeSend_metricKitDiagnosticFromAfterCutoff_isKept() throws {
        let cutoff = Date(timeIntervalSince1970: 1_800_000_000)
        let config = PASCrashConfig(
            dsn: "https://k@example.ingest.de.sentry.io/1", enableMetricKit: true, metricKitNotBefore: cutoff
        )
        let beforeSend = try XCTUnwrap(PASCrash.makeOptions(config).beforeSend)

        let result = beforeSend(metricKitEvent(type: "mx_cpu_exception", at: cutoff.addingTimeInterval(60)))

        XCTAssertNotNil(result)
    }

    func test_beforeSend_metricKitCrashFromBeforeCutoff_isDropped() throws {
        let cutoff = Date(timeIntervalSince1970: 1_800_000_000)
        let config = PASCrashConfig(
            dsn: "https://k@example.ingest.de.sentry.io/1", enableMetricKit: true, metricKitNotBefore: cutoff
        )
        let beforeSend = try XCTUnwrap(PASCrash.makeOptions(config).beforeSend)

        let result = beforeSend(metricKitEvent(type: "MXCrashDiagnostic", at: cutoff.addingTimeInterval(-60)))

        XCTAssertNil(result)
    }

    func test_beforeSend_otherEventFromBeforeCutoff_isKept() throws {
        let cutoff = Date(timeIntervalSince1970: 1_800_000_000)
        let config = PASCrashConfig(
            dsn: "https://k@example.ingest.de.sentry.io/1", enableMetricKit: true, metricKitNotBefore: cutoff
        )
        let beforeSend = try XCTUnwrap(PASCrash.makeOptions(config).beforeSend)

        let result = beforeSend(metricKitEvent(type: "onerror", at: cutoff.addingTimeInterval(-60)))

        XCTAssertNotNil(result)
    }
}
