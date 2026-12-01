import AppKit
import XCTest
@testable import Search

/// A field's keys (imap, docs/VIM.md 14): imap jj <esc> read from the
/// mappings and the command line, and jj typed in a field pressing Escape,
/// the first j held back until the next key says what it is.
@MainActor
final class VimFieldKeysTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        _ = NSApplication.shared
    }

    private func key(_ characters: String, code: UInt16 = 0, flags: NSEvent.ModifierFlags = [],
                     repeating: Bool = false, up: Bool = false) -> NSEvent {
        NSEvent.keyEvent(with: up ? .keyUp : .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                         windowNumber: 0, context: nil, characters: characters,
                         charactersIgnoringModifiers: characters, isARepeat: repeating, keyCode: code)!
    }

    /// A window's keys with these mappings, what goes on to the field and
    /// what is pressed caught rather than sent.
    private func withVim(_ mappings: String,
                         _ body: (Browser, VimKeys, _ resent: () -> [String], _ pressed: () -> [String]) throws -> Void) rethrows {
        NSApp.setActivationPolicy(.prohibited)
        let browser = Browser(record: WindowRecord())
        browser.activeID = UUID()
        let prefs = browser.prefs
        let saved = (prefs.vimMappings, prefs.vimKeys)
        defer {
            browser.closeAll()
            prefs.vimMappings = saved.0
            prefs.vimKeys = saved.1
            VimCommandLine.forget()
        }
        prefs.vimKeys = true
        prefs.vimMappings = mappings
        let vim = browser.vim
        var resent: [String] = []
        var pressed: [String] = []
        vim.resend = { resent.append(($0.type == .keyUp ? "↑" : "") + ($0.characters ?? "")) }
        vim.press = { events in
            pressed += events.filter { $0.type == .keyDown }.map { VimKeys.name(of: $0) ?? "code \($0.keyCode)" }
        }
        try body(browser, vim, { resent }, { pressed })
    }

    // MARK: the lines

    func testImapReadsKeysPressingKeys() {
        let mappings = VimMappings("imap jj <esc>\ninoremap jk <Esc>\nimap <c-l> <tab>\nimap ;; <esc><cr>\nimap kj <Return>")
        XCTAssertEqual(mappings.problems, [])
        XCTAssertEqual(mappings.insertMap, [
            "jj": .keys(["<esc>"]), "jk": .keys(["<esc>"]), "<c-l>": .keys(["<tab>"]),
            ";;": .keys(["<esc>", "<cr>"]), "kj": .keys(["<cr>"]),
        ])
        XCTAssertNil(mappings.applied(to: VimCommand.defaults)["jj"], "the usual keys don't have them")
        XCTAssertEqual(mappings.applied(to: VimCommand.defaults)["j"], .command(.scrollDown))
    }

    func testIunmapAndTheLeader() {
        let mappings = VimMappings("let mapleader = \",\"\nimap <leader>j <esc>\nimap jj <esc>\niunmap jj\nunmapAll")
        XCTAssertEqual(mappings.problems, [])
        XCTAssertEqual(mappings.insertMap, [",j": .keys(["<esc>"])], "unmapAll is the usual keys' alone")
    }

    func testImapSaysWhatIsWrong() {
        let mappings = VimMappings("imap jj reload\nimap jj\nimap <esc> <cr>\nimap jj <esc> <esc>\nmap jj <esc>\niunmap\nimap jj <c-x>")
        XCTAssertEqual(mappings.problems.map(\.message), [
            VimMappings.pressing,
            "imap needs keys and the keys they press: imap jj <esc>",
            "Escape stays Escape",
            VimMappings.pressing,
            "Keys pressing keys go in a field's mappings: imap jj <esc>",
            "iunmap needs one key: iunmap jj",
            VimMappings.pressing,
        ])
        XCTAssertEqual(mappings.insertMap, [:])
    }

    func testWrittenAndTitled() {
        XCTAssertEqual(VimAction.keys(["<esc>"]).written, "<esc>")
        XCTAssertEqual(VimAction.keys(["<esc>", "<cr>"]).title, "Press Escape Return")
    }

    // MARK: the command line

    private func run(_ line: String, _ browser: Browser) -> VimCommandLine.Problem? {
        switch VimCommandLine.prepare(line, in: browser) {
        case .success(let go): go(); return nil
        case .failure(let problem): return problem
        }
    }

    func testImapFromTheCommandLineKeepsMapsLinesApart() {
        withVim("map jj reload\nimap jj <cr>") { browser, _, _, _ in
            XCTAssertNil(run("imap jj <esc>", browser))
            XCTAssertEqual(browser.prefs.vimMappings, "map jj reload\nimap jj <esc>", "map's jj stays")
            XCTAssertEqual(run("imap jj", browser)?.message, "jj  <esc>  Press Escape")
            XCTAssertEqual(run("imap jj reload", browser)?.message, VimMappings.pressing)
            XCTAssertNil(run("inoremap kj <esc>", browser))
            XCTAssertNil(run("iunmap jj", browser))
            XCTAssertEqual(browser.prefs.vimMappings, "map jj reload\nimap kj <esc>", "no default to unmap")
            XCTAssertEqual(run("iunmap jj", browser)?.message, "jj isn't mapped in a field")
            XCTAssertNil(run("unmap jj", browser))
            XCTAssertEqual(browser.prefs.vimMappings, "imap kj <esc>", "unmap is map's alone")
        }
    }

    func testTheListOffersWhatImapPresses() {
        withVim("imap jj <esc>") { browser, _, _, _ in
            XCTAssertEqual(VimMapLine.pressRows("").map(\.written), ["<esc>", "<cr>", "<tab>", "<bs>"])
            XCTAssertEqual(VimMapLine.pressRows("<e").map(\.written), ["<esc>"])
            XCTAssertEqual(VimMapLine.pressRows("<esc><").map(\.written), ["<esc><esc>", "<esc><cr>", "<esc><tab>", "<esc><bs>"])
            XCTAssertEqual(VimMapLine.pressRows("reload"), [])
            let answer = VimCommandLine.answer("iunmap ", in: browser)
            XCTAssertEqual(answer.offers.map(\.key), ["iunmap jj"], "iunmap offers a field's keys")
        }
    }

    func testTheFieldCompletesImap() {
        withVim("") { browser, _, _, _ in
            @MainActor func complete(_ text: String) -> VimMapLine.FieldCompletion? {
                let caret = (text as NSString).range(of: "|").location
                return VimMapLine.complete(text.replacingOccurrences(of: "|", with: ""), caret: caret, in: browser)
            }
            XCTAssertEqual(complete("i|")?.rows.map(\.insert), ["imap ", "iunmap "])
            XCTAssertEqual(complete("imap jj <e|")?.rows.map(\.insert), ["<esc>"])
            XCTAssertEqual(complete("imap jj |")?.rows.count, 4)
            XCTAssertNil(complete("imap jj <esc>|"), "nothing more to it")
            XCTAssertNil(complete("imap jj|"), "the keys are yours")
            XCTAssertEqual(complete("imap jj <esc>\niunmap j|")?.rows.map(\.insert), ["jj"])
        }
    }

    // MARK: typed in a field

    func testJJInAFieldPressesEscapeAndTheFieldNeverSeesIt() {
        withVim("imap jj <esc>") { _, vim, resent, pressed in
            XCTAssertFalse(vim.take(key("a", code: 0), typing: true), "a is the field's")
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true), "the first j held back")
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            XCTAssertEqual(resent(), [], "no j into the field")
            XCTAssertEqual(pressed(), ["<esc>"])
        }
    }

    func testAKeyThatIsntTheRestLetsTheHeldOneGoFirst() {
        withVim("imap jj <esc>") { _, vim, resent, pressed in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            XCTAssertFalse(vim.take(key("x", code: 7), typing: true), "x goes on as typed")
            XCTAssertEqual(resent(), ["j"], "after the j held, before x")
            XCTAssertEqual(pressed(), [])
        }
    }

    func testAKeyStartingAgainHoldsItselfAndLetsTheOldGo() {
        withVim("imap jk <esc>") { _, vim, resent, pressed in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true), "the second j may be jk's")
            XCTAssertEqual(resent(), ["j"])
            XCTAssertTrue(vim.take(key("k", code: 40), typing: true))
            XCTAssertEqual(resent(), ["j"])
            XCTAssertEqual(pressed(), ["<esc>"])
        }
    }

    func testAHeldKeyGoesOnAfterASecond() {
        withVim("imap jj <esc>") { _, vim, resent, _ in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            let gone = expectation(description: "a second")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { gone.fulfill() }
            wait(for: [gone], timeout: 3)
            XCTAssertEqual(resent(), ["j"])
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true), "the next j is held again")
            XCTAssertEqual(resent(), ["j"], "and the one before isn't sent twice")
        }
    }

    func testAClickLetsTheHeldKeyGo() {
        withVim("imap jj <esc>") { _, vim, resent, _ in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            vim.letGoHeld()
            XCTAssertEqual(resent(), ["j"])
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true), "held again: the j before is gone")
        }
    }

    func testCommandAndHeldKeysGoOnAsTheyCame() {
        withVim("imap jj <esc>") { _, vim, resent, _ in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            XCTAssertFalse(vim.take(key("a", code: 0, flags: .command), typing: true), "⌘A is Search's")
            XCTAssertEqual(resent(), ["j"], "the j first")
            XCTAssertFalse(vim.take(key("j", code: 38, repeating: true), typing: true), "held down, j is typed")
        }
    }

    func testNotInVimsOwnKeys() {
        withVim("imap jj <esc>") { _, vim, _, pressed in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: false), "j scrolls")
            XCTAssertTrue(vim.take(key("j", code: 38), typing: false))
            XCTAssertEqual(pressed(), [], "jj isn't Escape outside a field")
        }
    }

    func testInIJJPressesEscapeToo() {
        withVim("imap jj <esc>") { _, vim, _, pressed in
            XCTAssertTrue(vim.take(key("i", code: 34), typing: false))
            XCTAssertTrue(vim.inserting)
            XCTAssertTrue(vim.take(key("j", code: 38), typing: false))
            XCTAssertTrue(vim.take(key("j", code: 38), typing: false))
            XCTAssertEqual(pressed(), ["<esc>"])
            XCTAssertFalse(vim.take(key("x", code: 7), typing: false), "x is the page's")
            XCTAssertTrue(vim.take(key("\u{1b}", code: 53), typing: false), "the Escape pressed ends i")
            XCTAssertFalse(vim.inserting)
        }
    }

    func testAHeldKeyGoesUpAfterItWentDown() {
        withVim("imap jj <esc>") { _, vim, resent, _ in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            XCTAssertTrue(vim.keyUp(key("j", code: 38, up: true)), "kept with its key down")
            XCTAssertFalse(vim.take(key("x", code: 7), typing: true))
            XCTAssertEqual(resent(), ["j", "↑j"], "down, then up")
            XCTAssertFalse(vim.keyUp(key("x", code: 7, up: true)), "x's own goes on")
        }
    }

    func testAMappingsKeysGoUpUnseen() {
        withVim("imap jj <esc>") { _, vim, resent, _ in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true), "rolled: the first j still down")
            XCTAssertTrue(vim.keyUp(key("j", code: 38, up: true)))
            XCTAssertTrue(vim.keyUp(key("j", code: 38, up: true)))
            XCTAssertFalse(vim.keyUp(key("j", code: 38, up: true)), "a third is none of theirs")
            XCTAssertEqual(resent(), [])
        }
    }

    func testNoImapNoHolding() {
        withVim("") { _, vim, _, _ in
            XCTAssertFalse(vim.take(key("j", code: 38), typing: true))
        }
    }

    func testThePressedKeysAreTheirOwn() {
        let typed = key("j", code: 38)
        let events = VimKeys.events(["<esc>", "<cr>", "<tab>", "<bs>"], like: typed)
        XCTAssertEqual(events.map(\.keyCode), [53, 53, 36, 36, 48, 48, 51, 51])
        XCTAssertEqual(events.map(\.type), [.keyDown, .keyUp, .keyDown, .keyUp, .keyDown, .keyUp, .keyDown, .keyUp])
        XCTAssertEqual(VimKeys.name(of: events[0]), "<esc>")
        let twice = VimKeys.events(["<esc>", "<esc>"], like: typed).filter { $0.type == .keyDown }
        XCTAssertNotEqual(twice[0].timestamp, twice[1].timestamp, "<esc><esc> is two presses, not one seen twice")
    }

    func testSeveralKeysPressedInTurn() {
        withVim("imap ;; <esc><cr>") { _, vim, _, pressed in
            XCTAssertTrue(vim.take(key(";", code: 41), typing: true))
            XCTAssertTrue(vim.take(key(";", code: 41), typing: true))
            XCTAssertEqual(pressed(), ["<esc>", "code 36"], "Escape, then Return (which Vim has no name for)")
        }
    }

    func testKeysThatFollowNoneAreForgottenOneAtATime() {
        withVim("imap jjk <esc>") { _, vim, resent, pressed in
            for _ in 0..<3 { XCTAssertTrue(vim.take(key("j", code: 38), typing: true)) }
            XCTAssertEqual(resent(), ["j"], "jjj: the first j goes in, jj may still be jjk's")
            XCTAssertTrue(vim.take(key("k", code: 40), typing: true))
            XCTAssertEqual(pressed(), ["<esc>"])
            XCTAssertEqual(resent(), ["j"])
        }
    }

    func testTheListOfKeysHasItsKeysOverAField() {
        withVim("imap jj <esc>") { _, vim, resent, pressed in
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true))
            vim.helping = true
            defer { vim.helping = false }
            XCTAssertTrue(vim.take(key("j", code: 38), typing: true), "the list's")
            XCTAssertEqual(resent(), ["j"], "the j held goes to its field")
            XCTAssertEqual(pressed(), [])
            XCTAssertEqual(vim.helpQuery, "j", "and j is typed in the list's search")
        }
    }

    func testNotInTheCommandLine() {
        withVim("imap jj <esc>") { browser, vim, _, pressed in
            browser.openCommandLine()
            guard browser.commanding else { return XCTFail("no command line") }
            XCTAssertFalse(vim.take(key("j", code: 38), typing: true), "j is typed")
            XCTAssertFalse(vim.take(key("j", code: 38), typing: true))
            XCTAssertEqual(pressed(), [])
        }
    }

    func testWhereVimDoesntListenAFieldsKeysStillAre() {
        withVim("imap jj <esc>") { _, vim, resent, pressed in
            XCTAssertTrue(vim.typeKey(key("j", code: 38)))
            XCTAssertFalse(vim.typeKey(key("x", code: 7)))
            XCTAssertEqual(resent(), ["j"])
            XCTAssertTrue(vim.typeKey(key("j", code: 38)))
            XCTAssertTrue(vim.typeKey(key("j", code: 38)))
            XCTAssertEqual(pressed(), ["<esc>"])
        }
    }
}
