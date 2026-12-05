import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class MenuBarLabelTests: XCTestCase {
    private func fixtureWithDueToday() async -> StoreFixture {
        let fixture = await StoreFixture()
        let id = await fixture.add("Due now")
        await fixture.add("Undated")
        let now = fixture.store.currentDate()
        fixture.store.mutateTasks { tree, t in try tree.setDue(id, .moment(now.addingTimeInterval(-60)), now: t) }
        return fixture
    }

    func test_countText_dueTodayDefault() async {
        let fixture = await fixtureWithDueToday()
        XCTAssertEqual(MenuBarLabel.mode(fixture.defaults), .dueToday)
        XCTAssertEqual(MenuBarLabel.countText(store: fixture.store, mode: MenuBarLabel.mode(fixture.defaults),
                                              now: fixture.store.currentDate(), calendar: .current), "1")
        fixture.defaults.set(MenuBarCountMode.open.rawValue, forKey: SettingsKeys.menuBarCount)
        XCTAssertEqual(MenuBarLabel.mode(fixture.defaults), .open)
        XCTAssertEqual(MenuBarLabel.countText(store: fixture.store, mode: .open, now: fixture.store.currentDate(), calendar: .current), "2")
    }

    func test_countText_hiddenWhenZero() async {
        let fixture = await StoreFixture()
        await fixture.add("Undated")
        XCTAssertNil(MenuBarLabel.countText(store: fixture.store, mode: .dueToday, now: fixture.store.currentDate(), calendar: .current))
        XCTAssertNil(MenuBarLabel.countText(store: nil, mode: .open, now: fixture.store.currentDate(), calendar: .current))
    }

    func test_countText_off() async {
        let fixture = await fixtureWithDueToday()
        XCTAssertNil(MenuBarLabel.countText(store: fixture.store, mode: .off, now: fixture.store.currentDate(), calendar: .current))
        fixture.defaults.set("garbage", forKey: SettingsKeys.menuBarCount)
        XCTAssertEqual(MenuBarLabel.mode(fixture.defaults), .dueToday)
    }

    func test_dayClock_refreshesOnDayChange() {
        let center = NotificationCenter()
        var current = Date(timeIntervalSince1970: 0)
        let clock = DayClock(now: { current }, center: center)
        XCTAssertEqual(clock.now, Date(timeIntervalSince1970: 0))
        current = Date(timeIntervalSince1970: 86_400)
        center.post(name: .NSCalendarDayChanged, object: nil)
        XCTAssertEqual(clock.now, Date(timeIntervalSince1970: 86_400))
        current = Date(timeIntervalSince1970: 2 * 86_400)
        center.post(name: .NSSystemClockDidChange, object: nil)
        XCTAssertEqual(clock.now, Date(timeIntervalSince1970: 2 * 86_400))
    }
}
