import AppKit
import XCTest
@testable import Search

/// Vim's command line (VimCommandLine.swift, docs/VIM.md section 12): how a
/// line is read, what the list offers for it, Tab going round as Vim's
/// wildmenu, and what Return does with it.
@MainActor
final class VimCommandLineTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        _ = NSApplication.shared
        VimCommandLine.forget()
    }

    override func tearDown() {
        VimCommandLine.forget()
    }

    private func withTabs(_ count: Int = 4, _ body: (Browser, [Search.Tab]) throws -> Void) rethrows {
        NSApp.setActivationPolicy(.prohibited)
        let browser = Browser(record: WindowRecord())
        let prefs = browser.prefs
        let saved = (prefs.usesTabGroups, prefs.splitView, prefs.sidebar, prefs.vimKeys)
        defer {
            browser.closeAll()
            prefs.usesTabGroups = saved.0
            prefs.splitView = saved.1
            prefs.sidebar = saved.2
            prefs.vimKeys = saved.3
        }
        prefs.usesTabGroups = false
        prefs.splitView = false
        prefs.sidebar = false
        prefs.vimKeys = true
        for number in 1...count {
            if number > 1 { browser.newTab() }
            browser.tabs.last?.restore(url: URL(string: "about:blank#\(number)")!, title: "Tab \(number)")
        }
        browser.select(browser.tabs[0])
        try body(browser, browser.tabs)
    }

    private func shown(_ offers: [Suggestion]) -> [String] {
        offers.compactMap { if case .line(let shown, _, _) = $0.kind { return shown } else { return nil } }
    }

    // MARK: reading a line

    func testALineIsANameAndTheRestOfIt() {
        let named = VimCommandLine.read("tabn")
        XCTAssertTrue(named.naming)
        XCTAssertEqual(named.name, "tabn")
        XCTAssertEqual(named.head, "")

        let line = VimCommandLine.read("open  hello world ")
        XCTAssertFalse(line.naming)
        XCTAssertEqual(line.name, "open")
        XCTAssertEqual(line.head, "open  ", "the spaces after the name stay with it")
        XCTAssertEqual(line.words, "hello world", "the last parameter takes the rest of the line")
        XCTAssertEqual(line.rest, "hello world ")

        let led = VimCommandLine.read(" :b 2")
        XCTAssertEqual(led.name, "b", "spaces and a second : before the name are let go of")
        XCTAssertEqual(led.head, " :b ")
        XCTAssertEqual(led.words, "2")
    }

    // MARK: names

    func testANameShortNameOrTheOneItBeginsRuns() {
        withTabs { browser, _ in
            XCTAssertEqual(VimCommandLine.lookup("tabnew", in: browser)?.name, "tabnew")
            XCTAssertEqual(VimCommandLine.lookup("tabe", in: browser)?.name, "tabnew", "Vim's short name")
            XCTAssertEqual(VimCommandLine.lookup("Q", in: browser)?.name, "close", "any case")
            XCTAssertEqual(VimCommandLine.lookup("tabc", in: browser)?.name, "close", "the one it begins (tabclose)")
            XCTAssertNil(VimCommandLine.lookup("ta", in: browser), "begins more than one")
            XCTAssertEqual(VimCommandLine.lookup("scrolltobottom", in: browser)?.vim, .scrollToBottom, "a Vim key's, by Vimium's name")
            XCTAssertEqual(VimCommandLine.lookup("LinkHints.activateMode", in: browser)?.vim, .linkHints)
            XCTAssertEqual(VimCommandLine.lookup("view.sidebar", in: browser)?.menu, "view.sidebar", "a menu command, by its id")
            XCTAssertNil(VimCommandLine.lookup("removeRow", in: browser), "dd's means something only on a row")
            XCTAssertEqual(VimCommandLine.lookup("r", in: browser)?.name, "reload", "Vim's :r is reload here")
            let reload = VimCommandLine.lookup("reload", in: browser)
            XCTAssertEqual(reload?.title, "Reload the page", "Search's own before the Vim key's of the same name")
        }
    }

    func testNamesHalfTypedOfferWhatTheyBeginThenTitlesThenAbbreviations() {
        withTabs { browser, _ in
            let tab = VimCommandLine.named("tab", in: browser).map(\.name)
            XCTAssertEqual(Set(tab.prefix(4)), ["tabnew", "close", "tabnext", "tabprevious"], "close by its tabclose")
            XCTAssertEqual(VimCommandLine.named("tabo", in: browser).map(\.name), ["tabnew"],
                           "by its tabopen; no abbreviations while a name begins with it")
            let pin = VimCommandLine.named("pin", in: browser).map(\.name)
            XCTAssertEqual(pin.first, "pin")
            XCTAssertTrue(pin.contains("togglePinTab"), "a word of its title")
            XCTAssertTrue(VimCommandLine.named("sctb", in: browser).map(\.name).contains("scrollToBottom"), "letters in order")
            XCTAssertLessThanOrEqual(VimCommandLine.named("s", in: browser).count, VimCommandLine.limit)
        }
    }

    // MARK: the list and the form above it

    func testTheFormLightsWhatIsBeingTyped() {
        withTabs { browser, _ in
            let naming = VimCommandLine.answer("tabnew", in: browser)
            XCTAssertEqual(naming.hint, VimCommandHint(name: "tabnew", params: ["[address]"], lit: nil,
                                                       detail: "Open a new tab, with an address or a search"))
            let param = VimCommandLine.answer("tabnew git", in: browser)
            XCTAssertEqual(param.hint?.lit, 0)
            XCTAssertEqual(VimCommandLine.answer("buffer ", in: browser).hint?.params, ["{tab}"], "one it can't do without")
            XCTAssertNil(VimCommandLine.answer("tabo", in: browser).hint, "no command is named that yet")
            XCTAssertEqual(VimCommandLine.answer("tabn", in: browser).hint?.name, "tabnext", "a short name is its command's")
            XCTAssertEqual(VimCommandLine.answer("close now", in: browser).note, "close takes nothing after it")
            XCTAssertEqual(VimCommandLine.answer("nope ", in: browser).note, "Not a command: nope")
            XCTAssertEqual(VimCommandLine.answer("zzzzqq", in: browser).note, "No command matches zzzzqq")
        }
    }

    func testAParameterOffersWhatCanStandForIt() {
        withTabs { browser, tabs in
            let buffers = VimCommandLine.answer("b tab", in: browser).offers
            XCTAssertEqual(Set(shown(buffers)), ["Tab 2", "Tab 3", "Tab 4"], "the open tabs, as ⌘K has them")
            XCTAssertTrue(buffers.allSatisfy { $0.key.hasPrefix("b ") }, "each row the whole line, as typed")
            XCTAssertEqual(buffers.first { $0.key == "b Tab 3" }?.tab, tabs[2].id)

            let pages = VimCommandLine.answer("settings app", in: browser).offers
            XCTAssertEqual(shown(pages), ["Appearance"])
            XCTAssertEqual(pages.first?.key, "settings Appearance")

            let help = VimCommandLine.answer("help tabne", in: browser).offers
            XCTAssertEqual(shown(help).first, "tabnew")
        }
    }

    // MARK: Tab, as Vim's wildmenu

    func testTabGoesRoundTheRowsAndAKeyTypedEndsTheRound() {
        withTabs { browser, _ in
            browser.openCommandLine()
            XCTAssertTrue(browser.commanding)
            XCTAssertTrue(browser.editing, "over the page, as ⌘L")
            browser.typed = "tab"
            let rows = browser.offers
            XCTAssertGreaterThan(rows.count, 2)
            browser.walk(1)
            XCTAssertEqual(browser.typed, rows[0].key)
            XCTAssertEqual(browser.completed, rows[0].key, "the field shows the line, with nothing selected after it")
            XCTAssertEqual(browser.picked, 0)
            browser.walk(1)
            XCTAssertEqual(browser.typed, rows[1].key)
            XCTAssertEqual(browser.offers, rows, "the list stays while Tab goes round")
            browser.walk(-1)
            browser.walk(-1)
            XCTAssertEqual(browser.picked, rows.count - 1, "round from the top to the end")
            XCTAssertEqual(browser.typed, rows[rows.count - 1].key)

            browser.typed = "tabo"
            XCTAssertNil(browser.picked, "a key typed ends the round")
            XCTAssertEqual(browser.offers.count, 1)
            browser.walk(1)
            XCTAssertEqual(browser.typed, "tabnew ", "the only row taken, a space after it for what it takes")
            XCTAssertEqual(browser.typing.hint?.lit, 0)
        }
    }

    // MARK: Return

    func testReturnRunsTheLineAndPutsTheFieldAway() {
        withTabs { browser, tabs in
            browser.openCommandLine()
            browser.typed = "b Tab 3"
            browser.submit()
            XCTAssertEqual(browser.activeID, tabs[2].id)
            XCTAssertFalse(browser.commanding)
            XCTAssertFalse(browser.editing)
            XCTAssertEqual(VimCommandLine.history, ["b Tab 3"])

            browser.openCommandLine()
            browser.typed = "buffer 1"
            browser.submit()
            XCTAssertEqual(browser.activeID, tabs[0].id, "by its place in the tab list")

            browser.openCommandLine()
            browser.typed = "tabn"
            browser.submit()
            XCTAssertEqual(browser.activeID, tabs[1].id)

            browser.openCommandLine()
            browser.typed = "nextTab"
            browser.submit()
            XCTAssertEqual(browser.activeID, tabs[2].id, "a Vim key's command, as its key runs it")
        }
    }

    func testALineThatCantRunStaysToBePutRight() {
        withTabs { browser, _ in
            browser.openCommandLine()
            browser.typed = "nope"
            let refusals = browser.refusals
            browser.submit()
            XCTAssertTrue(browser.commanding, "still up")
            XCTAssertEqual(browser.typed, "nope", "with the line in it")
            XCTAssertEqual(browser.refusals, refusals + 1, "the field shivers")
            XCTAssertNotNil(browser.typing.commandNote)
            XCTAssertTrue(VimCommandLine.history.isEmpty, "only lines that ran are kept")

            browser.typed = "buffer"
            browser.submit()
            XCTAssertEqual(browser.typing.commandNote, "buffer {tab}: which tab?")
            browser.typed = "buffer nothing like it"
            browser.submit()
            XCTAssertEqual(browser.typing.commandNote, "No open tab matches nothing like it")

            browser.typed = "help tabnew"
            let before = browser.refusals
            browser.submit()
            XCTAssertEqual(browser.typing.commandNote, "tabnew [address]   Open a new tab, with an address or a search")
            XCTAssertEqual(browser.refusals, before, "help only answers")
            XCTAssertTrue(browser.commanding)
        }
    }

    func testEscapePutsTheCommandLineAwayAndBackspaceLeavesTheAddressField() {
        withTabs { browser, _ in
            browser.openCommandLine()
            browser.typed = "tabnew x"
            browser.dismiss()
            XCTAssertFalse(browser.commanding)
            XCTAssertFalse(browser.editing, "in one Escape, whatever was typed")

            browser.edit()
            browser.typed = ""
            browser.enterCommandLine(with: "")
            XCTAssertTrue(browser.commanding, "a : typed first in ⌘L's field")
            browser.leaveCommandLine()
            XCTAssertFalse(browser.commanding)
            XCTAssertTrue(browser.editing, "the field stays, for an address")
            browser.dismiss()
        }
    }

    func testOtherFieldsPutTheCommandLineAway() {
        withTabs { browser, _ in
            browser.openCommandLine()
            browser.summon()
            XCTAssertFalse(browser.commanding, "⌘K")
            browser.dismiss()
            browser.openCommandLine()
            browser.edit()
            XCTAssertFalse(browser.commanding, "⌘L")
        }
    }

    func testColonIsTheCommandLinesKey() {
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed(":"), .run(.command(.enterCommandMode)))
        XCTAssertEqual(VimCommand.enterCommandMode.group, .opening)
    }

    // MARK: lines run before

    func testLinesRunAreKeptNewestFirstOnce() {
        withTabs { browser, _ in
            for line in ["tabnext", "reload", "tabnext"] { VimCommandLine.remember(line, in: browser) }
            XCTAssertEqual(VimCommandLine.history, ["tabnext", "reload"])
            for number in 0..<(VimCommandLine.kept + 5) { VimCommandLine.remember("b \(number)", in: browser) }
            XCTAssertEqual(VimCommandLine.history.count, VimCommandLine.kept)
            XCTAssertEqual(VimCommandLine.history.first, "b \(VimCommandLine.kept + 4)")

            VimCommandLine.forget()
            VimCommandLine.remember("tabnext", in: browser)
            VimCommandLine.remember("reload", in: browser)
            let empty = VimCommandLine.answer("", in: browser).offers
            XCTAssertEqual(empty.map(\.key), ["reload", "tabnext"], "an empty line offers them")
            XCTAssertTrue(VimCommandLine.answer("tabn", in: browser).offers.contains { $0.key == "tabnext" && {
                if case .line(_, _, "clock.arrow.circlepath") = $0.kind { return true } else { return false }
            }($0) }, "and under the commands, those that begin with what is typed")
        }
    }
}
