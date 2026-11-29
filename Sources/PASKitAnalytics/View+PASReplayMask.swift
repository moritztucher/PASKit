//
//  View+PASReplayMask.swift
//  PASKitAnalytics
//
//  Masks a view in PostHog session replay recordings, so apps never import
//  PostHog for it. A no-op where replay does not exist (macOS).
//

import PostHog
import SwiftUI

public extension View {
    /// Masks this view in PostHog session replay recordings (PostHog's
    /// `postHogMask`). Use it for anything sensitive that a replay could
    /// otherwise show: typed text, an error that names an e-mail address.
    /// A no-op outside iOS.
    ///
    /// - Parameter isEnabled: Whether to mask. Default `true`.
    func pasReplayMask(_ isEnabled: Bool = true) -> some View {
        #if os(iOS)
        postHogMask(isEnabled)
        #else
        self
        #endif
    }
}
