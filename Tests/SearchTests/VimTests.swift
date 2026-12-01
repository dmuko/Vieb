import AppKit
import SwiftUI
import XCTest
@testable import Search

/// Vim keys (Vim.swift, docs/VIM.md): what a key is called, what keys in a
/// row come to, and the modes a window's keys pass through.
@MainActor
final class VimTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        _ = NSApplication.shared
    }

    private func key(_ characters: String, code: UInt16 = 0, flags: NSEvent.ModifierFlags = [],
                     ignoring: String? = nil, repeating: Bool = false) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                         windowNumber: 0, context: nil, characters: characters,
                         charactersIgnoringModifiers: ignoring ?? characters,
                         isARepeat: repeating, keyCode: code)!
    }

    // MARK: names

    func testAKeyIsWhatTheLayoutTypes() {
        XCTAssertEqual(VimKeys.name(of: key("j", code: 38)), "j")
        XCTAssertEqual(VimKeys.name(of: key("G", code: 5, flags: .shift, ignoring: "g")), "G")
        // Finnish: ⇧7 types /, ⌥8 types [.
        XCTAssertEqual(VimKeys.name(of: key("/", code: 26, flags: .shift, ignoring: "7")), "/")
        XCTAssertEqual(VimKeys.name(of: key("[", code: 28, flags: .option, ignoring: "8")), "[")
        XCTAssertEqual(VimKeys.name(of: key("$", code: 21, flags: .shift, ignoring: "4")), "$")
    }

    func testCommandIsNeverVims() {
        XCTAssertNil(VimKeys.name(of: key("j", code: 38, flags: .command)))
        XCTAssertNil(VimKeys.name(of: key("J", code: 38, flags: [.command, .shift], ignoring: "j")))
    }

    func testControlAndEscapeHaveTheirNames() {
        XCTAssertEqual(VimKeys.name(of: key("\u{1b}", code: 53)), "<esc>")
        XCTAssertEqual(VimKeys.name(of: key("\n", code: 38, flags: .control, ignoring: "j")), "<c-j>")
    }

    func testKeysVimHasNoWordForGoOn() {
        XCTAssertNil(VimKeys.name(of: key("\r", code: 36)), "Return")
        XCTAssertNil(VimKeys.name(of: key(" ", code: 49, flags: .shift)), "⇧Space")
        XCTAssertNil(VimKeys.name(of: key("\t", code: 48)), "Tab")
        XCTAssertNil(VimKeys.name(of: key("\u{7f}", code: 51)), "⌫")
        XCTAssertNil(VimKeys.name(of: key(String(UnicodeScalar(NSDownArrowFunctionKey)!), code: 125)), "↓")
    }

    // MARK: sequences

    func testOneKeyRunsAtOnce() {
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed("j"), .run(.command(.scrollDown)))
        XCTAssertEqual(sequence.feed("K"), .run(.command(.nextTab)))
        XCTAssertEqual(sequence.feed("/"), .run(.command(.enterFindMode)))
    }

    func testTwoKeysWaitForTheSecond() {
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed("g"), .pending)
        XCTAssertEqual(sequence.typed, "g")
        XCTAssertEqual(sequence.feed("g"), .run(.command(.scrollToTop)))
        XCTAssertEqual(sequence.typed, "")
        XCTAssertEqual(sequence.feed("g"), .pending)
        XCTAssertEqual(sequence.feed("T"), .run(.command(.previousTab)))
        XCTAssertEqual(sequence.feed("y"), .pending)
        XCTAssertEqual(sequence.feed("y"), .run(.command(.copyCurrentUrl)))
        XCTAssertEqual(sequence.feed("g"), .pending)
        XCTAssertEqual(sequence.feed("$"), .run(.command(.lastTab)))
    }

    func testAKeyNoPrefixWantsCountsAlone() {
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed("g"), .pending)
        XCTAssertEqual(sequence.feed("j"), .run(.command(.scrollDown)), "g then j: the g forgotten, j itself")
        XCTAssertEqual(sequence.feed("y"), .pending)
        XCTAssertEqual(sequence.feed("q"), .pass, "y then q: neither is anything")
        XCTAssertEqual(sequence.typed, "")
    }

    func testLessThanIsAKeyNotTheStartOfAName() {
        // < has its own key on a Finnish keyboard: it is never the start
        // of <space>s, and <c-d> typed a character at a time isn't ⌃D.
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed("<"), .pass, "nothing begins with <")
        XCTAssertEqual(sequence.typed, "")
        for key in ["<", "s", "p", "a", "c", "e", ">"] { _ = sequence.feed(key) }
        XCTAssertNotEqual(sequence.feed("s"), .run(.command(.spaceMenu)))
        sequence.reset()
        var mapped = VimSequence(map: ["<c-d>": .scrollPageDown, "<space>s": .spaceMenu, "<<": .firstTab])
        var ran: [VimSequence.Outcome] = []
        for key in ["c", "-", "d", ">"] { ran.append(mapped.feed(key)) }
        XCTAssertFalse(ran.contains(.run(.command(.scrollPageDown))))
        XCTAssertEqual(mapped.feed("<c-d>"), .run(.command(.scrollPageDown)), "⌃D itself")
        XCTAssertEqual(mapped.feed("<"), .pending, "< waits for <<")
        XCTAssertEqual(mapped.feed("<"), .run(.command(.firstTab)))
        XCTAssertEqual(mapped.feed("<space>"), .pending)
        XCTAssertTrue(mapped.begins(with: "<space>"))
        XCTAssertEqual(mapped.typed, "<space>", "the badge's keys as written")
        XCTAssertEqual(mapped.feed("s"), .run(.command(.spaceMenu)))
        XCTAssertEqual(VimKeys.next(after: "<", in: VimCommand.defaults.mapValues(VimAction.command)).map(\.keys), [], "nothing follows <")
        XCTAssertEqual(VimKeys.next(after: "<space>", in: ["<space>s": .command(.spaceMenu), "<c-d>": .command(.scrollPageDown)]).map(\.keys), ["s"])
    }

    func testUnmappedKeysPass() {
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed("z"), .pass)
        XCTAssertEqual(sequence.feed("ä"), .pass)
    }

    func testAMapOfOnesOwn() {
        var sequence = VimSequence(map: ["ö": .previousTab, "ä": .nextTab])
        XCTAssertEqual(sequence.feed("ä"), .run(.command(.nextTab)))
        XCTAssertEqual(sequence.feed("j"), .pass)
    }

    func testJAndKFollowTheTabs() {
        var across = VimSequence(map: VimCommand.defaults(column: false))
        XCTAssertEqual(across.feed("K"), .run(.command(.nextTab)), "a row across the top: K is the tab to the right")
        XCTAssertEqual(across.feed("J"), .run(.command(.previousTab)))
        var column = VimSequence(map: VimCommand.defaults(column: true))
        XCTAssertEqual(column.feed("J"), .run(.command(.nextTab)), "a column: J is the tab below")
        XCTAssertEqual(column.feed("K"), .run(.command(.previousTab)))
        XCTAssertEqual(column.feed("g"), .pending)
        XCTAssertEqual(column.feed("t"), .run(.command(.nextTab)), "gt is next either way")
    }

    // MARK: hints

    func testHintsAreShortAndNoneStartsAnother() {
        for count in [1, 2, 3, 14, 15, 60, 196, 197, 500] {
            let labels = VimKeys.labels(count, alphabet: Preferences.vimHintDefault)
            XCTAssertEqual(labels.count, count)
            XCTAssertEqual(Set(labels).count, count, "none twice")
            for a in labels { for b in labels where a != b { XCTAssertFalse(b.hasPrefix(a), "\(a) starts \(b)") } }
            let longest = labels.map(\.count).max() ?? 0
            XCTAssertLessThanOrEqual(longest, count <= 14 ? 1 : count <= 196 ? 2 : 3, "\(count) links")
        }
    }

    func testTheHomeRowFirst() {
        XCTAssertEqual(VimKeys.labels(3, alphabet: Preferences.vimHintDefault), ["a", "d", "s"])
        XCTAssertEqual(VimKeys.labels(3, alphabet: "ab"), ["aa", "b", "ab"])
        XCTAssertEqual(VimKeys.labels(0, alphabet: "ab"), [])
    }

    func testALetterNoHintGoesOnWithIsTurnedAway() {
        var hints = VimKeys.Hinting(tab: nil, page: nil, newTab: false, alphabet: "asd")
        XCTAssertTrue(hints.goesOn("x"), "any letter might, until the labels are known")
        hints.labels = ["a", "sa", "sd"]
        XCTAssertTrue(hints.goesOn("s"))
        XCTAssertTrue(hints.goesOn("sd"))
        XCTAssertFalse(hints.goesOn("d"), "no hint begins with d")
        XCTAssertFalse(hints.goesOn("ss"))
    }

    func testHintLettersAreKeptUsable() {
        XCTAssertEqual(VimKeys.alphabet("asdfjklö"), "asdfjklö")
        XCTAssertEqual(VimKeys.alphabet("AaSs"), "as", "lower case, none twice")
        XCTAssertEqual(VimKeys.alphabet("a"), Preferences.vimHintDefault, "one letter can't make hints")
        XCTAssertEqual(VimKeys.alphabet(" ,.-"), Preferences.vimHintDefault)
    }

    func testFAndGiAreTheirs() {
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed("f"), .run(.command(.linkHints)))
        XCTAssertEqual(sequence.feed("F"), .run(.command(.linkHintsNewTab)))
        XCTAssertEqual(sequence.feed("g"), .pending)
        XCTAssertEqual(sequence.feed("i"), .run(.command(.focusInput)))
        XCTAssertEqual(VimCommand.linkHints.rawValue, "LinkHints.activateMode", "Vimium's name")
    }

    // MARK: opening

    func testOpeningKeysAreVimiums() {
        var sequence = VimSequence()
        XCTAssertEqual(sequence.feed("o"), .run(.command(.openField)))
        XCTAssertEqual(sequence.feed("O"), .run(.command(.openFieldNewTab)))
        XCTAssertEqual(sequence.feed("b"), .run(.command(.openBookmarks)))
        XCTAssertEqual(sequence.feed("B"), .run(.command(.openBookmarksNewTab)))
        XCTAssertEqual(sequence.feed("T"), .run(.command(.openTabs)))
        XCTAssertEqual(sequence.feed("g"), .pending)
        XCTAssertEqual(sequence.feed("e"), .run(.command(.editAddress)))
        XCTAssertEqual(sequence.feed("g"), .pending)
        XCTAssertEqual(sequence.feed("E"), .run(.command(.editAddressNewTab)))
        XCTAssertEqual(VimCommand.openTabs.rawValue, "Vomnibar.activateTabSelection", "Vimium's name")
    }

    func testControlWalksAList() {
        XCTAssertEqual(VimCommand.listSteps[VimKeys.name(of: key("\n", code: 38, flags: .control, ignoring: "j"))!], 1)
        XCTAssertEqual(VimCommand.listSteps[VimKeys.name(of: key("\u{0b}", code: 40, flags: .control, ignoring: "k"))!], -1)
        XCTAssertEqual(VimCommand.listSteps["<c-n>"], 1)
        XCTAssertEqual(VimCommand.listSteps["<c-p>"], -1)
        XCTAssertNil(VimCommand.defaults["<c-j>"], "not a command: only a list's")
    }

    func testControlLeavesAFieldWithNoListAlone() {
        let browser = browser()
        defer { browser.closeAll() }
        // No field up: ⌃K is the field's or the page's (the rest of the line).
        XCTAssertFalse(browser.vim.take(key("\u{0b}", code: 40, flags: .control, ignoring: "k"), typing: true))
    }

    func testBookmarksAloneInTheirOrderThenAsFound() {
        let bookmarks = Bookmarks(file: "bookmarks-vim-\(UUID().uuidString).json")
        defer { bookmarks.retire() }
        _ = bookmarks.add(URL(string: "https://zebra.example/")!, title: "Zebra")
        _ = bookmarks.add(URL(string: "https://apple.example/")!, title: "Apple")
        _ = bookmarks.add(URL(string: "https://mango.example/")!, title: "Mango")
        _ = bookmarks.add(URL(string: "javascript:alert(1)")!, title: "A bookmarklet")
        XCTAssertEqual(bookmarks.places(matching: "", limit: 10).map(\.title), ["Zebra", "Apple", "Mango"],
                       "nothing typed: as they are kept, no bookmarklet")
        XCTAssertEqual(bookmarks.places(matching: "", limit: 2).count, 2)
        XCTAssertEqual(bookmarks.places(matching: "m", limit: 10).map(\.title), ["Mango"])
        XCTAssertEqual(bookmarks.places(matching: "appl", limit: 10).map(\.title), ["Apple"])
        XCTAssertTrue(bookmarks.places(matching: "", limit: 10).allSatisfy { $0.kind == .bookmark })
    }

    func testBookmarksAloneGoWithTheField() {
        let browser = browser()
        defer { browser.closeAll() }
        browser.openBookmarksField(newTab: false)
        XCTAssertTrue(browser.editing)
        XCTAssertTrue(browser.onlyBookmarks)
        XCTAssertEqual(browser.typed, "")
        browser.summon()
        XCTAssertFalse(browser.onlyBookmarks, "⌘K over it offers its own")
        browser.openBookmarksField(newTab: false)
        browser.editing = false
        XCTAssertFalse(browser.onlyBookmarks, "and the next field is as ever")
    }

    // MARK: lists

    func testAListIsWalkedRowByRow() {
        let list = VimList()
        list.rows = { ["a", "b", "c"] }
        list.move(-1)
        XCTAssertEqual(list.selected, "c", "k from none: the last")
        list.selected = nil
        list.move(1)
        XCTAssertEqual(list.selected, "a", "j from none: the first")
        list.move(1); list.move(1); list.move(1)
        XCTAssertEqual(list.selected, "c", "and no further than the last")
        list.move(-5)
        XCTAssertEqual(list.selected, "a")
        list.toEnd(true)
        XCTAssertEqual(list.selected, "c")
        list.rows = { ["a", "b"] }
        list.move(1)
        XCTAssertEqual(list.selected, "a", "a row gone from the page counts as none")
    }

    func testAPressIsThePickedRowsAlone() {
        let list = VimList()
        list.rows = { ["a", "b"] }
        XCTAssertFalse(list.press(), "nothing picked: the key goes on")
        XCTAssertNil(list.press(for: "a"))
        list.selected = "a"
        XCTAssertNil(list.press(for: "a"), "picked is no press")
        XCTAssertTrue(list.press())
        let first = list.press(for: "a")
        XCTAssertNotNil(first, "the row's controls hear it")
        XCTAssertNil(list.press(for: "b"), "another row's don't")
        list.selected = "b"
        XCTAssertNil(list.press(for: "b"), "nor a row picked after it")
        list.selected = "a"
        list.activate = { $0 == "a" }
        XCTAssertTrue(list.press())
        XCTAssertEqual(list.press(for: "a"), first, "a row the page did itself is no control's press")
    }

    func testTheTabInFrontHasItsList() {
        let browser = browser()
        defer { browser.closeAll() }
        let mine = VimList(), other = VimList()
        mine.tab = browser.activeID
        other.tab = UUID()
        browser.vim.register(mine)
        browser.vim.register(other)
        XCTAssertTrue(browser.vim.list === mine)
        let again = VimList()
        again.tab = browser.activeID
        browser.vim.register(again)
        XCTAssertTrue(browser.vim.list === again, "the page drawn again takes its tab's place")
        again.letGo()
        XCTAssertNil(browser.vim.list, "gone, it has no tab")
    }

    func testListKeysWalkInsteadOfScrolling() {
        let browser = browser()
        defer { browser.closeAll() }
        let list = VimList()
        list.tab = browser.activeID
        list.rows = { ["a", "b", "c"] }
        var sections: [Int] = []
        list.section = { sections.append($0) }
        browser.vim.register(list)
        XCTAssertTrue(browser.vim.take(key("j", code: 38), typing: false))
        XCTAssertEqual(list.selected, "a")
        _ = browser.vim.take(key("G", code: 5, flags: .shift, ignoring: "g"), typing: false)
        XCTAssertEqual(list.selected, "c")
        _ = browser.vim.take(key("l", code: 37), typing: false)
        _ = browser.vim.take(key("h", code: 4), typing: false)
        XCTAssertEqual(sections, [1, -1])
        XCTAssertTrue(browser.vim.take(key("\r", code: 36), typing: false), "Return presses the row")
        XCTAssertFalse(browser.vim.take(key("\r", code: 36, flags: .command), typing: false), "⌘Return is Search's")
        XCTAssertTrue(browser.vim.take(key("\u{1b}", code: 53), typing: false))
        XCTAssertNil(list.selected, "Escape lets go of the row")
        XCTAssertFalse(browser.vim.take(key("\r", code: 36), typing: false), "no row: Return goes on")
        XCTAssertFalse(browser.vim.take(key("j", code: 38), typing: true), "in Find a setting, j is typed")
    }

    func testSettingsRowsAreWhatThePageDraws() {
        let prefs = Preferences()
        let rows = SettingsPanel.vimRows(page: .keyboard, query: "", advancedOpen: [], prefs: prefs)
        XCTAssertTrue(rows.contains("vim.keys"))
        XCTAssertEqual(rows.last, SettingsPanel.advancedRow, "Advanced folded: its fold, last")
        XCTAssertFalse(rows.contains("keys.backspaceBack"), "under the fold")
        let open = SettingsPanel.vimRows(page: .keyboard, query: "", advancedOpen: [.keyboard], prefs: prefs)
        XCTAssertTrue(open.contains("keys.backspaceBack"))
        XCTAssertEqual(Set(rows).count, rows.count, "no row twice")
        prefs.vimKeys = false
        XCTAssertFalse(SettingsPanel.vimRows(page: .keyboard, query: "", advancedOpen: [], prefs: prefs).contains("vim.hints"),
                       "a row that doesn't count isn't drawn")
        prefs.vimKeys = true
        XCTAssertTrue(SettingsPanel.vimRows(page: .keyboard, query: "", advancedOpen: [], prefs: prefs).contains("vim.hints"))
        prefs.vimKeys = false
        XCTAssertEqual(SettingsPanel.vimRows(page: .extensions, query: "", advancedOpen: [], prefs: prefs), [],
                       "a section drawn its own way: none, j and k scroll it")
        XCTAssertTrue(SettingsPanel.vimRows(page: .general, query: "vimium", advancedOpen: [], prefs: prefs).contains("vim.keys"),
                      "searching: the rows found, whatever the page")
    }

    func testHAndLWalkTheBookmarkTree() {
        let bookmarks = Bookmarks(file: "bookmarks-vim-tree-\(UUID().uuidString).json")
        defer { bookmarks.retire() }
        let folder = bookmarks.insert(.folder("Work", []), into: nil)
        let inside = bookmarks.insert(.site("Mail", URL(string: "https://mail.example/")!), into: folder.id)
        let top = bookmarks.add(URL(string: "https://top.example/")!, title: "Top")!
        var open: Set<Bookmark.ID> = []
        XCTAssertEqual(BookmarksPanel.sideways(1, from: folder.id, in: bookmarks, expanded: &open), folder.id)
        XCTAssertEqual(open, [folder.id], "l opens a folder")
        XCTAssertEqual(BookmarksPanel.sideways(1, from: folder.id, in: bookmarks, expanded: &open), inside.id,
                       "l on an open folder: the first thing in it")
        XCTAssertEqual(BookmarksPanel.sideways(-1, from: inside.id, in: bookmarks, expanded: &open), folder.id,
                       "h in a folder: up to it")
        XCTAssertEqual(open, [folder.id], "and it stays open")
        XCTAssertEqual(BookmarksPanel.sideways(-1, from: folder.id, in: bookmarks, expanded: &open), folder.id)
        XCTAssertEqual(open, [], "h closes an open folder")
        XCTAssertEqual(BookmarksPanel.sideways(1, from: top.id, in: bookmarks, expanded: &open), top.id, "l on a bookmark: nothing")
        XCTAssertEqual(BookmarksPanel.sideways(-1, from: top.id, in: bookmarks, expanded: &open), top.id, "h at the top level: nothing")
    }

    /// A press reaches the picked row's control, drawn as Settings draws
    /// one, with the page around it never drawn again.
    func testAPressReachesThePickedRowsControl() {
        let list = VimList()
        list.rows = { ["a", "b"] }
        let seen = Pressed()
        let host = NSHostingView(rootView: VStack {
            PressedRow(seen: seen, name: "a").vimRow("a", in: list)
            PressedRow(seen: seen, name: "b").vimRow("b", in: list)
        })
        host.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
        settle()
        list.selected = "b"
        settle()
        XCTAssertEqual(seen.names, [], "picked is no press")
        XCTAssertTrue(list.press())
        settle()
        XCTAssertEqual(seen.names, ["b"])
        _ = list.press()
        settle()
        XCTAssertEqual(seen.names, ["b", "b"])
        // Picked and pressed before the row is drawn again: still its press, once.
        list.selected = "a"
        _ = list.press()
        settle()
        XCTAssertEqual(seen.names, ["b", "b", "a"])
        settle()
        XCTAssertEqual(seen.names, ["b", "b", "a"], "once")
    }

    /// The row lit is the row picked, at every key, in a list that keeps
    /// it in sight: lit a key late, j showed nothing at first and k went
    /// down one more before going up.
    func testTheRowLitIsThePickedOneAtEveryKey() {
        let list = VimList()
        let names = (0..<30).map { "r\($0)" }
        list.rows = { names }
        let drawn = Drawn()
        let host = NSHostingView(rootView: ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(names, id: \.self) { name in
                        LitRow(name: name, list: list, drawn: drawn).frame(height: 30).id(name)
                    }
                }
            }
            .vimKeepsInSight(list, with: reader)
        })
        host.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
        settle()
        for step in [1, 1, 1, 1, 1, -1, -1] {
            list.move(step)
            settle()
            XCTAssertEqual(drawn.lit, list.selected.map { [$0] } ?? [], "after \(step > 0 ? "j" : "k")")
        }
    }

    func testEveryCommandHasADefaultKey() {
        let keys = Set(VimCommand.defaults.values).union(VimCommand.defaults(column: false, rows: true).values)
        // togglePinTab is p in the tab list (gs), with no key outside it.
        XCTAssertEqual(keys, Set(VimCommand.allCases).subtracting([.togglePinTab]))
    }

    func testDdIsAListsOnly() {
        XCTAssertNil(VimCommand.defaults["dd"])
        XCTAssertEqual(VimCommand.defaults["d"], .scrollPageDown)
        var rows = VimSequence(map: VimCommand.defaults(column: false, rows: true))
        XCTAssertEqual(rows.feed("d"), .pending)
        XCTAssertEqual(rows.feed("d"), .run(.command(.removeRow)))
        XCTAssertEqual(rows.feed("u"), .run(.command(.scrollPageUp)))
    }

    func testAListsRowKeys() {
        let browser = browser()
        defer { browser.closeAll() }
        let list = VimList()
        list.tab = browser.activeID
        var rows = ["a", "b", "c"]
        list.rows = { rows }
        var opened: [String] = [], found = 0
        list.openInNewTab = { opened.append($0) }
        list.remove = { id in rows.removeAll { $0 == id } }
        list.find = { found += 1 }
        browser.vim.register(list)
        _ = browser.vim.take(key("/", code: 26, flags: .shift, ignoring: "7"), typing: false)
        XCTAssertEqual(found, 1, "/ is the list's own find")
        _ = browser.vim.take(key("j", code: 38), typing: false)
        _ = browser.vim.take(key("O", code: 31, flags: .shift, ignoring: "o"), typing: false)
        XCTAssertEqual(opened, ["a"])
        XCTAssertTrue(browser.vim.take(key("d", code: 2), typing: false))
        XCTAssertEqual(browser.vim.pending, "d", "d waits for the second")
        _ = browser.vim.take(key("d", code: 2), typing: false)
        XCTAssertEqual(rows, ["b", "c"])
    }

    // MARK: modes

    private func browser() -> Browser {
        let browser = Browser(record: WindowRecord())
        browser.activeID = UUID()
        return browser
    }

    func testIHandsTheTabEveryKeyUntilEscape() {
        let browser = browser()
        defer { browser.closeAll() }
        let vim = browser.vim
        XCTAssertTrue(vim.take(key("i", code: 34), typing: false))
        XCTAssertTrue(vim.inserting)
        XCTAssertFalse(vim.take(key("j", code: 38), typing: false), "j is the page's")
        XCTAssertFalse(vim.take(key("x", code: 7), typing: false), "x too")
        XCTAssertTrue(vim.take(key("\u{1b}", code: 53), typing: false), "Escape is Vim's: back to its keys")
        XCTAssertFalse(vim.inserting)
    }

    func testInsertIsTheTabsOwn() {
        let browser = browser()
        defer { browser.closeAll() }
        let vim = browser.vim
        let first = browser.activeID
        _ = vim.take(key("i", code: 34), typing: false)
        browser.activeID = UUID()
        XCTAssertFalse(vim.inserting, "another tab has Vim's keys")
        browser.activeID = first
        XCTAssertTrue(vim.inserting, "and coming back finds it as it was left")
    }

    func testTypingLeavesEveryKeyToTheField() {
        let browser = browser()
        defer { browser.closeAll() }
        let vim = browser.vim
        XCTAssertFalse(vim.take(key("j", code: 38), typing: true))
        XCTAssertFalse(vim.take(key("i", code: 34), typing: true))
        XCTAssertFalse(vim.inserting)
        XCTAssertFalse(vim.take(key("\u{1b}", code: 53), typing: true), "Escape is leaveField's, later")
    }

    func testAHalfTypedKeyShowsAndEscapeLetsItGo() {
        let browser = browser()
        defer { browser.closeAll() }
        let vim = browser.vim
        XCTAssertTrue(vim.take(key("g", code: 5), typing: false))
        XCTAssertEqual(vim.pending, "g")
        XCTAssertTrue(vim.take(key("\u{1b}", code: 53), typing: false))
        XCTAssertEqual(vim.pending, "")
        XCTAssertFalse(vim.take(key("\u{1b}", code: 53), typing: false), "a second Escape is Search's as ever")
    }

    func testTheListOfKeysFindsCommandsAndGoesAtEscape() {
        let browser = browser()
        defer { browser.closeAll() }
        let vim = browser.vim
        XCTAssertTrue(vim.take(key("?", code: 27, flags: .shift, ignoring: "+"), typing: false))
        XCTAssertTrue(vim.helping)
        XCTAssertFalse(vim.helpCommands, "the keys first")
        XCTAssertTrue(vim.take(key("\u{1b}", code: 53), typing: false))
        XCTAssertFalse(vim.helping)
        _ = vim.take(key("?", code: 27, flags: .shift, ignoring: "+"), typing: false)
        XCTAssertTrue(vim.take(key("?", code: 27, flags: .shift, ignoring: "+"), typing: false))
        XCTAssertFalse(vim.helping, "? again with nothing typed puts it away")

        _ = vim.take(key("?", code: 27, flags: .shift, ignoring: "+"), typing: false)
        XCTAssertTrue(vim.take(key("\t", code: 48), typing: false))
        XCTAssertTrue(vim.helpCommands, "Tab: the commands")
        XCTAssertTrue(vim.take(key("\t", code: 48), typing: false))
        XCTAssertFalse(vim.helpCommands, "and back")
        for (letter, code) in [("s", UInt16(1)), ("e", 14), ("t", 17), ("t", 17)] {
            XCTAssertTrue(vim.take(key(letter, code: code), typing: false), "a letter is the finder's")
        }
        XCTAssertTrue(vim.helpCommands, "typing finds commands")
        XCTAssertEqual(vim.helpQuery, "sett")
        XCTAssertEqual(VimHelp.commandRows(vim.helpQuery, map: vim.map).first?.name, "settings")
        XCTAssertTrue(vim.take(key("\u{7f}", code: 51), typing: false))
        XCTAssertEqual(vim.helpQuery, "set")
        XCTAssertFalse(vim.take(key("x", code: 7, flags: .command), typing: false), "⌘ goes on")
        XCTAssertFalse(vim.helping, "and puts it away")
        XCTAssertEqual(vim.helpQuery, "", "forgotten")
    }

    func testTheListOfCommandsHasEveryKindAndRunsTheOnePicked() {
        let browser = browser()
        let savedSidebar = browser.prefs.sidebar
        browser.prefs.sidebar = false
        defer {
            browser.prefs.sidebar = savedSidebar
            browser.closeAll()
        }
        let vim = browser.vim
        let all = VimHelp.commandRows("", map: vim.map)
        XCTAssertEqual(all.first?.section, "Vim keys")
        XCTAssertTrue(all.contains { $0.name == "settings" && $0.section == "Command line" })
        XCTAssertTrue(all.contains { $0.name == "view.reader" && $0.section == "Menus" && $0.keys == "⇧⌘R" })
        XCTAssertTrue(all.contains { $0.name == "removeRow" }, "dd's, a list's")
        XCTAssertEqual(Set(all.map { $0.name.lowercased() }).count, all.count, "a name once")
        XCTAssertEqual(all.first { $0.name == "nextTab" }?.keys, "K")
        XCTAssertEqual(VimHelp.commandRows("gt", map: vim.map).first?.name, "nextTab", "the keys typed find their command")
        XCTAssertEqual(VimHelp.commandRows("reading", map: vim.map).prefix(2).map(\.name), ["reader", "view.reader"],
                       "and a word of what it does")

        vim.showCommands()
        XCTAssertTrue(vim.helping && vim.helpCommands, "Settings › Show all commands")
        for (letter, code) in [("n", UInt16(45)), ("e", 14), ("x", 7), ("t", 17), ("t", 17)] {
            _ = vim.take(key(letter, code: code), typing: false)
        }
        XCTAssertEqual(VimHelp.commandRows(vim.helpQuery, map: vim.map).first?.name, "nextTab")
        vim.showCommands()
        for (letter, code) in [("e", UInt16(14)), ("n", 45), ("t", 17), ("e", 14), ("r", 15), ("i", 34)] {
            _ = vim.take(key(letter, code: code), typing: false)
        }
        XCTAssertEqual(VimHelp.commandRows(vim.helpQuery, map: vim.map).first?.name, "enterInsertMode")
        XCTAssertFalse(vim.inserting)
        XCTAssertTrue(vim.take(key("\r", code: 36), typing: false))
        XCTAssertFalse(vim.helping)
        XCTAssertTrue(vim.inserting, "Return ran the command picked")
    }

    func testKeysWithCommandGoOn() {
        let browser = browser()
        defer { browser.closeAll() }
        XCTAssertFalse(browser.vim.take(key("x", code: 7, flags: .command), typing: false))
        XCTAssertFalse(browser.vim.take(key("i", code: 34, flags: .command), typing: false))
        XCTAssertFalse(browser.vim.inserting)
    }

    // MARK: the tab list, the switcher, cards and dialogs

    private func withTabs(_ count: Int = 4, _ body: (Browser, [Search.Tab]) throws -> Void) rethrows {
        NSApp.setActivationPolicy(.prohibited)
        let browser = Browser(record: WindowRecord())
        let prefs = browser.prefs
        let saved = (prefs.usesTabGroups, prefs.splitView, prefs.sidebar)
        defer {
            for tab in browser.tabs where tab.pin != nil { browser.unpin(tab) }
            browser.closeAll()
            prefs.usesTabGroups = saved.0
            prefs.splitView = saved.1
            prefs.sidebar = saved.2
        }
        prefs.usesTabGroups = false
        prefs.splitView = false
        prefs.sidebar = false
        for number in 1...count {
            if number > 1 { browser.newTab() }
            browser.tabs.last?.restore(url: URL(string: "about:blank#\(number)")!, title: "Tab \(number)")
        }
        try body(browser, browser.tabs)
    }

    private func type(_ keys: String, _ browser: Browser) {
        let codes: [Character: UInt16] = ["g": 5, "s": 1, "j": 38, "k": 40, "x": 7, "p": 35, "G": 5, "y": 16,
                                          "h": 4, "l": 37, "n": 45, "t": 17, " ": 49, "f": 3, "d": 2]
        for letter in keys {
            let shifted = letter.isUppercase
            _ = browser.vim.take(key(String(letter), code: codes[letter] ?? 0, flags: shifted ? .shift : [],
                                     ignoring: String(letter).lowercased()), typing: false)
        }
    }

    func testGsLightsTheTabInFrontAndWalksTheList() {
        withTabs { browser, tabs in
            browser.select(tabs[1])
            type("gs", browser)
            XCTAssertEqual(browser.vim.tabCursor.id, tabs[1].id, "the tab in front, lit")
            type("j", browser)
            XCTAssertEqual(browser.vim.tabCursor.id, tabs[2].id)
            XCTAssertEqual(browser.activeID, tabs[1].id, "walking the list picks nothing")
            type("G", browser)
            XCTAssertEqual(browser.vim.tabCursor.id, tabs[3].id)
            type("j", browser)
            XCTAssertEqual(browser.vim.tabCursor.id, tabs[3].id, "the end stays the end")
            type("k", browser)
            XCTAssertTrue(browser.vim.take(key("\r", code: 36), typing: false))
            XCTAssertEqual(browser.activeID, tabs[2].id, "Return picks the tab lit")
            XCTAssertNil(browser.vim.tabCursor.id, "and the keys are the page's again")
        }
    }

    func testXInTheTabListClosesTheTabLit() {
        withTabs { browser, tabs in
            browser.select(tabs[0])
            type("gsjx", browser)
            XCTAssertEqual(browser.tabs.map(\.id), [tabs[0], tabs[2], tabs[3]].map(\.id))
            XCTAssertEqual(browser.activeID, tabs[0].id, "the tab in front stays")
            XCTAssertEqual(browser.vim.tabCursor.id, tabs[2].id, "the next one down is lit")
            XCTAssertTrue(browser.vim.take(key("\u{1b}", code: 53), typing: false))
            XCTAssertNil(browser.vim.tabCursor.id)
        }
    }

    func testPInTheTabListPinsAndUnpins() {
        withTabs { browser, tabs in
            browser.select(tabs[0])
            type("gsjjp", browser)
            XCTAssertNotNil(tabs[2].pin)
            XCTAssertEqual(browser.vim.tabCursor.id, tabs[2].id, "the light goes with the tab")
            XCTAssertEqual(VimKeys.tabOrder(browser).first?.id, tabs[2].id, "pins come first")
            type("p", browser)
            XCTAssertNil(tabs[2].pin)
        }
    }

    func testAnotherKeyLeavesTheTabList() {
        withTabs { browser, _ in
            type("gs", browser)
            XCTAssertNotNil(browser.vim.tabCursor.id)
            _ = browser.vim.take(key("?", code: 27, flags: .shift, ignoring: "+"), typing: false)
            XCTAssertNil(browser.vim.tabCursor.id)
            XCTAssertTrue(browser.vim.helping, "and the key does what it does")
            browser.vim.helping = false
            type("gs", browser)
            XCTAssertFalse(browser.vim.take(key("a", code: 0), typing: true), "typing lets go of the list")
            XCTAssertNil(browser.vim.tabCursor.id)
        }
    }

    // MARK: spaces

    func testGnAndGpAreTheSpaces() {
        for column in [false, true] {
            let map = VimCommand.defaults(column: column)
            XCTAssertEqual(map["gn"], .nextSpace)
            XCTAssertEqual(map["gp"], .previousSpace)
        }
        XCTAssertEqual(VimMappings("map <c-l> nextSpace").applied(to: VimCommand.defaults)["<c-l>"], .command(.nextSpace))
        XCTAssertEqual(VimCommand.nextSpace.group, .tabs)
    }

    /// The n of gn held down is gn's, never n's (the next match); the t of
    /// gt held goes on to the next tab, as K held does.
    func testALongerKeysLastKeyHeldIsItsOwn() {
        withTabs { browser, tabs in
            browser.select(tabs[0])
            type("gt", browser)
            XCTAssertEqual(browser.activeID, tabs[1].id)
            _ = browser.vim.take(key("t", code: 17, repeating: true), typing: false)
            XCTAssertEqual(browser.activeID, tabs[2].id, "held, gt again")
            XCTAssertEqual(browser.tabs.count, 4, "not t alone, a new tab")
            type("gn", browser)
            XCTAssertTrue(browser.vim.take(key("n", code: 45, repeating: true), typing: false))
            XCTAssertFalse(browser.finding)
            XCTAssertEqual(browser.activeID, tabs[2].id)
        }
    }

    /// Two spaces, A's tabs in front, switched at once (as with Reduce Motion).
    private func withSpaces(_ body: (Browser, _ a: UUID, _ b: UUID, _ inB: Search.Tab) -> Void) {
        withTabs(3) { browser, _ in
            let prefs = browser.prefs
            let saved = (prefs.usesSpaces, browser.spaces, Motion.testReduceMotion)
            defer {
                browser.switchSpace(to: browser.spaces[0].id)
                prefs.usesSpaces = saved.0
                browser.spaces = saved.1
                Motion.testReduceMotion = saved.2
            }
            prefs.usesSpaces = true
            Motion.testReduceMotion = true
            let a = browser.spaceID, b = UUID()
            browser.spaces = [Space(id: a, name: "A", colour: 0), Space(id: b, name: "B", colour: 0)]
            browser.switchSpace(to: b)
            if browser.tabs.isEmpty { browser.newTab() }
            let inB = browser.active!
            inB.restore(url: URL(string: "about:blank#b")!, title: "In B")
            browser.switchSpace(to: a)
            body(browser, a, b, inB)
        }
    }

    /// The space in: the tab list looks at it a turn after (VimKeys.relight).
    private func arrive() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    func testGnAndGpGoFromSpaceToSpaceStoppingAtTheEnds() {
        withSpaces { browser, a, b, _ in
            type("gn", browser)
            XCTAssertEqual(browser.spaceID, b)
            type("gn", browser)
            XCTAssertEqual(browser.spaceID, b, "the last stays the last")
            type("gp", browser)
            XCTAssertEqual(browser.spaceID, a)
            browser.prefs.usesSpaces = false
            XCTAssertTrue(browser.vim.take(key("g", code: 5), typing: false))
            XCTAssertTrue(browser.vim.take(key("n", code: 45), typing: false), "spaces off, gn still Vim's")
            XCTAssertFalse(browser.finding, "and not n's")
        }
    }

    func testHAndLInTheColumnsTabListAreTheSpaces() {
        withSpaces { browser, a, b, inB in
            browser.prefs.sidebar = true
            type("gs", browser)
            let lit = browser.vim.tabCursor.id
            XCTAssertNotNil(lit)
            type("l", browser)
            arrive()
            XCTAssertEqual(browser.spaceID, b)
            XCTAssertEqual(browser.vim.tabCursor.id, inB.id, "the list keeps the keys, on the new space's tab in front")
            type("h", browser)
            arrive()
            XCTAssertEqual(browser.spaceID, a)
            XCTAssertEqual(browser.vim.tabCursor.id, browser.activeID)
            type("gn", browser)
            arrive()
            XCTAssertEqual(browser.spaceID, b, "gn too, in the list")
            XCTAssertNotNil(browser.vim.tabCursor.id)
            XCTAssertTrue(browser.vim.take(key("\u{1b}", code: 53), typing: false))
            XCTAssertNil(browser.vim.tabCursor.id)
        }
    }

    func testHAndLAcrossTheTopWalkTheRow() {
        withSpaces { browser, a, _, _ in
            browser.select(VimKeys.tabOrder(browser)[0])
            let order = VimKeys.tabOrder(browser).map(\.id)
            type("gsl", browser)
            XCTAssertEqual(browser.spaceID, a, "the space stays")
            XCTAssertEqual(browser.vim.tabCursor.id, order[1], "l is the tab to the right")
            browser.prefs.sidebar = true
            browser.prefs.usesSpaces = false
            type("l", browser)
            XCTAssertEqual(browser.vim.tabCursor.id, order[2], "spaces off, l walks the column")
        }
    }

    func testHjklMoveTheSwitcherWithItsKeyHeld() {
        XCTAssertEqual(VimKeys.switcherDirection(key("\u{0a}", code: 38, flags: .control, ignoring: "j")), .down)
        XCTAssertEqual(VimKeys.switcherDirection(key("\u{0b}", code: 40, flags: .control, ignoring: "k")), .up)
        XCTAssertEqual(VimKeys.switcherDirection(key("\u{08}", code: 4, flags: .control, ignoring: "h")), .left)
        XCTAssertEqual(VimKeys.switcherDirection(key("\u{0c}", code: 37, flags: .control, ignoring: "l")), .right)
        XCTAssertNil(VimKeys.switcherDirection(key("\u{17}", code: 13, flags: .control, ignoring: "w")))
    }

    func testACardsLinesHaveTheKeysWhileItIsUp() {
        let browser = browser()
        defer { browser.closeAll() }
        let page = VimList()
        page.tab = browser.activeID
        page.rows = { ["setting"] }
        browser.vim.register(page)
        let card = VimList()
        card.rows = { ["copy", "zoom"] }
        var pressed: [String] = []
        card.activate = { pressed.append($0); return true }
        var up = true
        browser.vim.lend(card) { up }
        _ = browser.vim.take(key("j", code: 38), typing: false)
        XCTAssertEqual(card.selected, "copy", "the card's, not the page's")
        XCTAssertNil(page.selected)
        // The address has the caret: ⌃J walks, Return presses the line.
        XCTAssertTrue(browser.vim.take(key("\u{0a}", code: 38, flags: .control, ignoring: "j"), typing: true))
        XCTAssertEqual(card.selected, "zoom")
        XCTAssertTrue(browser.vim.take(key("\r", code: 36), typing: true))
        XCTAssertEqual(pressed, ["zoom"])
        XCTAssertFalse(browser.vim.take(key("j", code: 38), typing: true), "letters are the address's")
        up = false
        _ = browser.vim.take(key("j", code: 38), typing: false)
        XCTAssertEqual(page.selected, "setting", "the card gone, the page's rows again")
    }

    func testADialogsButtonsAreReadTopDownThenAcross() {
        // Side by side (Cancel, OK) and stacked (OK over Cancel), y up.
        XCTAssertEqual(VimDialog.readingOrder([CGRect(x: 200, y: 10, width: 80, height: 24),
                                               CGRect(x: 100, y: 11, width: 80, height: 24)]), [1, 0])
        XCTAssertEqual(VimDialog.readingOrder([CGRect(x: 20, y: 10, width: 200, height: 24),
                                               CGRect(x: 20, y: 40, width: 200, height: 24)]), [1, 0])
        XCTAssertEqual(VimDialog.step(from: nil, by: 1, count: 3), 0)
        XCTAssertEqual(VimDialog.step(from: nil, by: -1, count: 3), 2)
        XCTAssertEqual(VimDialog.step(from: 2, by: 1, count: 3), 2)
        XCTAssertEqual(VimDialog.step(from: 1, by: -1, count: 3), 0)
    }

    // MARK: mappings

    func testMappingsReadAsVimiumsLines() {
        let lines = VimMappings("""
        " Vimium's own
        # and a comment this way

        map <C-D> scrollPageDown
        unmap x
        map w Vomnibar.activate
        map q scrolldown
        """)
        XCTAssertEqual(lines.problems, [])
        XCTAssertEqual(lines.changes, [.map("<C-D>", .command(.scrollPageDown)), .unmap("x"), .map("w", .command(.openField)), .map("q", .command(.scrollDown))])
        let map = lines.applied(to: VimCommand.defaults)
        XCTAssertEqual(map["<c-d>"], .command(.scrollPageDown), "a name in any case")
        XCTAssertNil(map["x"])
        XCTAssertEqual(map["w"], .command(.openField))
        XCTAssertEqual(map["j"], .command(.scrollDown), "the rest as they were")
    }

    func testUnmapAllLeavesOnlyWhatComesAfter() {
        let map = VimMappings("unmapAll\nmap j scrollDown").applied(to: VimCommand.defaults)
        XCTAssertEqual(map, ["j": .command(.scrollDown)])
    }

    func testWhatIsntUnderstoodIsSaidByLine() {
        let lines = VimMappings("""
        map j
        map j scrollDown count=3
        map <a-x> reload
        map z toggleViewSource
        unmap
        nmap j k
        map <c-d> scrollPageDown
        """)
        XCTAssertEqual(lines.problems.map(\.line), [1, 2, 3, 4, 5, 6])
        XCTAssertTrue(lines.problems[3].message.contains("toggleViewSource"))
        XCTAssertEqual(lines.changes, [.map("<c-d>", .command(.scrollPageDown))], "the line that makes sense still counts")
    }

    func testTheKeysTakeTheMappings() {
        let browser = browser()
        let prefs = browser.prefs
        let saved = prefs.vimMappings
        defer {
            prefs.vimMappings = saved
            browser.closeAll()
        }
        prefs.vimMappings = "unmap j\nmap w createTab\nmap <c-y> showHelp"
        XCTAssertFalse(browser.vim.take(key("j", code: 38), typing: false), "j unmapped is the page's")
        XCTAssertEqual(browser.vim.map["w"], .command(.createTab))
        XCTAssertTrue(browser.vim.take(key("\u{19}", code: 16, flags: .control, ignoring: "y"), typing: false))
        XCTAssertTrue(browser.vim.helping, "⌃Y as mapped")
        browser.vim.helping = false
        prefs.vimMappings = ""
        XCTAssertTrue(browser.vim.take(key("j", code: 38), typing: false), "and back as it was")
    }

    // MARK: the leader (VimMenu.swift)

    func testSpaceIsVimsOnlyAsTheLeader() {
        XCTAssertEqual(VimKeys.name(of: key(" ", code: 49)), "<space>")
        var spaced = VimSequence(map: VimMappings("").applied(to: VimCommand.defaults))
        XCTAssertEqual(spaced.feed("<space>"), .pending)
        XCTAssertEqual(spaced.feed("s"), .run(.command(.spaceMenu)))
        XCTAssertEqual(spaced.feed("<space>"), .pending)
        XCTAssertEqual(spaced.feed("<space>"), .run(.command(.visitPreviousTab)))
        var comma = VimSequence(map: VimMappings("let mapleader = \",\"").applied(to: VimCommand.defaults))
        XCTAssertEqual(comma.feed("<space>"), .pass, "Space the page's again")
        XCTAssertEqual(comma.feed(","), .pending)
        XCTAssertEqual(comma.feed("t"), .run(.command(.tabMenu)))
        XCTAssertEqual(VimCommand.spaceMenu.group, .tabs)
    }

    func testTheLittleFingersLetterIsTheLayouts() {
        XCTAssertEqual(VimMenu.letters(littleFinger: "ö"), ["j", "f", "k", "d", "l", "s", "ö", "a", "h", "g"], "Finnish")
        XCTAssertEqual(VimMenu.letters(littleFinger: ";")[6], ";", "US")
        XCTAssertEqual(VimMenu.letters(littleFinger: "M")[6], "m", "AZERTY, lower case")
        XCTAssertEqual(VimMenu.letters(littleFinger: nil)[6], ";", "a layout that can't be read")
        XCTAssertEqual(VimMenu.letters(littleFinger: "j")[6], ";", "never a letter twice")
        XCTAssertEqual(VimMenu.letters(littleFinger: " ")[6], ";")
        XCTAssertEqual(VimMenu.letters(littleFinger: "ab")[6], ";")
        XCTAssertEqual(VimMenu.letters.count, 10, "whatever this Mac's layout is")
        XCTAssertEqual(Set(VimMenu.letters).count, 10)
    }

    func testLetMapleaderReadsAsVims() {
        for (line, leader) in [("let mapleader = \",\"", ","), ("let mapleader=','", ","), ("let mapleader = \" \"", "<space>"),
                               ("let mapleader = \"<Space>\"", "<space>"), ("let mapleader = \"\\<Space>\"", "<space>"),
                               ("let mapleader = \"<c-g>\"", "<c-g>")] {
            let lines = VimMappings(line)
            XCTAssertEqual(lines.problems, [], line)
            XCTAssertEqual(lines.leader, leader, line)
        }
        let wrong = VimMappings("let mapleader = ,\nlet mapleader = \"ab\"\nlet mapleader = \"<a-x>\"\nlet g = 1\nlet mapleader = \"<leader>\"")
        XCTAssertEqual(wrong.problems.map(\.line), [1, 2, 3, 4, 5])
        XCTAssertEqual(wrong.leader, "<space>", "Space while no line says otherwise")
    }

    func testEveryLeaderIsTheLastLetsWhereverItIs() {
        let map = VimMappings("map <leader>x removeTab\nunmap <Leader>t\nlet mapleader = \",\"").applied(to: VimCommand.defaults)
        XCTAssertEqual(map[",x"], .command(.removeTab))
        XCTAssertEqual(map[",s"], .command(.spaceMenu), "the defaults' too")
        XCTAssertEqual(map[",,"], .command(.visitPreviousTab))
        XCTAssertNil(map[",t"])
        XCTAssertFalse(map.keys.contains { $0.contains("<leader>") || $0.hasPrefix("<space>") })
        XCTAssertEqual(VimMappings("map <space>j scrollDown").problems, [])
    }

    func testMenuLettersKeepTheRowsOrder() {
        let finnish = VimMenu.letters(littleFinger: "ö")
        XCTAssertEqual(VimMenu.labels(3), ["j", "f", "k"])
        XCTAssertEqual(VimMenu.labels(10), VimMenu.letters)
        XCTAssertEqual(VimMenu.labels(11, letters: finnish), ["j", "f", "k", "d", "l", "s", "ö", "a", "h", "gj", "gf"])
        XCTAssertEqual(VimMenu.labels(20, letters: finnish).prefix(8), ["j", "f", "k", "d", "l", "s", "ö", "a"])
        for count in [11, 25, 99, 100, 101, 250] {
            let labels = VimMenu.labels(count)
            XCTAssertEqual(labels.count, count)
            XCTAssertEqual(Set(labels).count, count, "none twice, \(count)")
            for label in labels {
                XCTAssertFalse(labels.contains { $0 != label && $0.hasPrefix(label) }, "\(label) begins no other, \(count)")
            }
        }
        XCTAssertTrue(VimMenu.labels(100).allSatisfy { $0.count == 2 })
        XCTAssertTrue(VimMenu.labels(101).contains { $0.count == 3 })
    }

    func testTheLeaderWaitsAndShowsWhatCanFollow() {
        let browser = browser()
        defer { browser.closeAll() }
        XCTAssertTrue(browser.vim.take(key(" ", code: 49), typing: false))
        XCTAssertEqual(browser.vim.pending, "<space>")
        XCTAssertFalse(browser.vim.showsNext, "not at once")
        XCTAssertTrue(browser.vim.take(key(" ", code: 49, repeating: true), typing: false))
        XCTAssertEqual(browser.vim.pending, "<space>", "held, the leader once, not <leader><leader>")
        RunLoop.main.run(until: Date().addingTimeInterval(1.3))
        XCTAssertTrue(browser.vim.showsNext)
        XCTAssertEqual(browser.vim.pending, "<space>", "and it doesn't run out, as g does")
        let next = VimKeys.next(after: "<space>", in: browser.vim.map)
        XCTAssertEqual(next.map(\.keys), ["s", "t", "<space>"])
        XCTAssertEqual(VimKeys.shown("<space><space>"), "␣␣")
        XCTAssertTrue(browser.vim.take(key("\u{1b}", code: 53), typing: false))
        XCTAssertEqual(browser.vim.pending, "")
        XCTAssertFalse(browser.vim.showsNext)
    }

    func testSpacePressesARowOnlyWhileItIsntTheLeader() {
        let browser = browser()
        let prefs = browser.prefs
        let saved = prefs.vimMappings
        defer {
            prefs.vimMappings = saved
            browser.closeAll()
        }
        let list = VimList()
        list.tab = browser.activeID
        list.rows = { ["a", "b"] }
        var activated: [String] = []
        list.activate = { activated.append($0); return true }
        browser.vim.register(list)
        _ = browser.vim.take(key("j", code: 38), typing: false)
        _ = browser.vim.take(key(" ", code: 49), typing: false)
        XCTAssertEqual(activated, [], "Space is the leader")
        _ = browser.vim.take(key("\u{1b}", code: 53), typing: false)
        XCTAssertTrue(browser.vim.take(key("\r", code: 36), typing: false))
        XCTAssertEqual(activated, ["a"], "Return presses")
        prefs.vimMappings = "let mapleader = \",\""
        XCTAssertTrue(browser.vim.take(key(" ", code: 49), typing: false))
        XCTAssertEqual(activated, ["a", "a"], "another leader: Space presses again")
    }

    func testTheSpacesMenuThenTheTabsOfTheOnePicked() {
        withSpaces { browser, a, b, inB in
            type(" s", browser)
            let spaces = browser.vim.menu
            XCTAssertEqual(spaces?.kind, .spaces)
            XCTAssertEqual(spaces?.rows.map(\.label), ["j", "f"])
            XCTAssertEqual(spaces?.rows.map(\.id), [a, b])
            XCTAssertEqual(spaces?.rows.first { $0.current }?.id, a)
            type("f", browser)
            XCTAssertEqual(browser.spaceID, b, "the space at once")
            let tabs = browser.vim.menu
            XCTAssertEqual(tabs?.kind, .tabs)
            XCTAssertEqual(tabs?.title, "B")
            XCTAssertEqual(tabs?.rows.map(\.id), VimKeys.tabOrder(browser).map(\.id))
            XCTAssertTrue(tabs?.rows.contains { $0.id == inB.id } == true)
            // ⌫ with nothing typed: the spaces again, B now the one on screen.
            XCTAssertTrue(browser.vim.take(key("\u{7f}", code: 51), typing: false))
            XCTAssertEqual(browser.vim.menu?.kind, .spaces)
            XCTAssertEqual(browser.vim.menu?.rows.first { $0.current }?.id, b)
            type("j", browser)
            XCTAssertEqual(browser.spaceID, a)
            let order = VimKeys.tabOrder(browser)
            XCTAssertEqual(browser.vim.menu?.rows.map(\.label), VimMenu.labels(order.count))
            type("k", browser)
            XCTAssertNil(browser.vim.menu, "a tab picked puts it away")
            XCTAssertEqual(browser.activeID, order[2].id)
            type(" t", browser)
            XCTAssertEqual(browser.vim.menu?.kind, .tabs)
            XCTAssertEqual(browser.vim.menu?.title, "A")
            XCTAssertTrue(browser.vim.take(key("x", code: 7), typing: false), "a letter no row has: nothing")
            XCTAssertEqual(browser.tabs.count, order.count)
            XCTAssertTrue(browser.vim.take(key("\u{1b}", code: 53), typing: false))
            XCTAssertNil(browser.vim.menu)
            type(" s", browser)
            XCTAssertFalse(browser.vim.take(key("w", code: 13, flags: .command), typing: false), "⌘ keys go on")
            XCTAssertNil(browser.vim.menu)
        }
    }

    func testTheLeaderTwiceIsTheTabBefore() {
        withSpaces { browser, a, b, inB in
            let prefs = browser.prefs
            let on = prefs.vimKeys
            defer { prefs.vimKeys = on }
            prefs.vimKeys = true
            // Made as the window draws its layer, with Vim keys on.
            _ = browser.vim
            let order = VimKeys.tabOrder(browser)
            browser.select(order[0]); arrive()
            browser.select(order[1]); arrive()
            type("  ", browser); arrive()
            XCTAssertEqual(browser.activeID, order[0].id)
            type("  ", browser); arrive()
            XCTAssertEqual(browser.activeID, order[1].id, "and back")
            browser.switchSpace(to: b); arrive()
            XCTAssertEqual(browser.activeID, inB.id)
            type("  ", browser); arrive()
            XCTAssertEqual(browser.spaceID, a, "the tab before was another space's")
            XCTAssertEqual(browser.activeID, order[1].id)
        }
    }

    func testPrivateWindowHidesSpacesInVim() {
        let secret = Browser(record: WindowRecord(), privateWindow: true)
        let saved = secret.prefs.usesSpaces
        secret.prefs.usesSpaces = true
        defer {
            secret.closeAll()
            secret.prefs.usesSpaces = saved
        }
        secret.vim.openSpaces(in: secret)
        XCTAssertEqual(secret.vim.menu?.kind, .tabs, "falls back to the private window's own tabs")
        XCTAssertEqual(secret.vim.menu?.title, "Tabs")
        if case .success = VimCommandLine.prepare("space Home", in: secret) {
            XCTFail(":space is not available in a private window")
        }
        if case .success = VimCommandLine.prepare("spacenew", in: secret) {
            XCTFail(":spacenew is not available in a private window")
        }
    }

    func testOffUntilTurnedOn() {
        Store.settings.removeObject(forKey: "vim.keys")
        XCTAssertFalse(Preferences().vimKeys)
    }
}

@MainActor
private final class Pressed {
    var names: [String] = []
}

private struct PressedRow: View {
    let seen: Pressed
    let name: String
    var body: some View {
        Text(name).onVimPress { seen.names.append(name) }
    }
}

@MainActor
private final class Drawn {
    var shown: [String: Bool] = [:]
    var lit: [String] { shown.filter(\.value).map(\.key).sorted() }
}

/// A row that says, each time it is drawn, whether it was drawn picked.
private struct LitRow: View {
    let name: String
    @ObservedObject var list: VimList
    let drawn: Drawn
    var body: some View {
        let picked = list.selected == name
        drawn.shown[name] = picked
        return Text(name).vimRow(name, in: list)
    }
}
