import XCTest
@testable import PASKitPurchases

/// `PASPurchases` before `configure`. The RevenueCat SDK does not exist yet at
/// that point, and asking `Purchases.shared` for anything traps, so the facade
/// has to answer by itself. Nothing here configures the SDK.
@MainActor
final class PASPurchasesNotConfiguredTests: XCTestCase {

    func test_setPostHogUserID_beforeConfigure_isIgnored() {
        let sut = PASPurchases.shared
        XCTAssertFalse(sut.isConfigured)

        // Reaching the assertion below is the test: a call that went through to
        // RevenueCat would have stopped the process.
        sut.setPostHogUserID("posthog-distinct-id")
        sut.setPostHogUserID(nil)

        XCTAssertFalse(sut.isConfigured)
        XCTAssertNil(sut.customerInfo)
    }

    func test_isEntitled_beforeConfigure_isFalse() {
        XCTAssertFalse(PASPurchases.shared.isEntitled("premium"))
    }

    func test_refreshCustomerInfo_beforeConfigure_throws() async {
        do {
            _ = try await PASPurchases.shared.refreshCustomerInfo()
            XCTFail("refreshCustomerInfo() must throw before configure")
        } catch {
            // Expected: PASError.unexpected, raised by the facade itself.
        }
        XCTAssertNil(PASPurchases.shared.customerInfo)
    }

    func test_offerings_beforeConfigure_throws() async {
        do {
            _ = try await PASPurchases.shared.offerings()
            XCTFail("offerings() must throw before configure")
        } catch {
            // Expected: PASError.unexpected, raised by the facade itself.
        }
    }
}
