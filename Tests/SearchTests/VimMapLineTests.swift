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
            XCTAssertEqual(browser.vim.map["<c-d>"], .scrollPageDown, "and the keys have it")
            XCTAssertNil(run("map x removeTab", browser))
            XCTAssertEqual(prefs.vimMappings, "\" mine\nmap <c-d> scrollPageDown\nmap x removeTab", "unmap x out too")
        }
    }

    func testMapSaysWhatIsWrongAsTheFieldWould() {
        withBrowser { browser, prefs in
            XCTAssertEqual(run("map x nothingLikeIt", browser)?.message, "No command nothingLikeIt here")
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
            let rows = VimMapLine.keyRows(line, map: VimMapLine.every("", prefs: browser.prefs).merging(["dd": .removeRow]) { a, _ in a },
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
            XCTAssertEqual(browser.vim.map["ö"], .enterCommandMode)
        }
    }
}
