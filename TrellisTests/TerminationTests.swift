import XCTest
@testable import Trellis

@MainActor
final class TerminationTests: XCTestCase {
    func test_terminate_waitsForPendingWrites() async throws {
        let fixture = await StoreFixture()
        fixture.repository.onApplyTasks = { try? await Task.sleep(for: .milliseconds(300)) }
        fixture.store.mutateTasks { tree, now in try tree.create(title: "Last edit", parentID: nil, now: now) }
        XCTAssertTrue(fixture.repository.storedTasks.isEmpty)    // write still in flight

        let delegate = AppDelegate()
        delegate.store = fixture.store
        let finished = expectation(description: "termination continues")
        let repository = fixture.repository
        delegate.finishPendingWrites {
            XCTAssertEqual(repository.storedTasks.map(\.title), ["Last edit"])
            finished.fulfill()
        }
        await fulfillment(of: [finished], timeout: 5)
    }
}
