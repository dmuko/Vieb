import AppKit
import XCTest
@testable import Search

/// :map and :unmap (VimMapLine.swift, docs/VIM.md 12.11): lines written into
/// Vim keys' mappings, the key's own lines out first.
@MainActor
final class VimMapLineTests: XCTestCase {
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
        let saved = (prefs.vimMappings, prefs.vimKeys, prefs.sidebar)
        defer {
            browser.closeAll()
            prefs.vimMappings = saved.0
            prefs.vimKeys = saved.1
            prefs.sidebar = saved.2
            VimCommandLine.forget()
        }
        prefs.vimKeys = true
        prefs.sidebar = false
        prefs.vimMappings = ""
        browser.tabs.first?.restore(url: URL(string: "about:blank#1")!, title: "Tab 1")
        try body(browser, prefs)
    }

    @discardableResult
    private func run(_ line: String, _ browser: Browser) -> VimCommandLine.Problem? {
        switch VimCommandLine.prepare(line, in: browser) {
        case .success(let go): go(); return nil
        case .failure(let problem): return problem
        }
    }

    func testMapWritesALineAndTakesTheKeysOwnOut() {
        withBrowser { browser, prefs in
            prefs.vimMappings = "\" mine\nmap <C-D> scrollDown\nunmap x\n"
            XCTAssertNil(run("map <c-d> scrollPageDown", browser))
            XCTAssertEqual(prefs.vimMappings, "\" mine\nunmap x\nmap <c-d> scrollPageDown",
                           "the key's own line out, however it was written; comments and the rest stay")
            XCTAssertEqual(browser.vim.map["<c-d>"], .command(.scrollPageDown), "and the keys have it")
            XCTAssertNil(run("map x removeTab", browser))
            XCTAssertEqual(prefs.vimMappings, "\" mine\nmap <c-d> scrollPageDown\nmap x removeTab", "unmap x out too")
        }
    }

    func testMapSaysWhatIsWrongAsTheFieldWould() {
        withBrowser { browser, prefs in
            XCTAssertEqual(run("map x nothingLikeIt", browser)?.message, "No command nothingLikeIt here: ? lists them, and Tab in :map completes them")
            XCTAssertEqual(run("map <a-x> removeTab", browser)?.message, "<a-x>: ⌥ and ⌘ aren't Vim's keys here")
            XCTAssertEqual(run("map x removeTab count=3", browser)?.message, "Options after a command (count=…) aren't read here")
            XCTAssertEqual(prefs.vimMappings, "", "nothing written")
        }
    }

    func testMapWithKeysAloneSaysWhatTheyDo() {
        withBrowser { browser, _ in
            let asked = run("map gt", browser)
            XCTAssertEqual(asked?.message, "gt  nextTab  Next tab")
            XCTAssertEqual(asked?.refused, false)
            XCTAssertEqual(run("map zz", browser)?.message, "zz isn't mapped")
            XCTAssertNil(run("map", browser))
            XCTAssertTrue(browser.vim.helping, "every key, as ? lists them")
            browser.vim.helping = false
        }
    }

    func testUnmapTakesTheLineOutOrWritesOne() {
        withBrowser { browser, prefs in
            prefs.vimMappings = "map zz removeTab"
            XCTAssertNil(run("unmap zz", browser))
            XCTAssertEqual(prefs.vimMappings, "", "a key of yours: its line out is all")
            XCTAssertNil(run("unmap x", browser))
            XCTAssertEqual(prefs.vimMappings, "unmap x", "a default's: an unmap line")
            XCTAssertNil(browser.vim.map["x"])
            XCTAssertEqual(run("unmap x", browser)?.message, "x isn't mapped")
            prefs.vimMappings = "map x reload"
            XCTAssertNil(run("unmap x", browser))
            XCTAssertEqual(prefs.vimMappings, "unmap x", "yours over a default: both go")
            XCTAssertEqual(run("unmap", browser)?.message, "unmap {keys}: which keys?")
        }
    }

    func testTheLeaderIsTheLeaderHoweverWritten() {
        withBrowser { browser, prefs in
            prefs.vimMappings = "let mapleader = \",\"\nmap <leader>x removeTab"
            XCTAssertNil(run("map ,x reload", browser))
            XCTAssertEqual(prefs.vimMappings, "let mapleader = \",\"\nmap ,x reload")
        }
    }

    func testTheListOffersKeysThenCommands() {
        withBrowser { browser, _ in
            let keys = VimCommandLine.answer("map gt", in: browser)
            XCTAssertTrue(keys.offers.contains { $0.key == "map gt " }, "the keys mapped now, to map again")
            XCTAssertEqual(keys.hint?.lit, 0)

            let commands = VimCommandLine.answer("map <c-d> scrollP", in: browser)
            XCTAssertEqual(commands.offers.map(\.key), ["map <c-d> scrollPageDown", "map <c-d> scrollPageUp"])
            XCTAssertEqual(commands.hint?.lit, 1)
            XCTAssertEqual(commands.hint?.params, ["[keys]", "[command]"])
            XCTAssertEqual(VimCommandLine.answer("map x reload", in: browser).hint?.detail, "x: Reload")
            XCTAssertEqual(VimCommandLine.answer("map x ", in: browser).hint?.detail, "x is removeTab now: Close tab")

            let unmap = VimCommandLine.answer("unmap gt", in: browser)
            XCTAssertTrue(unmap.offers.contains { $0.key == "unmap gt" })
            XCTAssertEqual(unmap.hint?.params, ["{keys}"])
        }
    }

    func testUnmapOffersOnlyWhatItCanTake() {
        withBrowser { browser, _ in
            // A list's own keys (dd) are no line's to map or unmap: not
            // offered, wherever the command line is typed.
            XCTAssertNil(VimMapLine.every("", prefs: browser.prefs)["dd"])
            let line = VimCommandLine.read("unmap d")
            let rows = VimMapLine.keyRows(line, map: VimMapLine.every("", prefs: browser.prefs).merging(["dd": .command(.removeRow)]) { a, _ in a },
                                          leader: "<space>")
            XCTAssertTrue(rows.contains { $0.key == "unmap dd" }, "the filter itself doesn't know lists")
            XCTAssertFalse(VimMapLine.keyRows(line, in: browser).contains { $0.key == "unmap dd" })
        }
    }

    func testKeysAreFoundHoweverTheyAreWritten() {
        let leader = "<space>"
        XCTAssertTrue(VimMapLine.begins("<c-d>", with: "<C-", leader: leader), "a name half typed, any case")
        XCTAssertTrue(VimMapLine.begins("<c-d>", with: "<C-D>", leader: leader))
        XCTAssertTrue(VimMapLine.begins("<space>s", with: "<leader>", leader: leader), "<leader> is the leader")
        XCTAssertTrue(VimMapLine.begins("<space>s", with: "<lea", leader: leader), "and half typed")
        XCTAssertTrue(VimMapLine.begins("<space>s", with: "<Leader>s", leader: leader))
        XCTAssertTrue(VimMapLine.begins(",t", with: "<leader>", leader: ","))
        XCTAssertFalse(VimMapLine.begins("<c-d>", with: "<c-u", leader: leader))
        XCTAssertFalse(VimMapLine.begins("gt", with: "<", leader: leader))
        XCTAssertTrue(VimMapLine.begins("gt", with: "", leader: leader))
        XCTAssertTrue(VimMapLine.begins("gt", with: "g", leader: leader))
    }

    func testFromTheCommandLine() {
        withBrowser { browser, prefs in
            browser.openCommandLine()
            browser.typed = "map ö enterCommandMode"
            browser.submit()
            XCTAssertFalse(browser.commanding)
            XCTAssertEqual(prefs.vimMappings, "map ö enterCommandMode")
            XCTAssertEqual(browser.vim.map["ö"], .command(.enterCommandMode))
        }
    }

    // MARK: what keys can be mapped to (docs/VIM.md 13)

    private func key(_ characters: String, code: UInt16) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                         characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }

    func testAMappingNamesAnyCommandOrWritesALine() {
        XCTAssertEqual(VimMappings("map <leader>, settings").changes, [.map("<leader>,", .line("settings", run: true))],
                       "the command line's own, by name")
        XCTAssertEqual(VimMappings("map x reload").changes, [.map("x", .command(.reload))], "Vimium's name first")
        XCTAssertEqual(VimMappings("map x View.Reader").changes, [.map("x", .line("view.reader", run: true))],
                       "a menu's by its id, any case")
        XCTAssertEqual(VimMappings("map x q").changes, [.map("x", .line("close", run: true))], "a short name is its command")
        XCTAssertEqual(VimMappings("map x buffer").changes, [.map("x", .line("buffer ", run: false))],
                       "one that can't go without what it takes waits in the command line for it")
        XCTAssertEqual(VimMappings("map <leader>g :open github.com/dmuko<CR>").changes,
                       [.map("<leader>g", .line("open github.com/dmuko", run: true))], "a line as Vim's")
        XCTAssertEqual(VimMappings("map <leader>o :open<space>").changes, [.map("<leader>o", .line("open ", run: false))],
                       "no <cr>: into the command line, a space at the end as <space>")
        XCTAssertEqual(VimMappings("map <leader>s :set vim.hints=asdf<cr>").changes,
                       [.map("<leader>s", .line("set vim.hints=asdf", run: true))])
        XCTAssertEqual(VimMappings("map ö :").changes, [.map("ö", .line("", run: false))], "an empty command line")
        XCTAssertEqual(VimMappings("map x :tabc<cr>").changes, [.map("x", .line("tabc", run: true))],
                       "a name begun, as the line takes it")
    }

    func testALineThatIsntOneSaysWhy() {
        let hint = ": ? lists them, and Tab in :map completes them"
        XCTAssertEqual(VimMappings("map x nothingLikeIt").problems.first?.message, "No command nothingLikeIt here" + hint)
        XCTAssertEqual(VimMappings("map x :nothingLikeIt<cr>").problems.first?.message, "No command nothingLikeIt here" + hint)
        XCTAssertEqual(VimMappings("map x :<cr>").problems.first?.message, "Nothing to run after the :")
        XCTAssertEqual(VimMappings("map x :reload<cr>:back<cr>").problems.first?.message, "<cr> ends the line: one line a key")
        XCTAssertEqual(VimMappings("map x settings now").problems.first?.message,
                       "Options after a command (count=…) aren't read here", "words after a name: a line wants its :")
    }

    func testWrittenAsALineWritesIt() {
        XCTAssertEqual(VimAction.command(.reload).written, "reload")
        XCTAssertEqual(VimAction.line("settings", run: true).written, "settings")
        XCTAssertEqual(VimAction.line("open github.com", run: true).written, ":open github.com<cr>")
        XCTAssertEqual(VimAction.line("open  ", run: false).written, ":open<space><space>")
        XCTAssertEqual(VimAction.line("buffer ", run: false).written, ":buffer<space>")
        for written in ["map x :open github.com<cr>", "map x :open<space>", "map x settings", "map x :buffer<space>"] {
            guard case .map(_, let action) = VimMappings(written).changes.first else { return XCTFail(written) }
            XCTAssertEqual(VimMappings("map x " + action.written).changes.first, .map("x", action), "\(written) reads back")
        }
    }

    func testKeysMappedToALineRunIt() {
        withBrowser { browser, prefs in
            prefs.vimMappings = "map <leader>, settings\nmap zo :open<space>"
            XCTAssertNil(VimMappings(prefs.vimMappings).problems.first)
            XCTAssertEqual(browser.vim.map["<space>,"], .line("settings", run: true))
            XCTAssertFalse(browser.tuning)
            XCTAssertTrue(browser.vim.take(key(" ", code: 49), typing: false), "the leader")
            XCTAssertTrue(browser.vim.take(key(",", code: 43), typing: false))
            XCTAssertTrue(browser.tuning, "␣, opened Settings")
            browser.tuning = false

            XCTAssertTrue(browser.vim.take(key("z", code: 6), typing: false))
            XCTAssertTrue(browser.vim.take(key("o", code: 31), typing: false))
            XCTAssertTrue(browser.commanding, "zo: the command line")
            XCTAssertEqual(browser.typed, "open ", "with the line in it")
            browser.closeCommandLine()

            prefs.vimMappings = "map zq :tabnew<cr>"
            let tabs = browser.tabs.count
            XCTAssertTrue(browser.vim.take(key("z", code: 6), typing: false))
            XCTAssertTrue(browser.vim.take(key("q", code: 12), typing: false))
            XCTAssertEqual(browser.tabs.count, tabs + 1, ":tabnew<cr> ran")
        }
    }

    func testMapCompletesEveryKindAfterTheKeys() {
        withBrowser { browser, _ in
            let named = VimCommandLine.answer("map <leader>, sett", in: browser).offers.map(\.key)
            XCTAssertEqual(named.first, "map <leader>, settings")
            let menus = VimCommandLine.answer("map x view.rea", in: browser).offers.map(\.key)
            XCTAssertEqual(menus.first, "map x view.reader")
            let lines = VimCommandLine.answer("map x :tabn", in: browser).offers.map(\.key)
            XCTAssertEqual(lines.first, "map x :tabnext<cr>", "a line's command, <cr> after one that takes nothing")
            XCTAssertTrue(lines.contains("map x :tabnew "), "and a space after one that takes something")
            XCTAssertEqual(VimCommandLine.answer("map x settings", in: browser).hint?.detail, "x: Open Settings, on a page or a setting's row")
            XCTAssertNil(run("map <leader>, settings", browser))
            XCTAssertEqual(browser.vim.map["<space>,"], .line("settings", run: true))
            XCTAssertEqual(run("map <leader>,", browser)?.message, "<leader>,  settings  Open Settings, on a page or a setting's row")
            XCTAssertNil(run("map zg :open github.com<cr>", browser), "a line's words, from the command line too")
            XCTAssertEqual(browser.vim.map["zg"], .line("open github.com", run: true))
        }
    }

    // MARK: the mappings' field (VimMapField.swift)

    private func complete(_ text: String, _ browser: Browser) -> VimMapLine.FieldCompletion? {
        // The caret where | is.
        let caret = (text as NSString).range(of: "|").location
        return VimMapLine.complete(text.replacingOccurrences(of: "|", with: ""), caret: caret, in: browser)
    }

    func testTheFieldCompletesTheLineTheCaretIsIn() {
        withBrowser { browser, _ in
            let begun = complete("\" mine\nun|", browser)
            XCTAssertEqual(begun?.rows.map(\.insert), ["unmap ", "unmapAll"], "a line's first word")
            XCTAssertEqual(begun?.range, NSRange(location: 7, length: 2), "the word up to the caret")

            let named = complete("map <leader>, sett|\nmap x reload", browser)
            XCTAssertEqual(named?.rows.first?.insert, "settings", "after the keys, what they can be mapped to")
            XCTAssertEqual(named?.range, NSRange(location: 14, length: 4))
            XCTAssertEqual(complete("map x view.rea|", browser)?.rows.first?.insert, "view.reader")
            XCTAssertEqual(complete("map x :tabn|", browser)?.rows.first?.insert, ":tabnext<cr>", "a line, after its :")
            XCTAssertEqual(complete("map x |", browser)?.rows.count, VimMapLine.fieldLimit, "everything, for nothing typed")
            XCTAssertEqual(complete("map x reading|", browser)?.rows.first?.insert, "reader", "by the words of what it does")

            XCTAssertNil(complete("map x settings|", browser), "nothing more to it")
            XCTAssertNil(complete("map x :open git|", browser), "a line's words are its own")
            XCTAssertNil(complete("map x|", browser), "the keys are yours")
            XCTAssertNil(complete("|", browser))
            XCTAssertNil(complete("let mapleader = |", browser))

            let unmapped = complete("map zz reload\nunmap z|", browser)
            XCTAssertEqual(unmapped?.rows.map(\.insert), ["zz"], "unmap's keys, those mapped in the field too")
            XCTAssertEqual(unmapped?.rows.first?.keys, "reload")
        }
    }
}

