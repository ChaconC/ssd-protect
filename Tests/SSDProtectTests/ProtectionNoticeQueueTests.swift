import DriveArbitration
import XCTest
@testable import SSDProtect

final class ProtectionNoticeQueueTests: XCTestCase {
    @MainActor
    func testDisableWaitsForEnableAuthorization() async {
        let enabled = ProtectionNotice.changed("Backup", enabled: true)
        let disabled = ProtectionNotice.changed("Backup", enabled: false)
        var submitted: [ProtectionNotice] = []
        var grant: CheckedContinuation<Void, Never>?
        let prompted = expectation(description: "Enable awaits authorization")
        let finished = expectation(description: "Both submissions completed")
        finished.expectedFulfillmentCount = 2
        let queue = ProtectionNoticeQueue { notice in
            if notice == enabled {
                await withCheckedContinuation { continuation in
                    grant = continuation
                    prompted.fulfill()
                }
            }
            submitted.append(notice)
            finished.fulfill()
        }

        queue.post(enabled)
        await fulfillment(of: [prompted], timeout: 2)
        queue.post(disabled)
        await Task { @MainActor in grant?.resume() }.value
        await fulfillment(of: [finished], timeout: 2)
        XCTAssertEqual(submitted, [enabled, disabled])
    }
}
