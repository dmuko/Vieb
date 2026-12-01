import AppKit
import XCTest
@testable import Search

/// :set (VimSet.swift, docs/VIM.md 12.6): every row of Settings by its id,
/// read and written as Vim's :set writes them.
@MainActor
final class VimSetTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        _ = NSApplication.shared
    }

    private func withBrowser(_ body: (Browser, Preferences) throws -> Void) rethrows {
        NSApp.setActivationPolicy(.prohibited)
        let browser = Browser(record: WindowRecord())
        let prefs = browser.prefs
        let saved = (prefs.showsTabShortcuts, prefs.glyph, prefs.pageZoom, prefs.glassClear, prefs.vimHintCharacters,
                     prefs.keepsSignIns, prefs.shiftEngine, prefs.tabLife, prefs.vimKeys)
        defer {
            browser.closeAll()
            prefs.showsTabShortcuts = saved.0
            prefs.glyph = saved.1
            prefs.pageZoom = saved.2
            prefs.glassClear = saved.3
            prefs.vimHintCharacters = saved.4
            prefs.keepsSignIns = saved.5
            prefs.shiftEngine = saved.6
            prefs.tabLife = saved.7
            prefs.vimKeys = saved.8
            VimCommandLine.forget()
        }
        prefs.vimKeys = true
        browser.tabs.first?.restore(url: URL(string: "about:blank#1")!, title: "Tab 1")
        try body(browser, prefs)
    }

    @discardableResult
    private func set(_ words: String, _ browser: Browser) -> VimCommandLine.Problem? {
        switch VimSet.prepare(words, in: browser) {
        case .success(let run): run(); return nil
        case .failure(let problem): return problem
        }
    }

    // MARK: every row

    func testEveryRowOfSettingsIsInTheTable() {
        let ids = Set(VimSet.rows.map(\.id))
        let missing = ids.subtracting(VimSet.settings.keys).sorted()
        XCTAssertEqual(missing, [], "rows of SettingsIndex :set doesn't know: add them to VimSet.settings")
        // Rows SettingsIndex.offered drops on Macs without the feature stay in
        // VimSet.settings so :set knows them on Macs that have them. Upstream
        // update/news rows are offered in tests (Store.testing -> Brand.offersUpstream).
        let conditional: Set<String> = ["privacy.clickIDs", "privacy.gpc", "privacy.httpsFirst", "tabs.tidy"]
        let unknown = Set(VimSet.settings.keys).subtracting(ids).subtracting(conditional).sorted()
        XCTAssertEqual(unknown, [], "names in VimSet.settings that SettingsIndex has no row for")
    }

    func testEveryChoiceHasValuesAndReadsOneOfThem() {
        withBrowser { _, prefs in
            for (id, setting) in VimSet.settings where setting.kind == .choice || setting.kind == .toggle {
                XCTAssertFalse(setting.values.isEmpty, id)
                XCTAssertTrue(setting.values.map(\.name).contains(setting.read(prefs)), "\(id) reads \(setting.read(prefs))")
            }
        }
    }

    // MARK: reading a word

    func testWordsReadAsVims() {
        XCTAssertEqual(VimSet.read("tabs.shortcuts"), .name("tabs.shortcuts"))
        XCTAssertEqual(VimSet.read("notabs.shortcuts"), .off("tabs.shortcuts"))
        XCTAssertEqual(VimSet.read("notifications.ask"), .name("notifications.ask"), "a setting's own name before no")
        XCTAssertEqual(VimSet.read("tabs.shortcuts!"), .flip("tabs.shortcuts"))
        XCTAssertEqual(VimSet.read("invtabs.shortcuts"), .flip("tabs.shortcuts"))
        XCTAssertEqual(VimSet.read("glyph?"), .show("glyph"))
        XCTAssertEqual(VimSet.read("glyph=icons"), .value("glyph", "icons"))
        XCTAssertEqual(VimSet.read("glyph:icons"), .value("glyph", "icons"), "Vim takes : too")
    }

    // MARK: setting

    func testASwitchGoesOnOffAndTheOtherWay() {
        withBrowser { browser, prefs in
            prefs.showsTabShortcuts = false
            XCTAssertNil(set("tabs.shortcuts", browser))
            XCTAssertTrue(prefs.showsTabShortcuts)
            XCTAssertNil(set("notabs.shortcuts", browser))
            XCTAssertFalse(prefs.showsTabShortcuts)
            XCTAssertNil(set("tabs.shortcuts!", browser))
            XCTAssertTrue(prefs.showsTabShortcuts)
            XCTAssertNil(set("tabs.shortcuts=off", browser))
            XCTAssertFalse(prefs.showsTabShortcuts)
            XCTAssertEqual(set("tabs.shortcuts=maybe", browser)?.message, "tabs.shortcuts takes on or off, not maybe")
        }
    }

    func testASwitchTheOtherWayRoundReadsAsItsRow() {
        withBrowser { browser, prefs in
            prefs.keepsSignIns = true
            XCTAssertEqual(VimSet.settings["sites.keep"]?.read(prefs), "off", "Settings' switch is off while sign-ins are kept")
            XCTAssertNil(set("sites.keep", browser))
            XCTAssertFalse(prefs.keepsSignIns)
        }
    }

    func testAChoiceByNameAndTheNextOne() {
        withBrowser { browser, prefs in
            XCTAssertNil(set("glyph=icons", browser))
            XCTAssertEqual(prefs.glyph, .icons)
            XCTAssertNil(set("glyph=LETTERS", browser), "any case")
            XCTAssertEqual(prefs.glyph, .letters)
            XCTAssertNil(set("glyph!", browser))
            XCTAssertEqual(prefs.glyph, .icons, "the next")
            XCTAssertNil(set("glyph!", browser))
            XCTAssertEqual(prefs.glyph, .letters, "round to the first")
            XCTAssertEqual(set("glyph=emoji", browser)?.message, "glyph takes letters, icons, not emoji")
            XCTAssertEqual(set("noglyph", browser)?.message, "No setting noglyph: :set and Tab lists them",
                           "no is for switches")

            XCTAssertNil(set("search.shift=off", browser))
            XCTAssertNil(prefs.shiftEngine)
            XCTAssertNil(set("search.shift=kagi", browser))
            XCTAssertEqual(prefs.shiftEngine, .kagi)
            XCTAssertNil(set("tabs.close.after=week", browser))
            XCTAssertEqual(prefs.tabLife, .week)
        }
    }

    func testNumbersInTheirRange() {
        withBrowser { browser, prefs in
            XCTAssertNil(set("window.glass.clear=0.5", browser))
            XCTAssertEqual(prefs.glassClear, 0.5)
            XCTAssertEqual(set("window.glass.clear=2", browser)?.message, "window.glass.clear takes 0 to 1, not 2")
            XCTAssertNil(set("pageZoom=110", browser))
            XCTAssertEqual(prefs.pageZoom, 1.1, accuracy: 0.0001)
            XCTAssertNil(set("pageZoom=125%", browser))
            XCTAssertEqual(prefs.pageZoom, 1.25, accuracy: 0.0001)
            XCTAssertNil(set("pageZoom=1.5", browser), "a factor too")
            XCTAssertEqual(prefs.pageZoom, 1.5, accuracy: 0.0001)
            XCTAssertNotNil(set("pageZoom=111", browser), "only Settings' own steps")
            XCTAssertEqual(VimSet.settings["pageZoom"]?.read(prefs), "150%")
        }
    }

    func testLettersAreWrittenAsTheyAre() {
        withBrowser { browser, prefs in
            XCTAssertNil(set("vim.hints=asdfjkl", browser))
            XCTAssertEqual(prefs.vimHintCharacters, "asdfjkl")
            XCTAssertNotNil(set("vim.hints=", browser), "never nothing")
        }
    }

    func testAskingAnswersWithTheFieldStillUp() {
        withBrowser { browser, prefs in
            prefs.glyph = .letters
            prefs.showsTabShortcuts = true
            let asked = set("glyph? tabs.shortcuts?", browser)
            XCTAssertEqual(asked?.message, "glyph=letters  tabs.shortcuts=on")
            XCTAssertEqual(asked?.refused, false, "an answer, not a refusal")
            XCTAssertEqual(set("glyph", browser)?.message, "glyph=letters", "a choice's name alone shows it")
        }
    }

    func testAskingAndChangingOnOneLineSaysTheAnswer() {
        withBrowser { browser, prefs in
            prefs.glyph = .letters
            prefs.showsTabShortcuts = false
            XCTAssertNil(set("glyph? tabs.shortcuts", browser), "the change runs")
            XCTAssertTrue(prefs.showsTabShortcuts)
            XCTAssertEqual(browser.announcement, "glyph=letters", "and the answer isn't dropped")
        }
    }

    func testALineWithAMistakeChangesNothing() {
        withBrowser { browser, prefs in
            prefs.showsTabShortcuts = false
            XCTAssertNotNil(set("tabs.shortcuts glyph=nope", browser))
            XCTAssertFalse(prefs.showsTabShortcuts, "checked before anything changes")
            XCTAssertNil(set("tabs.shortcuts glyph=icons", browser))
            XCTAssertTrue(prefs.showsTabShortcuts)
            XCTAssertEqual(prefs.glyph, .icons)
            XCTAssertEqual(set("nothing.here", browser)?.message, "No setting nothing.here: :set and Tab lists them")
        }
    }

    func testOneSetInSettingsOpensItsRow() {
        withBrowser { browser, _ in
            XCTAssertNil(set("icloud", browser))
            XCTAssertEqual(browser.settingsRow, "icloud", "Settings, on its row")
            XCTAssertTrue(browser.tuning)
            XCTAssertNotNil(set("icloud tabs.shortcuts", browser), "only alone")
        }
    }

    // MARK: the list and the form

    func testTheListCompletesNamesThenValues() {
        withBrowser { browser, prefs in
            let hints = VimSet.values(for: "vim.h", head: "set ", in: browser)
            XCTAssertEqual(hints.first?.key, "set vim.hints=", "a value to type next: its =")
            let switches = VimSet.values(for: "tabs.shortc", head: "set ", in: browser)
            XCTAssertEqual(switches.first?.key, "set tabs.shortcuts", "a switch: nothing after it")
            let off = VimSet.values(for: "notabs.shortc", head: "set ", in: browser)
            XCTAssertEqual(off.first?.key, "set notabs.shortcuts")
            let only = VimSet.values(for: "iclou", head: "set ", in: browser)
            if case .line(_, let keys, _) = only.first?.kind { XCTAssertEqual(keys, "Settings") } else { XCTFail() }

            prefs.glyph = .letters
            let values = VimSet.values(for: "tabs.shortcuts glyph=", head: "set ", in: browser)
            XCTAssertEqual(values.map(\.key), ["set tabs.shortcuts glyph=letters", "set tabs.shortcuts glyph=icons"],
                           "the words before stay")
            XCTAssertTrue(values[0].title.hasSuffix("(now)"))
            XCTAssertEqual(VimSet.values(for: "glyph=i", head: "set ", in: browser).map(\.key), ["set glyph=icons"])

            // no is the start of notifications.ask as well as of a no.
            let no = VimSet.values(for: "no", head: "set ", in: browser).map(\.key)
            XCTAssertTrue(no.contains("set notifications.ask"), "\(no)")
            let notifi = VimSet.values(for: "notifi", head: "set ", in: browser).map(\.key)
            XCTAssertEqual(notifi.first, "set notifications.ask")
            // Only a switch can be turned off: no noglyph.
            XCTAssertFalse(VimSet.values(for: "nogly", head: "set ", in: browser).map(\.key).contains("set noglyph"))
            XCTAssertTrue(VimSet.named("no").filter(\.negated).allSatisfy { VimSet.settings[$0.item.id]?.kind == .toggle })

            let named = VimSet.found("vimium").map(\.id)
            XCTAssertTrue(named.contains("vim.keys"), "the words Find a setting knows")
        }
    }

    func testTheFormSaysWhatTheSettingIsNow() {
        withBrowser { browser, prefs in
            prefs.glyph = .letters
            let detail = VimSet.detail(for: "glyph=", in: browser)
            XCTAssertTrue(detail?.contains(": letters, takes letters, icons") == true, detail ?? "")
            XCTAssertTrue(VimSet.detail(for: "icloud", in: browser)?.contains("Sync with iCloud is turned on and off") == true)
            XCTAssertNil(VimSet.detail(for: "nothing", in: browser))
        }
    }

    // MARK: from the command line

    func testSetRunsFromTheCommandLine() {
        withBrowser { browser, prefs in
            browser.openCommandLine()
            browser.typed = "set glyph=icons"
            XCTAssertEqual(browser.typing.hint?.params, ["{setting}[=value]…"])
            XCTAssertTrue(browser.typing.hint?.detail.contains("takes letters, icons") == true)
            browser.submit()
            XCTAssertEqual(prefs.glyph, .icons)
            XCTAssertFalse(browser.commanding)

            browser.openCommandLine()
            browser.typed = "set vim.h"
            XCTAssertGreaterThan(browser.offers.count, 1, "vim.hints and vim.help")
            browser.walk(1)
            XCTAssertEqual(browser.typed, "set vim.hints=")
            XCTAssertTrue(browser.typing.hint?.detail.contains("takes some letters") == true,
                          "the form follows the row Tab wrote")
            browser.dismiss()

            browser.openCommandLine()
            browser.typed = "se glyph?"
            browser.submit()
            XCTAssertTrue(browser.commanding, "asked: the answer, the field still up")
            XCTAssertEqual(browser.typing.commandNote, "glyph=icons")
            browser.dismiss()

            browser.openCommandLine()
            browser.typed = "settings vim.keys"
            browser.submit()
            XCTAssertEqual(browser.settingsRow, "vim.keys", ":settings opens on a setting's row too")
        }
    }
}
