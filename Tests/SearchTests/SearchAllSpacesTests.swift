import AppKit
import XCTest
@testable import Search

/// ⌘⇧K: ⌘K's list across every space, each row saying which space its tab
/// is in, and Return going to that space and that tab.
@MainActor
final class SearchAllSpacesTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testTabsOfEverySpaceWearTheirSpace() throws {
        try withTwoSpaces { browser, home, other in
            browser.summon(all: true)
            XCTAssertTrue(browser.summoningAll)
            let rows = browser.offers.filter { $0.kind == .open }
            let away = try XCTUnwrap(rows.first { $0.url.path == "/away" }, "The other space's tab is offered")
            XCTAssertEqual(away.space?.id, other.id)
            XCTAssertEqual(away.space?.name, "Probe Away")
            XCTAssertEqual(away.space?.here, false)
            let near = try XCTUnwrap(rows.first { $0.url.path == "/near" }, "This space's own tab is offered")
            XCTAssertEqual(near.space?.id, home)
            XCTAssertEqual(near.space?.here, true)
        }
    }

    func testCommandKStaysInItsOwnSpace() throws {
        try withTwoSpaces { browser, _, _ in
            browser.summon()
            XCTAssertFalse(browser.summoningAll)
            XCTAssertFalse(browser.offers.contains { $0.url.path == "/away" })
            XCTAssertTrue(browser.offers.allSatisfy { $0.space == nil })
        }
    }

    func testTypingTheSpacesNameFindsItsTabs() throws {
        try withTwoSpaces { browser, _, _ in
            browser.summon(all: true)
            browser.typed = "probe away"
            XCTAssertTrue(browser.offers.contains { $0.url.path == "/away" })
            XCTAssertFalse(browser.offers.contains { $0.url.path == "/near" })
        }
    }

    func testReturnGoesToTheOtherSpacesTab() throws {
        try withTwoSpaces { browser, _, other in
            browser.summon(all: true)
            browser.typed = "away"
            let index = try XCTUnwrap(browser.offers.firstIndex { $0.url.path == "/away" })
            browser.picked = index
            browser.submit()
            XCTAssertEqual(browser.spaceID, other.id)
            XCTAssertEqual(browser.active?.address?.path, "/away")
            XCTAssertFalse(browser.summoning)
        }
    }

    func testCommandShiftKWidensCommandKsList() throws {
        try withTwoSpaces { browser, _, _ in
            becomeCurrent(modifiers: [])
            browser.summon()
            XCTAssertFalse(browser.offers.contains { $0.url.path == "/away" })
            browser.searchAllTabsKey()
            XCTAssertTrue(browser.summoning)
            XCTAssertTrue(browser.summoningAll)
            XCTAssertTrue(browser.offers.contains { $0.url.path == "/away" })
            // Pressed afresh while it is up: put away, as ⌘K's is.
            browser.searchAllTabsKey()
            XCTAssertFalse(browser.summoning)
        }
    }

    /// A window with two spaces: on screen, one with a page /near and the
    /// page in front /front; parked, "Probe Away" with a page /away.
    private func withTwoSpaces(_ body: (Browser, UUID, Space) throws -> Void) throws {
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        browser.welcoming = false
        browser.newsShowing = false
        let prefs = browser.prefs
        let saved = prefs.usesSpaces
        prefs.usesSpaces = true
        let before = Set(browser.spaces.map(\.id))
        let home = browser.spaceID
        // Switching spaces writes the row on screen to its file, which the
        // next test's window would read back: the file as it was, after.
        let homeFile = Store.file(home == Space.firstID ? "session.json" : "session-\(home.uuidString).json")
        let homeRow = try? Data(contentsOf: homeFile)
        defer {
            if browser.spaceID != home { browser.switchSpace(to: home) }
            for space in browser.spaces where !before.contains(space.id) { browser.deleteSpace(space.id) }
            browser.closeAll()
            prefs.usesSpaces = saved
            Disk.drain()
            if let homeRow { try? homeRow.write(to: homeFile) } else { try? FileManager.default.removeItem(at: homeFile) }
        }
        try open("near", in: browser)
        try open("front", in: browser)

        browser.addSpace(named: "Probe Away")
        let other = try XCTUnwrap(browser.spaces.first { $0.name == "Probe Away" })
        browser.switchSpace(to: other.id)
        XCTAssertEqual(browser.spaceID, other.id)
        try open("away", in: browser)
        browser.switchSpace(to: home)
        XCTAssertEqual(browser.spaceID, home)
        XCTAssertEqual(browser.active?.address?.path, "/front")

        try body(browser, home, other)
    }

    private func open(_ path: String, in browser: Browser) throws {
        browser.newTab()
        try XCTUnwrap(browser.active).go(to: URL(string: "http://127.0.0.1:9/\(path)")!)
    }

    /// As SummonHeldTests: NSApp.currentEvent with these keys down.
    private func becomeCurrent(modifiers: NSEvent.ModifierFlags) {
        let event = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: modifiers,
                                       timestamp: 0, windowNumber: 0, context: nil,
                                       subtype: 0, data1: 0, data2: 0)!
        NSApp.postEvent(event, atStart: true)
        _ = NSApp.nextEvent(matching: .applicationDefined, until: .distantPast, inMode: .default, dequeue: true)
    }
}
