# PASKitAnalytics

Thin facade over `PostHogSDK`. PASKit owns the mechanism (`setup`, `capture`, `identify`, `identifyReplacingPreviousUser`, `distinctId`, `register`, `reset`, `optIn`/`optOut`, `flush`, session replay start/stop, feature flags); apps own their event vocabulary as an extension on `PASAnalytics`.

## API

- `PASAnalytics` — `@MainActor @Observable` singleton (`PASAnalytics.shared`).
- `PASAnalyticsConfig` — config struct passed to `setup` (`apiKey`, `host`, `captureApplicationLifecycleEvents`, `captureScreenViews`, `sessionReplay` (iOS), `sessionReplayOptions` (iOS), `debug`).
- `PASSessionReplayOptions` — how replay records: `screenshotMode` (needed for SwiftUI), `maskAllTextInputs` (PostHog masks all text with it), `maskAllImages`, `maskAllSandboxedViews`, `captureNetworkTelemetry` (default off), `captureLogs`, `throttleDelay`. (0.8.5)
- `PASAnalytics.startSessionReplay()` / `stopSessionReplay()` / `isSessionReplayActive` — record only part of a run, with `sessionReplay` left off. No-ops before `setup` and outside iOS. (0.8.5)
- `View.pasReplayMask(_:)` — masks a view in recordings without importing PostHog; a no-op outside iOS. (0.8.5)

## Example

```swift
import PASKitAnalytics

// At launch:
PASAnalytics.shared.setup(.init(apiKey: AppKeys.posthog))

// From anywhere:
PASAnalytics.shared.capture("app_launched")
PASAnalytics.shared.identify(userId: user.id, traits: ["plan": "pro"])

// App-level vocabulary as an extension:
extension PASAnalytics {
    func captureOnboardingCompleted() {
        capture("onboarding_completed")
    }
}
```

`setup` is idempotent — a second call logs a warning and no-ops.

Recording one flow only (iOS):

```swift
PASAnalytics.shared.setup(.init(
    apiKey: AppKeys.posthog,
    sessionReplay: false,                                   // never records on its own
    sessionReplayOptions: .init(screenshotMode: true, maskAllTextInputs: false, maskAllImages: false)
))

PASAnalytics.shared.startSessionReplay()   // flow begins
PASAnalytics.shared.stopSessionReplay()    // flow ends

TextField("Answer", text: $answer)
    .pasReplayMask()                        // typed text stays hidden
```

Session replay must also be on in the PostHog project settings, or nothing is recorded.
