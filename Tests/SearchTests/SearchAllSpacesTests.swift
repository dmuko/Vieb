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

    /// From a blank tab, ⇧⌘K's last row being another space's: that space's
    /// list is a row shorter (its own page in front leaves it), and reading
    /// the row again by its index after going there ran off the end.
    func testTheLastRowFromABlankTabGoesThere() throws {
        try withTwoSpaces { browser, _, _ in
            // This space's pages the latest, so the other's oldest is last.
            for tab in browser.tabs { tab.touch() }
            browser.newTab()
            XCTAssertEqual(browser.active?.isBlank, true)
            browser.summon(all: true)
            // The other space's oldest page, or an older one a space left
            // by another test holds: another space's, either way.
            let last = browser.offers.count - 1
            let row = browser.offers[last]
            let there = try XCTUnwrap(row.space)
            XCTAssertFalse(there.here)
            XCTAssertTrue(browser.offers.contains { $0.url.path == "/away" })
            browser.picked = last
            browser.submit()
            XCTAssertEqual(browser.spaceID, there.id)
            XCTAssertEqual(browser.activeID, row.tab)
            XCTAssertFalse(browser.summoning)
        }
    }

    /// A tab that closed while the list was up opens nowhere: another
    /// space's page, opened here, would be under this space's sign-ins.
    func testAGoneTabIsNotOpenedHere() throws {
        try withTwoSpaces { browser, home, other in
            browser.summon(all: true)
            browser.typed = "away"
            let row = try XCTUnwrap(browser.offers.first { $0.url.path == "/away" })
            browser.parked[other.id]?.tabs.removeAll { $0.id == row.tab }
            browser.take(row)
            XCTAssertEqual(browser.spaceID, home)
            XCTAssertEqual(browser.active?.address?.path, "/front")
            XCTAssertFalse(browser.tabs.contains { $0.address?.path == "/away" })
            XCTAssertFalse(browser.summoning)
            XCTAssertFalse(browser.editing)

            browser.summon(all: true)
            browser.typed = "awaylast"
            let index = try XCTUnwrap(browser.offers.firstIndex { $0.url.path == "/awaylast" })
            let gone = browser.offers[index].tab
            browser.parked[other.id]?.tabs.removeAll { $0.id == gone }
            browser.picked = index
            browser.submit()
            XCTAssertEqual(browser.spaceID, home)
            XCTAssertFalse(browser.tabs.contains { $0.address?.path == "/awaylast" })
            XCTAssertFalse(browser.summoning)
        }
    }

    /// A page found by its own words comes before one found only by its
    /// space's name, however recent that one is.
    func testThePageBeforeTheSpacesName() throws {
        try withTwoSpaces { browser, _, other in
            try open("probe-page", in: browser)
            // Not in front: the list leaves out the page it is raised over.
            browser.select(try XCTUnwrap(browser.tabs.first { $0.address?.path == "/front" }))
            // The other space's pages looked at since: found by "Probe Away"
            // alone, they would come first by time.
            for tab in browser.parked[other.id]?.tabs ?? [] { tab.touch() }
            browser.summon(all: true)
            browser.typed = "probe"
            let paths = browser.offers.map(\.url.path)
            let page = try XCTUnwrap(paths.firstIndex(of: "/probe-page"))
            let away = try XCTUnwrap(paths.firstIndex(of: "/away"))
            XCTAssertLessThan(page, away)
        }
    }

    /// The same for a row of the space on screen: the switcher goes too,
    /// rather than staying on behind the page with ⌃Tab dead.
    func testAGoneTabHereEndsTheSwitcher() throws {
        try withTwoSpaces { browser, home, _ in
            browser.summon(all: true)
            let index = try XCTUnwrap(browser.offers.firstIndex { $0.url.path == "/near" })
            let near = try XCTUnwrap(browser.tabs.first { $0.address?.path == "/near" })
            browser.close(near)
            browser.picked = index
            browser.submit()
            XCTAssertEqual(browser.spaceID, home)
            XCTAssertEqual(browser.active?.address?.path, "/front")
            XCTAssertFalse(browser.summoning)
            XCTAssertFalse(browser.summoningAll)
            XCTAssertFalse(browser.editing)
        }
    }

    /// Put away over a blank tab, the switcher leaves that tab's own field,
    /// without its rows of open tabs.
    func testPutAwayOverABlankTabLeavesNoRows() throws {
        try withTwoSpaces { browser, _, _ in
            browser.newTab()
            XCTAssertEqual(browser.active?.isBlank, true)
            browser.summon(all: true)
            XCTAssertFalse(browser.offers.isEmpty)
            browser.dismiss()
            XCTAssertFalse(browser.summoning)
            XCTAssertFalse(browser.offers.contains { $0.kind == .open && $0.space != nil })
            XCTAssertNil(browser.picked)
        }
    }

    /// Another space coming in while the list is up takes the list away.
    func testSwitchingSpaceEndsTheList() throws {
        try withTwoSpaces { browser, home, other in
            browser.summon(all: true)
            browser.switchSpace(to: other.id)
            XCTAssertFalse(browser.summoning)
            XCTAssertFalse(browser.summoningAll)
            XCTAssertFalse(browser.cycling)
            browser.switchSpace(to: home)
            browser.summon()
            browser.switchSpace(to: other.id)
            XCTAssertFalse(browser.summoning)
        }
    }

    /// With spaces off the key does nothing: it is the page's again.
    func testSpacesOffLeavesTheKeyAlone() throws {
        try withTwoSpaces { browser, _, _ in
            browser.prefs.usesSpaces = false
            browser.searchAllTabsKey()
            XCTAssertFalse(browser.summoning)
            browser.summon(all: true)
            XCTAssertFalse(browser.summoningAll, "the menu's way in is ⌘K's list then")
            XCTAssertTrue(browser.offers.allSatisfy { $0.space == nil })
            browser.prefs.usesSpaces = true
        }
    }

    /// A separate private window has no spaces of its own, so ⇧⌘K stays off
    /// there even with spaces on, and never pulls regular spaces' tabs in.
    func testPrivateWindowLeavesAllSpacesOff() throws {
        let secret = Browser(record: WindowRecord(), privateWindow: true)
        let saved = secret.prefs.usesSpaces
        secret.prefs.usesSpaces = true
        defer {
            secret.closeAll()
            secret.prefs.usesSpaces = saved
        }
        XCTAssertFalse(secret.showsSpaces)
        secret.searchAllTabsKey()
        XCTAssertFalse(secret.summoning)
        secret.summon(all: true)
        XCTAssertFalse(secret.summoningAll)
        XCTAssertTrue(secret.parked.isEmpty)
        XCTAssertTrue(secret.offers.allSatisfy { $0.space == nil })
    }

    /// A window with two spaces of its own, both new, so what other tests
    /// left in the session doesn't crowd the list: on screen, "Probe Here"
    /// with a page /near and the page in front /front; parked, "Probe Away"
    /// with a page /away and the page in front there, /awaylast.
    private func withTwoSpaces(_ body: (Browser, UUID, Space) throws -> Void) throws {
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        browser.welcoming = false
        browser.newsShowing = false
        let prefs = browser.prefs
        let saved = prefs.usesSpaces
        prefs.usesSpaces = true
        let before = Set(browser.spaces.map(\.id))
        let start = browser.spaceID
        // Switching spaces writes the row on screen to its file, which the
        // next test's window would read back: the file as it was, after.
        let startFile = Store.file(start == Space.firstID ? "session.json" : "session-\(start.uuidString).json")
        let startRow = try? Data(contentsOf: startFile)
        defer {
            if browser.spaceID != start { browser.switchSpace(to: start) }
            for space in browser.spaces where !before.contains(space.id) { browser.deleteSpace(space.id) }
            browser.closeAll()
            prefs.usesSpaces = saved
            Disk.drain()
            if let startRow { try? startRow.write(to: startFile) } else { try? FileManager.default.removeItem(at: startFile) }
        }
        let home = try space("Probe Here", in: browser)
        try open("near", in: browser)
        try open("front", in: browser)

        let other = try space("Probe Away", in: browser)
        try open("away", in: browser)
        try open("awaylast", in: browser)
        browser.switchSpace(to: home.id)
        XCTAssertEqual(browser.spaceID, home.id)
        XCTAssertEqual(browser.active?.address?.path, "/front")

        try body(browser, home.id, other)
    }

    /// A new space, on screen.
    private func space(_ name: String, in browser: Browser) throws -> Space {
        browser.addSpace(named: name)
        let made = try XCTUnwrap(browser.spaces.first { $0.name == name })
        browser.switchSpace(to: made.id)
        XCTAssertEqual(browser.spaceID, made.id)
        return made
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
