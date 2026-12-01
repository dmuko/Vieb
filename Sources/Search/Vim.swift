import AppKit
import Combine
import SwiftUI
import WebKit

// Vim keys, as Vimium has them, but read by Search itself rather than by a
// script in every page (docs/VIM.md). Off unless turned on (Settings ›
// Keyboard & Mouse › Vim keys); while off, the window's key monitor asks
// one Bool and nothing here runs.
//
// The keys come through ContentView.take, the one place every key of a
// browser window passes before WebKit, SwiftUI and the menus. Nothing is
// injected into pages: a command that needs the page (scrolling) runs one
// call in Search's own world when it is pressed, and whether the caret is in
// a field is what Forms.swift already tells the tab (Tab.typing).
//
// A key is read as the character the layout types, so on a Finnish keyboard
// / is ⇧7 and [ is ⌥8, as in Vimium. Never with ⌘ held: every shortcut of
// Search's and the Mac's stays as it was.

/// A command a key can run. The raw values are Vimium's names, so a line of
/// a Vimium mapping means the same here.
enum VimCommand: String, CaseIterable {
    case scrollDown, scrollUp, scrollLeft, scrollRight
    case scrollPageDown, scrollPageUp, scrollToTop, scrollToBottom
    case nextTab, previousTab, firstTab, lastTab
    case removeTab, restoreTab, createTab, duplicateTab
    case goBack, goForward, reload
    case enterFindMode, performFind, performBackwardsFind
    case copyCurrentUrl
    case enterInsertMode
    case showHelp
    case linkHints = "LinkHints.activateMode"
    case linkHintsNewTab = "LinkHints.activateModeToOpenInNewTab"
    case focusInput
    case openField = "Vomnibar.activate"
    case openFieldNewTab = "Vomnibar.activateInNewTab"
    case openBookmarks = "Vomnibar.activateBookmarks"
    case openBookmarksNewTab = "Vomnibar.activateBookmarksInNewTab"
    case openTabs = "Vomnibar.activateTabSelection"
    case editAddress = "Vomnibar.activateEditUrl"
    case editAddressNewTab = "Vomnibar.activateEditUrlInNewTab"
    /// Search's own, not Vimium's: dd on a row of History, Downloads or
    /// Bookmarks takes it out of the list.
    case removeRow
    /// Search's own too: gs puts the keys in the tab list (the column or
    /// the row across the top), j and k walking it.
    case focusTabList
    /// Vimium's name, with no key of its own there: p in the tab list.
    case togglePinTab
    /// Search's own, as Vimium has no spaces: gn and gp go to the space
    /// after and before, as Next and Previous Space do.
    case nextSpace, previousSpace
    /// Search's own too, after the leader (VimMenu.swift): the spaces by
    /// letters, then the tabs of the one picked; the tabs of this space.
    case spaceMenu, tabMenu
    /// Vimium's name (its ^): the tab in front before this one, in
    /// whichever space it is.
    case visitPreviousTab
    /// Vim's and Vieb's :, which Vimium has not: the field as a command
    /// line (VimCommandLine.swift).
    case enterCommandMode

    /// Vimium's own keys for them, made for a row of tabs across the top:
    /// K goes right, J left.
    static let defaults: [String: VimCommand] = [
        "j": .scrollDown, "k": .scrollUp, "h": .scrollLeft, "l": .scrollRight,
        "d": .scrollPageDown, "u": .scrollPageUp, "gg": .scrollToTop, "G": .scrollToBottom,
        "K": .nextTab, "gt": .nextTab, "J": .previousTab, "gT": .previousTab,
        "g0": .firstTab, "g$": .lastTab,
        "x": .removeTab, "X": .restoreTab, "t": .createTab, "yt": .duplicateTab,
        "H": .goBack, "L": .goForward, "r": .reload,
        "/": .enterFindMode, "n": .performFind, "N": .performBackwardsFind,
        "yy": .copyCurrentUrl,
        "i": .enterInsertMode,
        "?": .showHelp,
        "f": .linkHints, "F": .linkHintsNewTab, "gi": .focusInput,
        "o": .openField, "O": .openFieldNewTab, "b": .openBookmarks, "B": .openBookmarksNewTab,
        "T": .openTabs, "ge": .editAddress, "gE": .editAddressNewTab,
        "gs": .focusTabList,
        "gn": .nextSpace, "gp": .previousSpace,
        "<leader>s": .spaceMenu, "<leader>t": .tabMenu, "<leader><leader>": .visitPreviousTab,
        ":": .enterCommandMode,
    ]

    /// The leader, as Vim's own `let mapleader` sets it: Space unless a
    /// line of the mappings says otherwise.
    static let leader = "<space>"

    /// Up and down a list of suggestions with the caret still in its field
    /// (the address field's, ⌘K's), as in Vimium's: ⌃J and ⌃N down, ⌃K and
    /// ⌃P up. Not mappable, and only while a list is up, so ⌃K still takes
    /// the rest of the line in a field with none.
    static let listSteps: [String: Int] = ["<c-j>": 1, "<c-n>": 1, "<c-k>": -1, "<c-p>": -1]

    /// The keys for the way the tabs run. Down a column, J goes down to
    /// the tab below and K up to the one above, as j and k move in Vim;
    /// Vimium's K-is-right only reads that way in a row across the top.
    /// gt and gT stay next and previous either way.
    static func defaults(column: Bool, rows: Bool = false) -> [String: VimCommand] {
        var map = defaults
        if column {
            map["J"] = .nextTab
            map["K"] = .previousTab
        }
        // A list whose rows can go (History, Downloads, Bookmarks): dd
        // takes one out, as in Vim, so d alone is no longer half a page.
        if rows {
            map["d"] = nil
            map["dd"] = .removeRow
        }
        return map
    }

    /// Held down, the key runs again: scrolling and walking the tabs. The
    /// others run once, so a held x doesn't close the window's every tab.
    var repeats: Bool {
        switch self {
        case .scrollDown, .scrollUp, .scrollLeft, .scrollRight, .scrollPageDown, .scrollPageUp,
             .nextTab, .previousTab, .performFind, .performBackwardsFind: true
        default: false
        }
    }

    /// What it does, in the help's words.
    var title: String {
        switch self {
        case .scrollDown: "Scroll down"
        case .scrollUp: "Scroll up"
        case .scrollLeft: "Scroll left"
        case .scrollRight: "Scroll right"
        case .scrollPageDown: "Scroll half a page down"
        case .scrollPageUp: "Scroll half a page up"
        case .scrollToTop: "Go to the top"
        case .scrollToBottom: "Go to the bottom"
        case .nextTab: "Next tab"
        case .previousTab: "Previous tab"
        case .firstTab: "First tab"
        case .lastTab: "Last tab"
        case .removeTab: "Close tab"
        case .restoreTab: "Reopen closed tab"
        case .createTab: "New tab"
        case .duplicateTab: "Duplicate tab"
        case .goBack: "Back"
        case .goForward: "Forward"
        case .reload: "Reload"
        case .enterFindMode: "Find in page"
        case .performFind: "Next match"
        case .performBackwardsFind: "Previous match"
        case .copyCurrentUrl: "Copy the page's address"
        case .enterInsertMode: "Keys to the page until Escape"
        case .showHelp: "Show these keys"
        case .linkHints: "Click a link or button"
        case .linkHintsNewTab: "Open a link in a new tab"
        case .focusInput: "Type in the first field"
        case .openField: "Open an address or search"
        case .openFieldNewTab: "Open in a new tab"
        case .openBookmarks: "Open a bookmark"
        case .openBookmarksNewTab: "Open a bookmark in a new tab"
        case .openTabs: "Switch to an open tab"
        case .editAddress: "Edit the address"
        case .editAddressNewTab: "Edit the address into a new tab"
        case .removeRow: "Remove the row from the list"
        case .focusTabList: "Go to the tab list"
        case .togglePinTab: "Pin or unpin the tab"
        case .nextSpace: "Next space"
        case .previousSpace: "Previous space"
        case .spaceMenu: "Pick a space, then a tab"
        case .tabMenu: "Pick a tab of this space"
        case .visitPreviousTab: "Previous tab"
        case .enterCommandMode: "Command line"
        }
    }

    enum Group: String, CaseIterable {
        case page = "Page", links = "Links", opening = "Opening", tabs = "Tabs", find = "Find", other = "Other"
    }

    var group: Group {
        switch self {
        case .scrollDown, .scrollUp, .scrollLeft, .scrollRight, .scrollPageDown, .scrollPageUp,
             .scrollToTop, .scrollToBottom, .goBack, .goForward, .reload, .copyCurrentUrl: .page
        case .nextTab, .previousTab, .firstTab, .lastTab, .removeTab, .restoreTab, .createTab, .duplicateTab,
             .focusTabList, .togglePinTab, .nextSpace, .previousSpace, .spaceMenu, .tabMenu,
             .visitPreviousTab: .tabs
        case .enterFindMode, .performFind, .performBackwardsFind: .find
        case .linkHints, .linkHintsNewTab, .focusInput: .links
        case .openField, .openFieldNewTab, .openBookmarks, .openBookmarksNewTab, .openTabs, .editAddress,
             .editAddressNewTab, .enterCommandMode: .opening
        case .enterInsertMode, .showHelp, .removeRow: .other
        }
    }
}

/// What keys run: a Vim key's command, or a line of the command line
/// (VimCommandLine.swift). A line is mapped by its command's name alone
/// (map <leader>, settings) or as Vim writes one, the : and all
/// (map <leader>g :open github.com<cr>): without its <cr>, the command line
/// comes up with the line in it, for the rest to be typed. In a field (imap,
/// docs/VIM.md 14) keys press other keys: imap jj <esc>.
enum VimAction: Hashable {
    case command(VimCommand)
    /// The line without its :, run as Return runs it, or, `run` false,
    /// put in the command line.
    case line(String, run: Bool)
    /// Keys pressed as if typed, each as written (<esc>): imap's.
    case keys([String])

    var command: VimCommand? {
        if case .command(let command) = self { return command }
        return nil
    }

    /// Held down, the key runs again: only a Vim key's command can.
    var repeats: Bool { command?.repeats ?? false }

    /// As a line of the mappings writes it: the command's name, or the
    /// line as Vim's (:open github.com<cr>), a name alone as itself.
    var written: String {
        switch self {
        case .command(let command):
            return command.rawValue
        case .keys(let keys):
            return keys.joined()
        case .line(let text, let run):
            if run, !text.contains(where: \.isWhitespace), !text.isEmpty { return text }
            // Spaces at the end would be lost from the line: as Vim writes them.
            let trailing = text.reversed().prefix { $0 == " " }.count
            let shown = text.dropLast(trailing) + String(repeating: "<space>", count: trailing)
            return ":" + shown + (run ? "<cr>" : "")
        }
    }

    /// What it does, in the help's words: the command's title, or the
    /// line as typed when it says more than its command's name.
    @MainActor var title: String {
        switch self {
        case .command(let command):
            return command.title
        case .keys(let keys):
            return "Press " + keys.map { VimMappings.pressable[$0] ?? $0 }.joined(separator: " ")
        case .line(let text, let run):
            let line = VimCommandLine.read(text)
            guard run, line.words.isEmpty, let command = VimCommandLine.known(line.name) else {
                return ":" + text + (run ? "" : "…")
            }
            return command.title
        }
    }
}

/// Settings › Vim keys › Custom key mappings: lines as Vimium's own
/// options take them, so a Vimium configuration can be pasted as it is.
///
///     " a comment (# too)
///     map <c-d> scrollPageDown
///     unmap x
///     unmapAll
///     let mapleader = ","
///     map <leader>x removeTab
///     imap jj <esc>
///     iunmap jj
///
/// A command is named as Vimium names it, or as the command line does
/// (settings, view.reader), or written as Vim's line (:open github.com<cr>).
/// A key is a run of the characters it types, ⌃ and a letter written <c-d>,
/// Space <space>, the leader <leader>; ⌥ and ⌘ aren't Vim's here. imap's
/// keys are a field's: typed there, they press Escape, Return, Tab or ⌫.
struct VimMappings: Equatable {
    struct Problem: Equatable {
        /// From 1, as the field shows its lines.
        let line: Int
        let message: String
    }

    /// The lines in order: each maps or unmaps over what came before.
    enum Change: Equatable {
        case map(String, VimAction)
        case unmap(String)
        case unmapAll
        /// imap and iunmap: a field's keys, pressing others (.keys).
        case imap(String, VimAction)
        case iunmap(String)
        /// let mapleader = "…": the key, as a key is written (<space>).
        case leader(String)
    }

    private(set) var changes: [Change] = []
    private(set) var problems: [Problem] = []

    @MainActor init(_ text: String) {
        for (index, raw) in text.components(separatedBy: .newlines).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("\"") || line.hasPrefix("#") { continue }
            let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
            if let problem = words[0] == "let" ? readLet(line) : read(words, line: line) {
                problems.append(Problem(line: index + 1, message: problem))
            }
        }
    }

    /// Nil when the line was understood (and is in `changes`).
    @MainActor private mutating func read(_ words: [String], line: String) -> String? {
        switch words[0] {
        case "map":
            guard words.count >= 3 else { return "map needs a key and a command: map <c-d> scrollPageDown" }
            if let problem = VimMappings.check(words[1]) { return problem }
            // What follows the keys: a line of the command line's, as Vim
            // writes one, takes the rest of it, spaces and all.
            let after = line.dropFirst(words[0].count).drop(while: \.isWhitespace)
                .dropFirst(words[1].count).drop(while: \.isWhitespace)
            if after.hasPrefix(":") {
                switch VimMappings.line(String(after)) {
                case .success(let action): changes.append(.map(words[1], action))
                case .failure(let problem): return problem.message
                }
                return nil
            }
            guard words.count == 3 else { return "Options after a command (count=…) aren't read here" }
            guard let action = VimMappings.action(words[2]) else {
                if case .success = VimMappings.pressed(words[2]) {
                    return "Keys pressing keys go in a field's mappings: imap \(words[1]) \(words[2])"
                }
                return "No command \(words[2]) here: ? lists them, and Tab in :map completes them"
            }
            changes.append(.map(words[1], action))
        case "imap", "inoremap":
            guard words.count >= 3 else { return "imap needs keys and the keys they press: imap jj <esc>" }
            if let problem = VimMappings.check(words[1]) { return problem }
            guard words.count == 3 else { return VimMappings.pressing }
            switch VimMappings.pressed(words[2]) {
            case .success(let keys): changes.append(.imap(words[1], .keys(keys)))
            case .failure(let problem): return problem.message
            }
        case "iunmap":
            guard words.count == 2 else { return "iunmap needs one key: iunmap jj" }
            if let problem = VimMappings.check(words[1]) { return problem }
            changes.append(.iunmap(words[1]))
        case "unmap":
            guard words.count == 2 else { return "unmap needs one key: unmap x" }
            if let problem = VimMappings.check(words[1]) { return problem }
            changes.append(.unmap(words[1]))
        case "unmapAll":
            guard words.count == 1 else { return "unmapAll takes nothing after it" }
            changes.append(.unmapAll)
        default:
            return "Lines start with map, imap, unmap, iunmap or unmapAll"
        }
        return nil
    }

    /// The leader the lines set: the last `let mapleader`'s, else Space.
    /// Unlike Vim's, it holds for every <leader>, the lines before it and
    /// the defaults too, so where the line stands makes no difference.
    var leader: String {
        for change in changes.reversed() {
            if case .leader(let key) = change { return key }
        }
        return VimCommand.leader
    }

    /// let mapleader = "," — Vim's own line. The key in quotes, single or
    /// double: a character, a space, <space> (or Vim's \<Space>), <c-x>.
    private static let letLeader = try! Regex(#"^let\s+mapleader\s*=\s*(["'])(.*)\1$"#)

    private mutating func readLet(_ line: String) -> String? {
        guard let match = line.firstMatch(of: VimMappings.letLeader),
              let value = match.output[2].substring.map(String.init)
        else {
            return line.hasPrefix("let mapleader")
                ? "Write the leader in quotes: let mapleader = \",\""
                : "Only let mapleader is read here"
        }
        var key = value.hasPrefix("\\<") ? String(value.dropFirst()) : value
        if key == " " { key = "<space>" }
        guard !key.isEmpty, VimMappings.keys(key).count == 1 else { return "The leader is one key: let mapleader = \",\"" }
        if let problem = VimMappings.check(key) { return problem }
        if key.lowercased() == "<leader>" { return "The leader can't be itself" }
        changes.append(.leader(VimMappings.normal(key)))
        return nil
    }

    /// The command by Vimium's name; any case, since a name typed from
    /// memory is easily off by one capital.
    static func command(_ name: String) -> VimCommand? {
        VimCommand(rawValue: name) ?? VimCommand.allCases.first { $0.rawValue.lowercased() == name.lowercased() }
    }

    /// What a command's name maps to: a Vim key's by Vimium's name first,
    /// so a Vimium configuration means what it did; else one of the
    /// command line's by its name or a short name (settings, view.reader),
    /// run as that line.
    @MainActor static func action(_ name: String) -> VimAction? {
        if let command = command(name) { return .command(command) }
        guard let known = VimCommandLine.known(name, begun: false) else { return nil }
        // One that can't run without what it takes (buffer): the command
        // line with its name in it, for that to be typed.
        if known.param != nil, !known.optional { return .line(known.name + " ", run: false) }
        return .line(known.name, run: true)
    }

    struct LineProblem: Error, Equatable { let message: String }

    /// The keys imap can press, as written, and what they are called.
    static let pressable: [String: String] = ["<esc>": "Escape", "<cr>": "Return", "<tab>": "Tab", "<bs>": "Delete"]
    /// Other names Vim has for them.
    private static let pressedAlias: [String: String] = [
        "<enter>": "<cr>", "<return>": "<cr>", "<backspace>": "<bs>", "<escape>": "<esc>",
    ]
    static let pressing = "imap presses keys: <esc>, <cr>, <tab>, <bs>"

    /// What imap's keys press, as written (<esc>, <Esc><Esc>): one or more
    /// of Escape, Return, Tab and ⌫, each by its name in lower case.
    static func pressed(_ written: String) -> Result<[String], LineProblem> {
        let keys = keys(written).map { key in
            let name = key.lowercased()
            return pressedAlias[name] ?? name
        }
        guard !keys.isEmpty, keys.allSatisfy({ pressable[$0] != nil }) else {
            return .failure(LineProblem(message: pressing))
        }
        return .success(keys)
    }

    /// A line of the command line's as Vim's mappings write it: its :,
    /// Space within it as <space> where it would be lost (at the end), and
    /// <cr> at its end to run it rather than leave it in the field.
    @MainActor static func line(_ written: String) -> Result<VimAction, LineProblem> {
        var text = written.hasPrefix(":") ? String(written.dropFirst()) : written
        text = text.replacingOccurrences(of: "<space>", with: " ", options: .caseInsensitive)
        var run = false
        for end in ["<cr>", "<enter>", "<return>"] where text.lowercased().hasSuffix(end) {
            text = String(text.dropLast(end.count))
            run = true
            break
        }
        if ["<cr>", "<enter>", "<return>"].contains(where: { text.lowercased().contains($0) }) {
            return .failure(LineProblem(message: "<cr> ends the line: one line a key"))
        }
        text = String(text.drop(while: \.isWhitespace))
        if run { text = text.trimmingCharacters(in: .whitespaces) }
        let name = VimCommandLine.read(text).name
        if name.isEmpty {
            return run ? .failure(LineProblem(message: "Nothing to run after the :")) : .success(.line("", run: false))
        }
        guard VimCommandLine.known(name) != nil else {
            return .failure(LineProblem(message: "No command \(name) here: ? lists them, and Tab in :map completes them"))
        }
        return .success(.line(text, run: run))
    }

    /// The keys split as typed: a character each, or a <…> name whole.
    static func keys(_ written: String) -> [String] {
        var keys: [String] = []
        var rest = Substring(written)
        while let first = rest.first {
            if first == "<", let end = rest.firstIndex(of: ">"), rest.distance(from: rest.startIndex, to: end) > 1 {
                keys.append(String(rest[...end]))
                rest = rest[rest.index(after: end)...]
            } else {
                keys.append(String(first))
                rest = rest.dropFirst()
            }
        }
        return keys
    }

    /// What is wrong with a key as written, if anything. Names are read
    /// in lower case, as Vimium does: <C-d> is <c-d>.
    private static func check(_ written: String) -> String? {
        for key in keys(written) where key.count > 1 {
            let name = key.lowercased()
            if name.hasPrefix("<a-") || name.hasPrefix("<m-") { return "\(key): ⌥ and ⌘ aren't Vim's keys here" }
            if name == "<esc>" { return "Escape stays Escape" }
            if name == "<space>" || name == "<leader>" { continue }
            guard name.count == 5, name.hasPrefix("<c-"), let letter = name.dropFirst(3).first,
                  letter.isASCII, letter.isLetter else {
                return "\(key) isn't a key here: write ⌃D as <c-d>"
            }
        }
        return nil
    }

    /// Keys as written, as Vim's sequences read them: <C-D> as <c-d>.
    static func normal(_ written: String) -> String {
        keys(written).map { $0.count > 1 ? $0.lowercased() : $0 }.joined()
    }

    /// `base` with the lines over it, every <leader> the leader.
    func applied(to base: [String: VimCommand]) -> [String: VimAction] {
        let leader = leader
        func key(_ written: String) -> String {
            VimMappings.normal(written).replacingOccurrences(of: "<leader>", with: leader)
        }
        var map = Dictionary(base.map { (key($0.key), VimAction.command($0.value)) }, uniquingKeysWith: { a, _ in a })
        for change in changes {
            switch change {
            case .map(let keys, let action): map[key(keys)] = action
            case .unmap(let keys): map[key(keys)] = nil
            case .unmapAll: map = [:]
            case .leader, .imap, .iunmap: break
            }
        }
        return map
    }

    /// A field's keys (imap), every <leader> the leader. None of their own
    /// until a line maps them, and unmapAll is the usual keys' alone.
    var insertMap: [String: VimAction] {
        let leader = leader
        func key(_ written: String) -> String {
            VimMappings.normal(written).replacingOccurrences(of: "<leader>", with: leader)
        }
        var map: [String: VimAction] = [:]
        for change in changes {
            switch change {
            case .imap(let keys, let action): map[key(keys)] = action
            case .iunmap(let keys): map[key(keys)] = nil
            case .map, .unmap, .unmapAll, .leader: break
            }
        }
        return map
    }
}

/// The keys typed so far, and what they come to. Nothing of a window in it,
/// so the tests feed it keys alone.
struct VimSequence {
    enum Outcome: Equatable {
        /// The keys make this command.
        case run(VimAction)
        /// The start of a longer key (g of gg): waiting for the next.
        case pending
        /// Nothing of Vim's: the key goes on to the page.
        case pass
    }

    var map: [String: VimAction] {
        didSet { split = VimSequence.split(map) }
    }
    /// The keys typed so far, a key each: <space> one, not seven.
    private(set) var keys: [String] = []
    /// `map` by its keys split the same way, so that < typed is < and not
    /// the start of <space>, and <, c, -, d, > typed one by one isn't <c-d>.
    private var split: [[String]: VimAction]

    /// The keys typed so far as written, for the badge.
    var typed: String { keys.joined() }
    /// The keys the last key made Vim forget (the g of gx): a field's held
    /// keys (imap) go on to it when they are.
    private(set) var dropped: [String] = []
    /// Keys that follow none are forgotten one at a time from the first,
    /// as Vim's own mappings do (jjjk is j and then jjk), rather than all
    /// at once as Vimium's: a field's keys (imap).
    var forgetsOneAtATime = false

    init(map: [String: VimAction]) {
        self.map = map
        split = VimSequence.split(map)
    }

    /// Vim keys' commands alone, as the defaults are.
    init(map: [String: VimCommand] = VimCommand.defaults) {
        self.init(map: map.mapValues(VimAction.command))
    }

    private static func split(_ map: [String: VimAction]) -> [[String]: VimAction] {
        Dictionary(map.map { (VimMappings.keys($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
    }

    /// Whether the keys typed so far begin with this one.
    func begins(with key: String) -> Bool { keys.first == key }

    mutating func feed(_ key: String) -> Outcome {
        dropped = []
        return step(key)
    }

    private mutating func step(_ key: String) -> Outcome {
        let typed = keys + [key]
        if let command = split[typed] {
            keys = []
            return .run(command)
        }
        if split.keys.contains(where: { $0.count > typed.count && $0.starts(with: typed) }) {
            keys = typed
            return .pending
        }
        // g then something that follows no g: forget the g, and the key
        // counts on its own, as it does in Vimium.
        guard !keys.isEmpty else { return .pass }
        if forgetsOneAtATime {
            dropped.append(keys.removeFirst())
        } else {
            dropped += keys
            keys = []
        }
        return step(key)
    }

    mutating func reset() {
        keys = []
        dropped = []
    }
}

@MainActor
final class VimKeys: ObservableObject {
    /// The keys of a longer key typed so far, for the badge.
    @Published private(set) var pending = ""
    /// The tab whose page has every key until Escape (i). Only that tab's:
    /// another tab is in the usual keys, and coming back finds it as left.
    @Published private(set) var insertTab: Tab.ID?
    /// The list of keys (?) is up.
    @Published var helping = false {
        didSet {
            guard !helping else { return }
            helpCommands = false
            helpQuery = ""
            helpPicked = 0
        }
    }
    /// The list shows every command keys can be mapped to rather than the
    /// keys: Tab, a letter typed, or Settings › Show all commands.
    @Published var helpCommands = false
    /// What is typed over the list, finding commands by name, words or keys.
    @Published var helpQuery = ""
    /// The row of those found that Return runs.
    @Published var helpPicked = 0
    /// Hints are up on a page (f, F): the letters picking one.
    @Published private(set) var hinting: Hinting?
    /// The leader's menu is up (<leader>s, <leader>t): its letters pick.
    @Published var menu: VimMenu?
    /// A key begun with the leader has waited a moment: what can follow it
    /// shows (which-key).
    @Published private(set) var showsNext = false

    struct Hinting: Equatable {
        /// This f's own: an answer to an earlier one (f, Escape, f again
        /// before the page answered) isn't taken for this one's.
        let id = UUID()
        /// The tab whose page has them: another tab in front ends them.
        let tab: Tab.ID?
        weak var page: PageView?
        /// F: the link opens in a tab behind this one.
        let newTab: Bool
        let alphabet: String
        var typed = ""
        /// The hints' letters, once the page has said how many there are:
        /// a letter no hint goes on with is turned away here, not asked of
        /// the page.
        var labels: [String]?
        /// Drawn on the page: until then letters wait in `typed`.
        var shown = false

        /// Whether a hint goes on with these letters; any might, until the
        /// labels are known.
        func goesOn(_ letters: String) -> Bool {
            labels?.contains { $0.hasPrefix(letters) } ?? true
        }

        static func == (a: Hinting, b: Hinting) -> Bool {
            a.id == b.id && a.tab == b.tab && a.page === b.page && a.newTab == b.newTab && a.typed == b.typed && a.shown == b.shown
                && a.labels == b.labels
        }
    }

    /// Posted with the page when the page took its hints away itself
    /// (scrolled, resized, went): VimPage.drawHints.
    static let hintsGone = Notification.Name("SearchVimHintsGone")

    private(set) weak var browser: Browser?
    private var sequence = VimSequence()
    /// Whether `sequence`'s keys are those for tabs down a column, and for
    /// a list whose rows can go.
    private var column = false
    private var removable = false
    /// Settings › Vim keys › Custom key mappings, as `sequence` has them.
    private var mapped = ""
    /// The leader the mappings set, and whether Space begins a key: then
    /// Space no longer presses a list's row, Return does.
    private(set) var leader = VimCommand.leader
    private var spaceLeads = false
    /// `sequence` made from the mappings once: until then it has the
    /// defaults as written, <leader> and all.
    private var built = false

    /// The keys as they are now, for the list of keys.
    var map: [String: VimAction] {
        guard let browser else { return sequence.map }
        let made = (written: browser.prefs.vimMappings, column: browser.prefs.sidebar, rows: list?.remove != nil)
        // Read again only when what it is made of has changed: the list of
        // keys and the command line's rows ask for it on every redraw.
        if let madeMap, madeMap.written == made.written, madeMap.column == made.column, madeMap.rows == made.rows {
            return madeMap.map
        }
        let map = VimMappings(made.written).applied(to: VimCommand.defaults(column: made.column, rows: made.rows))
        madeMap = (made.written, made.column, made.rows, map)
        return map
    }
    private var madeMap: (written: String, column: Bool, rows: Bool, map: [String: VimAction])?
    private var expiry: DispatchWorkItem?
    private var nextKeys: DispatchWorkItem?
    /// Search's own pages with rows to walk, each saying its tab.
    private let lists = NSHashTable<VimList>.weakObjects()
    /// A small window of Search's over the page while it is up (the site
    /// card, Downloads by its button): its rows have the keys, before the
    /// page's. Asked each time whether it is still up, since such a window
    /// goes without its views being told.
    private weak var lent: VimList?
    private var lentShown: () -> Bool = { false }
    var popover: VimList? {
        guard let lent, lentShown() else { return nil }
        return lent
    }

    func lend(_ list: VimList, while shown: @escaping () -> Bool) {
        lent = list
        lentShown = shown
    }
    /// gs: the tab list has the keys, this tab lit in it. Its own object,
    /// so a key redraws the two rows it lit and unlit, not every row.
    let tabCursor = VimTabCursor()
    /// The folded column slid out for gs, to go back in after.
    private var peekedForTabs = false
    /// The key that ended the last longer key (the n of gn) and what it
    /// ran: held down, its repeats are that command's, not the key's alone.
    private var held: (code: UInt16, action: VimAction)?
    /// A field's keys (imap, docs/VIM.md 14), in a sequence of their own.
    private var insertSequence = VimSequence(map: [String: VimAction]())
    /// The keys of a longer imap key typed so far (the first j of jj): kept
    /// from the field until the next key says whether they are that key,
    /// each with its key up once that has come, so the page never sees a
    /// key go up before it went down.
    private var heldBack: [(down: NSEvent, up: NSEvent?)] = []
    /// Keys a mapping took whose key up is still to come: kept from the
    /// field too, by key code.
    private var upsTaken: [UInt16: Int] = [:]
    private var heldExpiry: DispatchWorkItem?
    /// A held key on its way to its field, not to be held again.
    private var resending = false
    /// How a held key reaches its field, and how the keys imap presses are
    /// pressed: as if typed, so Escape is every Escape it ever was (the
    /// box let go of, i ended, the address field put away). Swapped in the
    /// tests.
    var resend: (NSEvent) -> Void = { event in event.window?.sendEvent(event) }
    var press: ([NSEvent]) -> Void = { events in
        // At the head of the queue, so a key typed after them comes after.
        for event in events.reversed() { NSApp.postEvent(event, atStart: true) }
    }
    /// A space coming in while the tab list has the keys (relight).
    private var arrivals: AnyCancellable?
    /// The tab in front changing, for <leader><leader>.
    private var fronts: AnyCancellable?
    /// A tab to pick once its space has come in (<leader><leader>).
    var selectOnArrival: Tab.ID?
    /// The page taking its hints away.
    private var hintsLost: NSObjectProtocol?
    /// This window's, for what is kept by window (<leader><leader>).
    let windowID = UUID()

    init(browser: Browser) {
        self.browser = browser
        hintsLost = NotificationCenter.default.addObserver(forName: VimKeys.hintsGone, object: nil, queue: .main) {
            [weak self] note in
            let page = note.object as AnyObject?
            MainActor.assumeIsolated {
                guard let self, let hints = self.hinting, hints.page === page else { return }
                self.hinting = nil
            }
        }
        // Told before the space is in (willSet): looked at once it is.
        arrivals = browser.$spaceID.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.relight()
                self?.arrived()
            }
        }
        fronts = browser.$activeID.sink { [weak self] _ in
            DispatchQueue.main.async { self?.note() }
        }
    }

    /// A page of Search's own with rows (Settings), as it appears: in
    /// place of any its tab had before.
    func register(_ list: VimList) {
        for old in lists.allObjects where old !== list && old.tab == list.tab { lists.remove(old) }
        lists.add(list)
    }

    /// The rows of a card over the page, else of the tab in front if it is
    /// such a page.
    var list: VimList? {
        if let popover { return popover }
        guard let id = browser?.activeID, browser?.peekInFront != true else { return nil }
        return lists.allObjects.first { $0.tab == id }
    }

    /// A field's keys as the mappings have them (imap), for the list of keys.
    var insertMap: [String: VimAction] {
        guard let browser else { return [:] }
        if built, mapped == browser.prefs.vimMappings { return insertSequence.map }
        return VimMappings(browser.prefs.vimMappings).insertMap
    }

    /// Whether the page in front has every key (i).
    var inserting: Bool {
        guard let id = insertTab else { return false }
        return browser?.activeID == id
    }

    /// The key as Vim names it: what the layout types, or <esc>, <c-j>.
    /// Nil for a key Vim has no word for (arrows, function keys), which
    /// then goes on as it came.
    static func name(of event: NSEvent) -> String? {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if flags.contains(.command) { return nil }
        if event.keyCode == 53 { return "<esc>" }
        // Space alone: a key of Vim's only if a mapping begins with it (the
        // leader's), else it goes on to the page as ever.
        if event.keyCode == 49, flags.isEmpty { return "<space>" }
        if flags.contains(.control) {
            guard let letter = event.charactersIgnoringModifiers?.lowercased(), letter.count == 1,
                  letter.unicodeScalars.allSatisfy({ $0.isASCII && $0.properties.isAlphabetic })
            else { return nil }
            return "<c-\(letter)>"
        }
        guard let typed = event.characters, typed.count == 1, let scalar = typed.unicodeScalars.first,
              // Return, Tab, Space, ⌫ and the private-use range AppKit puts
              // arrows and function keys in stay the page's.
              scalar.value > 0x20, scalar.value != 0x7F, !(0xF700...0xF8FF).contains(scalar.value)
        else { return nil }
        return typed
    }

    /// h j k l in the tab switcher (⌃Tab), pressed with the key it is held
    /// by: the same as the arrows. By the letter the layout types.
    static func switcherDirection(_ event: NSEvent) -> TabSwitcher.Direction? {
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "h": .left
        case "l": .right
        case "j": .down
        case "k": .up
        default: nil
        }
    }

    /// A key of the window's, before Search's own keys and the page's.
    /// True when it was Vim's and goes no further. `typing`: the caret is
    /// in a field, the page's or Search's, and every key but Escape is the
    /// field's (Escape is `leaveField`'s, after Search's own Escapes).
    func take(_ event: NSEvent, typing: Bool) -> Bool {
        guard let browser else { return false }
        if !event.isARepeat { held = nil }
        let name = VimKeys.name(of: event)
        build(browser)
        // A field's own keys (imap), before anything else reads the key:
        // the caret is in a field, or the page has every key (i). Not while
        // something of Vim's over the page has the keys (the list of keys,
        // the leader's menu, hints), even with a field's caret behind it.
        if typing || inserting, !helping, menu == nil, hinting == nil {
            if fieldKey(event, name: name, in: browser) { return true }
        } else {
            letGoHeld()
        }
        // ⌃J and the rest in a list's field: before everything, since the
        // caret is in a field and every other key is the field's.
        if let name, let step = VimCommand.listSteps[name], browser.walksList(from: event) {
            browser.walk(step)
            return true
        }
        // The site card under the address being edited: the letters are
        // the address's, so ⌃J and ⌃K walk the card's lines, and Return
        // presses the one lit, if one is.
        if typing, let card = popover {
            if let name, let step = VimCommand.listSteps[name] {
                card.move(step)
                return true
            }
            let plain = event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            if plain, [36, 76].contains(event.keyCode), card.press() { return true }
            if name == "<esc>", card.selected != nil {
                card.selected = nil
                return true
            }
        }

        if helping { return helpKey(event, name: name, in: browser) }
        // The leader's menu: before the field's keys, since a space come in
        // may put the caret in its new tab's field.
        if menu != nil, let taken = menuKey(event, name: name, in: browser) { return taken }
        if let hints = hinting {
            if let taken = hint(event, name: name, hints, in: browser) { return taken }
        }
        if inserting {
            guard name == "<esc>" else { return false }
            insertTab = nil
            return true
        }
        if tabCursor.id != nil {
            if typing {
                leaveTabs()
            } else if sequence.typed.isEmpty, let taken = tabKey(event, name: name, in: browser) {
                return taken
            }
        }
        // Return and Space press the picked row; Escape lets go of it.
        if !typing, sequence.typed.isEmpty, let list {
            let plain = event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            if plain, presses(event), list.press() { return true }
            if name == "<esc>", list.selected != nil {
                list.selected = nil
                return true
            }
        }
        if typing || name == nil {
            clear()
            return false
        }
        if name == "<esc>" {
            // A half-typed key is let go of; otherwise Escape is Search's
            // and the page's as ever.
            guard !sequence.typed.isEmpty else { return false }
            clear()
            return true
        }
        // The leader held down: once is all, not <leader><leader>.
        if event.isARepeat, sequence.begins(with: leader) { return true }
        // The n of gn held down: gn again if it repeats (gt does), else
        // nothing, never n alone (the next match).
        if event.isARepeat, let held, held.code == event.keyCode {
            if held.action.repeats { run(held.action, in: browser, repeating: true) }
            return true
        }
        let longer = !sequence.typed.isEmpty
        switch sequence.feed(name!) {
        case .pass:
            clear()
            return false
        case .pending:
            pending = sequence.typed
            // A key begun with the leader waits for the next however long
            // it takes, and after a moment shows what can come next.
            if sequence.begins(with: leader) {
                expiry?.cancel()
                showNext()
            } else {
                expire()
            }
            return true
        case .run(let action):
            clear()
            if event.isARepeat, !action.repeats { return true }
            if longer, !event.isARepeat { held = (event.keyCode, action) }
            run(action, in: browser, repeating: event.isARepeat)
            return true
        }
    }

    /// The keys as the mappings and the window have them now: read again
    /// when the mappings, the tabs' column or the list in front changed.
    private func build(_ browser: Browser) {
        let rows = list?.remove != nil
        let written = browser.prefs.vimMappings
        guard !built || browser.prefs.sidebar != column || rows != removable || written != mapped else { return }
        built = true
        column = browser.prefs.sidebar
        removable = rows
        mapped = written
        let mappings = VimMappings(written)
        sequence = VimSequence(map: mappings.applied(to: VimCommand.defaults(column: column, rows: rows)))
        leader = mappings.leader
        spaceLeads = sequence.map.keys.contains { VimMappings.keys($0).first == "<space>" }
        clear()
        letGoHeld()
        insertSequence = VimSequence(map: mappings.insertMap)
        insertSequence.forgetsOneAtATime = true
    }

    // MARK: a field's keys (imap)

    /// A key typed into a field where Vim's own keys don't listen (the
    /// address in the tab itself): imap's keys alone.
    func typeKey(_ event: NSEvent) -> Bool {
        guard let browser else { return false }
        build(browser)
        return fieldKey(event, name: VimKeys.name(of: event), in: browser)
    }

    /// A key typed in a field, or into a page in i, as imap has it: the
    /// start of a longer key is held back from the field (the first j of
    /// jj) until the next key says whether it is that key, or a second has
    /// gone by; the whole key presses what it is mapped to in their place.
    /// Not in the command line, nor in the mappings' own field, where
    /// imap jj <esc> is written. True when the key was taken.
    private func fieldKey(_ event: NSEvent, name: String?, in browser: Browser) -> Bool {
        if resending { return false }
        guard !insertSequence.map.isEmpty, !browser.commanding, !VimKeys.writesMappings(event),
              let name, !event.isARepeat, !VimKeys.composing(event)
        else {
            letGoHeld()
            return false
        }
        // Pressed again: an earlier press's key up, if it never came, is
        // no longer waited for.
        upsTaken[event.keyCode] = nil
        let outcome = insertSequence.feed(name)
        // The keys held that are no start of a key with this one: into the
        // field first, the rest still held.
        if !insertSequence.dropped.isEmpty { resendHeld(insertSequence.dropped.count) }
        switch outcome {
        case .pass:
            return false
        case .pending:
            heldBack.append((event, nil))
            heldExpiry?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.letGoHeld() }
            heldExpiry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
            return true
        case .run(let action):
            heldExpiry?.cancel()
            // The keys of the mapping go up unseen, as they went down.
            for key in heldBack where key.up == nil { upsTaken[key.down.keyCode, default: 0] += 1 }
            upsTaken[event.keyCode, default: 0] += 1
            heldBack = []
            if case .keys(let keys) = action { press(VimKeys.events(keys, like: event)) }
            return true
        }
    }

    /// The keys held back go on into their field, as typed: the next key
    /// was none of imap's, a second went by, or the window was clicked.
    func letGoHeld() {
        insertSequence.reset()
        resendHeld()
    }

    /// The first `count` keys held, or all of them, into their field.
    private func resendHeld(_ count: Int? = nil) {
        heldExpiry?.cancel()
        heldExpiry = nil
        guard !heldBack.isEmpty else { return }
        let keys = Array(heldBack.prefix(count ?? heldBack.count))
        heldBack.removeFirst(keys.count)
        resending = true
        for key in keys {
            resend(key.down)
            if let up = key.up { resend(up) }
        }
        resending = false
    }

    /// A key going up in this window: kept back if its key down is held
    /// (sent after it), or was a mapping's. True when it was kept.
    func keyUp(_ event: NSEvent) -> Bool {
        if let index = heldBack.firstIndex(where: { $0.down.keyCode == event.keyCode && $0.up == nil }) {
            heldBack[index].up = event
            return true
        }
        guard let taken = upsTaken[event.keyCode] else { return false }
        upsTaken[event.keyCode] = taken > 1 ? taken - 1 : nil
        return true
    }

    /// The keys imap presses (<esc>, <cr>, <tab>, <bs>), down and up, for
    /// the window `event` was typed in.
    static func events(_ keys: [String], like event: NSEvent) -> [NSEvent] {
        let codes: [String: (UInt16, String)] = [
            "<esc>": (53, "\u{1b}"), "<cr>": (36, "\r"), "<tab>": (48, "\t"), "<bs>": (51, "\u{7f}"),
        ]
        // Each its own moment, so <esc><esc> is two presses and not one
        // seen twice (PageView.same).
        return keys.compactMap { codes[$0] }.enumerated().flatMap { index, key in
            let (code, characters) = key
            return [NSEvent.EventType.keyDown, .keyUp].compactMap { type in
                NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
                                 timestamp: event.timestamp + TimeInterval(index) * 0.001,
                                 windowNumber: event.windowNumber, context: nil, characters: characters,
                                 charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)
            }
        }
    }

    /// A word being composed (Japanese, a dead key's accent): its keys are
    /// its own.
    private static func composing(_ event: NSEvent) -> Bool {
        (event.window?.firstResponder as AnyObject as? NSTextInputClient)?.hasMarkedText() == true
    }

    /// The caret in Settings › Vim keys › Custom key mappings.
    private static func writesMappings(_ event: NSEvent) -> Bool {
        (event.window?.firstResponder as? NSView)?.identifier == VimMappingsEditor.identifier
    }

    /// Every command, as Settings › Vim keys › Show all commands lists
    /// them: the list of keys at its commands.
    func showCommands() {
        helping = true
        helpCommands = true
        helpQuery = ""
        helpPicked = 0
    }

    /// The list of keys and commands (?) has every key while it is up:
    /// what is typed finds commands, ↓ and ↑ (⌃J and ⌃K) pick one and
    /// Return runs it, Tab goes between the keys and the commands, and
    /// Escape, or ? with nothing typed, puts it away. A key with ⌘ puts it
    /// away and goes on.
    private func helpKey(_ event: NSEvent, name: String?, in browser: Browser) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if flags.contains(.command) {
            helping = false
            return false
        }
        let rows = helpCommands ? VimHelp.commandRows(helpQuery, map: map) : []
        func pick(_ step: Int) {
            guard helpCommands, !rows.isEmpty else { return }
            helpPicked = (helpPicked + step + rows.count) % rows.count
        }
        if let name, let step = VimCommand.listSteps[name] {
            pick(step)
            return true
        }
        switch event.keyCode {
        case 53:
            helping = false
            return true
        case 48:
            helpCommands.toggle()
            helpPicked = 0
            return true
        case 125:
            pick(1)
            return true
        case 126:
            pick(-1)
            return true
        case 36, 76:
            let row = rows.indices.contains(helpPicked) ? rows[helpPicked] : nil
            helping = false
            if let row { run(row) }
            return true
        case 51:
            if !helpQuery.isEmpty {
                helpQuery.removeLast()
                helpPicked = 0
            }
            return true
        default:
            break
        }
        if name == "?", helpQuery.isEmpty {
            helping = false
            return true
        }
        guard !flags.contains(.control), let typed = event.characters, typed.count == 1,
              let scalar = typed.unicodeScalars.first, scalar.value >= 0x20, scalar.value != 0x7F,
              !(0xF700...0xF8FF).contains(scalar.value)
        else { return true }
        helpQuery += typed
        helpCommands = true
        helpPicked = 0
        return true
    }

    /// A row of the list of commands, run as keys mapped to its name would
    /// run it: one that takes what it can't do without (buffer) in the
    /// command line, for that to be typed.
    func run(_ row: VimHelp.Row) {
        guard let browser, let action = VimMappings.action(row.name) else { return }
        helping = false
        run(action, in: browser, repeating: false)
    }

    /// Escape with the caret in a box on the page: the box lets it go and
    /// the keys are Vim's again, as in Vimium. Search's own fields (the
    /// address field, the find bar) keep their Escape.
    func leaveField(_ event: NSEvent) -> Bool {
        guard let browser, event.keyCode == 53, let tab = browser.active, let page = tab.built,
              event.window?.firstResponder === page, tab.typing || page.inputContext != nil
        else { return false }
        page.evaluateInSearch(VimPage.blur)
        tab.typing = false
        return true
    }

    /// A click on the page's cover: the leader's menu, or what can follow,
    /// put away, as Escape would.
    func putAwayLeader() {
        menu = nil
        clear()
    }

    private func clear() {
        expiry?.cancel()
        expiry = nil
        nextKeys?.cancel()
        nextKeys = nil
        if showsNext { showsNext = false }
        sequence.reset()
        if !pending.isEmpty { pending = "" }
    }

    /// Return presses a list's row, and Space too unless it begins a key
    /// (the leader).
    private func presses(_ event: NSEvent) -> Bool {
        [36, 76].contains(event.keyCode) || (event.keyCode == 49 && !spaceLeads)
    }

    /// What can follow the keys typed shows, if nothing does in 0.4 s.
    private func showNext() {
        nextKeys?.cancel()
        // Already up: it follows the keys typed at once, rather than going
        // and coming back with the page's cover between two keys.
        guard !showsNext else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.pending.isEmpty else { return }
            self.showsNext = true
        }
        nextKeys = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// A key half typed is forgotten after a second, as Vim's timeoutlen.
    private func expire() {
        expiry?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.clear() }
        expiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    /// A command run by its name from the command line (VimCommandLine),
    /// as its key would run it.
    func perform(_ command: VimCommand) {
        guard let browser else { return }
        run(command, in: browser, repeating: false)
    }

    private func run(_ action: VimAction, in browser: Browser, repeating: Bool) {
        switch action {
        case .command(let command): run(command, in: browser, repeating: repeating)
        case .line(let text, let run): runLine(text, run: run, in: browser)
        // A field's alone (fieldKey): no key of Vim's own presses keys.
        case .keys: break
        }
    }

    /// A line of the command line's mapped to keys: run as Return runs it,
    /// what is wrong said as the line would say it, or, with no <cr>, put
    /// in the command line for the rest to be typed.
    private func runLine(_ text: String, run: Bool, in browser: Browser) {
        if tabCursor.id != nil { leaveTabs() }
        guard run else { return browser.openCommandLine(with: text) }
        switch VimCommandLine.prepare(text, in: browser) {
        case .success(let go):
            go()
        case .failure(let problem):
            if problem.refused { NSSound.beep() }
            browser.announce(problem.message)
        }
    }

    private func run(_ command: VimCommand, in browser: Browser, repeating: Bool) {
        if tabCursor.id != nil {
            if walkTabs(command, in: browser) { return }
            leaveTabs()
        }
        if let list, walk(list, command) { return }
        let step = VimPage.step
        switch command {
        case .scrollDown: VimPage.scroll(browser, .by(dx: 0, dy: step), smooth: !repeating)
        case .scrollUp: VimPage.scroll(browser, .by(dx: 0, dy: -step), smooth: !repeating)
        case .scrollLeft: VimPage.scroll(browser, .by(dx: -step, dy: 0), smooth: !repeating)
        case .scrollRight: VimPage.scroll(browser, .by(dx: step, dy: 0), smooth: !repeating)
        case .scrollPageDown: VimPage.scroll(browser, .half(1), smooth: !repeating)
        case .scrollPageUp: VimPage.scroll(browser, .half(-1), smooth: !repeating)
        case .scrollToTop: VimPage.scroll(browser, .top, smooth: true)
        case .scrollToBottom: VimPage.scroll(browser, .bottom, smooth: true)
        case .nextTab: browser.step(1)
        case .previousTab: browser.step(-1)
        case .firstTab: browser.select(index: 0)
        case .lastTab: browser.select(index: browser.tabShortcutTargets.count - 1)
        case .removeTab: browser.closeFront()
        case .restoreTab: browser.reopen()
        case .createTab: browser.launch()
        case .duplicateTab: browser.duplicate()
        case .goBack: browser.back()
        case .goForward: browser.forward()
        case .reload: browser.reload()
        case .enterFindMode: browser.openFind()
        case .performFind: browser.look(forward: true)
        case .performBackwardsFind: browser.look(forward: false)
        case .copyCurrentUrl: browser.copyAddress()
        case .enterInsertMode: insertTab = browser.activeID
        case .showHelp: helping = true
        case .linkHints: showHints(in: browser, newTab: false)
        case .linkHintsNewTab: showHints(in: browser, newTab: true)
        case .focusInput: VimPage.page(browser)?.evaluateInSearch(VimPage.focusInput)
        case .openField: browser.edit()
        case .openFieldNewTab: browser.launch()
        case .openBookmarks: browser.openBookmarksField(newTab: false)
        case .openBookmarksNewTab: browser.openBookmarksField(newTab: true)
        case .openTabs: browser.summon()
        case .editAddress: browser.editAddress(newTab: false)
        case .editAddressNewTab: browser.editAddress(newTab: true)
        case .focusTabList: enterTabs(in: browser)
        case .nextSpace: stepSpace(1, in: browser)
        case .previousSpace: stepSpace(-1, in: browser)
        case .spaceMenu: openSpaces(in: browser)
        case .tabMenu: openTabs(in: browser, fromSpaces: false)
        case .visitPreviousTab: visitPrevious(in: browser)
        case .enterCommandMode: browser.openCommandLine()
        case .togglePinTab:
            guard let tab = browser.active else { break }
            if tab.pin != nil { browser.unpin(tab) } else { browser.pin(tab) }
        case .removeRow: break
        }
    }

    // MARK: the tab list (gs)

    /// The tabs as the list draws them, top to bottom or left to right: in
    /// the column the pins' squares, then the pins kept as rows (those in
    /// a folded folder left out, as they are), then groups and the rest.
    /// A pair counts once, by its first page.
    static func tabOrder(_ browser: Browser) -> [Tab] {
        let shown = browser.shownTabs
        guard browser.prefs.sidebar else { return shown }
        let here = Set(shown.map(\.id))
        let listed = browser.pinRowLines().compactMap { line -> Tab? in
            if case .pin(let tab, _) = line { return tab }
            return nil
        }
        return (browser.squarePins + listed).filter { here.contains($0.id) } + shown.filter { $0.pin == nil }
    }

    private func enterTabs(in browser: Browser) {
        let order = VimKeys.tabOrder(browser)
        let here = browser.activeSplit?.left ?? browser.activeID
        tabCursor.id = order.first { $0.id == here }?.id ?? order.first?.id
        guard tabCursor.id != nil else { return }
        // A folded column comes out for a look, as the pointer at its edge
        // brings it, and goes back in when the keys leave it.
        if browser.prefs.sidebar, browser.folded, !browser.peeking {
            browser.peeking = true
            peekedForTabs = true
        }
    }

    func leaveTabs() {
        tabCursor.id = nil
        if peekedForTabs, let browser, browser.peeking { browser.peeking = false }
        peekedForTabs = false
    }

    /// Return, Space, p and Escape in the tab list. Nil for a key the
    /// list leaves to the usual keys (j, gg, x: see walkTabs).
    private func tabKey(_ event: NSEvent, name: String?, in browser: Browser) -> Bool? {
        relight()
        guard let id = tabCursor.id, let tab = browser.tabs.first(where: { $0.id == id }) else {
            leaveTabs()
            return nil
        }
        let plain = event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
        if plain, presses(event) {
            // The tab lit is the space's going: nothing to pick yet.
            if browser.spaceComing != nil { return true }
            leaveTabs()
            if browser.activeID != tab.id { browser.select(tab) }
            return true
        }
        switch name {
        case "<esc>":
            leaveTabs()
            return true
        case "p":
            if browser.spaceComing != nil { return true }
            if tab.pin != nil { browser.unpin(tab) } else { browser.pin(tab) }
            return true
        default:
            return nil
        }
    }

    /// The keys of the tab list's own (walkTabs), the space's besides.
    private static let tabListCommands: Set<VimCommand> = [
        .scrollDown, .scrollUp, .scrollLeft, .scrollRight, .scrollPageDown, .scrollPageUp,
        .scrollToTop, .scrollToBottom, .focusTabList, .togglePinTab, .removeTab, .removeRow, .copyCurrentUrl,
    ]

    /// The space a key in the tab list goes to: gn and gp, and h and l
    /// down a column, where the spaces lie left and right of it as a swipe
    /// brings them. Across the top h and l walk the row; with spaces off,
    /// they walk the column as j and k do.
    private func spaceStep(_ command: VimCommand, in browser: Browser) -> Int? {
        let across = browser.prefs.sidebar && browser.prefs.usesSpaces
        switch command {
        case .nextSpace: return 1
        case .previousSpace: return -1
        case .scrollRight where across: return 1
        case .scrollLeft where across: return -1
        default: return nil
        }
    }

    /// gn and gp, and h and l in the column's tab list: the space beside,
    /// as Next and Previous Space go (stopping at the ends, sliding in).
    /// The tab list, if it has the keys, keeps them: lit on the tab in
    /// front of the space once it has landed (relight), or, a space of
    /// another profile's in one window, in that profile's window.
    private func stepSpace(_ step: Int, in browser: Browser) {
        guard browser.prefs.usesSpaces else { return }
        let listing = tabCursor.id != nil, peeked = peekedForTabs
        browser.stepSpace(step)
        guard listing, let head = OneWindow.head(of: browser), head !== browser else { return }
        leaveTabs()
        head.vim.enterTabs(in: head)
        // Brought out already, as this one was (Browsers.bring): in after.
        if peeked, head.vim.tabCursor.id != nil { head.vim.peekedForTabs = true }
    }

    /// The tab list on a space come in (h, l, gn, gp, ⌃2 while it has the
    /// keys): its tab in front lit, as gs lights it, since the one lit was
    /// the space's gone. While one slides in, its rows are drawn for a
    /// look only and its tabs aren't the window's yet: not until it lands.
    private func relight() {
        guard let browser, let id = tabCursor.id, browser.spaceComing == nil else { return }
        let order = VimKeys.tabOrder(browser)
        guard !order.contains(where: { $0.id == id }) else { return }
        let here = browser.activeSplit?.left ?? browser.activeID
        tabCursor.id = order.first { $0.id == here }?.id ?? order.first?.id
        if tabCursor.id == nil { leaveTabs() }
    }

    /// A command while the tab list has the keys: j and k walk it, gg and
    /// G go to its ends, x closes the tab lit, yy copies its address. False
    /// for any other, which leaves the list and runs as ever.
    private func walkTabs(_ command: VimCommand, in browser: Browser) -> Bool {
        if let step = spaceStep(command, in: browser) {
            stepSpace(step, in: browser)
            return true
        }
        guard VimKeys.tabListCommands.contains(command) else { return false }
        // A space sliding in: the tabs lit are the space's going.
        if browser.spaceComing != nil { return true }
        relight()
        let order = VimKeys.tabOrder(browser).map(\.id)
        guard !order.isEmpty else { return false }
        let here = tabCursor.id.flatMap(order.firstIndex(of:))
        func go(_ step: Int) {
            guard let here else { tabCursor.id = step > 0 ? order.first : order.last; return }
            tabCursor.id = order[min(max(here + step, 0), order.count - 1)]
        }
        switch command {
        case .scrollDown, .scrollRight: go(1)
        case .scrollUp, .scrollLeft: go(-1)
        case .scrollPageDown: go(5)
        case .scrollPageUp: go(-5)
        case .scrollToTop: tabCursor.id = order.first
        case .scrollToBottom: tabCursor.id = order.last
        case .focusTabList: break
        case .togglePinTab:
            guard let id = tabCursor.id, let tab = browser.tabs.first(where: { $0.id == id }) else { return false }
            if tab.pin != nil { browser.unpin(tab) } else { browser.pin(tab) }
        case .removeTab, .removeRow:
            guard let here, let tab = browser.tabs.first(where: { $0.id == order[here] }) else { return false }
            // The next one down is lit, or the one above at the end.
            let next = order.indices.contains(here + 1) ? order[here + 1] : here > 0 ? order[here - 1] : nil
            if tab.pin != nil { browser.close(tab) } else { browser.closeTab(tab) }
            let left = Set(VimKeys.tabOrder(browser).map(\.id))
            if left.contains(order[here]) { break }
            tabCursor.id = next.flatMap { left.contains($0) ? $0 : nil } ?? VimKeys.tabOrder(browser).first?.id
            if tabCursor.id == nil { leaveTabs() }
        case .copyCurrentUrl:
            guard let id = tabCursor.id, let tab = browser.tabs.first(where: { $0.id == id }),
                  let url = tab.pageAddress else { return false }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.absoluteString, forType: .string)
            browser.announce("Address copied")
        default: return false
        }
        return true
    }

    /// The keys that scroll a page walk a list's rows instead, and h and l
    /// go from section to section. With no rows (a section drawn its own
    /// way), j and k scroll it as any other.
    private func walk(_ list: VimList, _ command: VimCommand) -> Bool {
        let rows = !list.rows().isEmpty
        switch command {
        case .scrollDown where rows: list.move(1)
        case .scrollUp where rows: list.move(-1)
        case .scrollPageDown where rows: list.move(5)
        case .scrollPageUp where rows: list.move(-5)
        case .scrollToTop where rows: list.toEnd(false)
        case .scrollToBottom where rows: list.toEnd(true)
        case .scrollLeft: list.section(-1)
        case .scrollRight: list.section(1)
        case .enterFindMode:
            guard let find = list.find else { return false }
            find()
        case .openFieldNewTab:
            guard let id = list.picked, let open = list.openInNewTab else { return false }
            open(id)
        case .copyCurrentUrl:
            guard let id = list.picked, let url = list.address(id) else { return false }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.absoluteString, forType: .string)
            browser?.announce("Address copied")
        case .removeRow:
            if let id = list.picked { list.remove?(id) }
        default: return false
        }
        return true
    }

    // MARK: hints

    /// The letters hints are made of (Settings › Vim keys), as typed there
    /// if they make sense: two or more, none twice; else Vimium's.
    static func alphabet(_ typed: String) -> String {
        var seen = Set<Character>()
        let letters = typed.lowercased().filter { ($0.isLetter || $0.isNumber) && seen.insert($0).inserted }
        return letters.count >= 2 ? letters : Preferences.vimHintDefault
    }

    /// Vimium's hints for so many links: as short as they can be, none the
    /// start of another, the first letters of the alphabet the most used.
    static func labels(_ count: Int, alphabet: String) -> [String] {
        let letters = Array(alphabet)
        guard count > 0, letters.count >= 2 else { return [] }
        var hints = [""]
        var offset = 0
        while hints.count - offset < count || hints.count == 1 {
            let hint = hints[offset]
            offset += 1
            for letter in letters { hints.append(String(letter) + hint) }
        }
        return hints[offset..<(offset + count)].sorted().map { String($0.reversed()) }
    }

    private func showHints(in browser: Browser, newTab: Bool) {
        guard let page = VimPage.page(browser) else { return }
        let alphabet = VimKeys.alphabet(browser.prefs.vimHintCharacters)
        let hints = Hinting(tab: browser.activeID, page: page, newTab: newTab, alphabet: alphabet)
        hinting = hints
        page.callInSearch(VimPage.collectHints, arguments: [:]) { [weak self, weak page] count in
            guard let self, let page, self.hinting?.id == hints.id else { return }
            let labels = VimKeys.labels((count as? Int) ?? 0, alphabet: alphabet)
            guard !labels.isEmpty else {
                self.hinting = nil
                return
            }
            // Letters typed before the labels were known: as many of them
            // as a hint goes on with.
            self.hinting?.labels = labels
            while let typed = self.hinting?.typed, !typed.isEmpty, self.hinting?.goesOn(typed) == false {
                self.hinting?.typed.removeLast()
            }
            page.callInSearch(VimPage.drawHints, arguments: ["labels": labels]) { [weak self] drawn in
                guard let self, self.hinting?.id == hints.id else { return }
                guard drawn as? Bool == true else {
                    self.hinting = nil
                    return
                }
                self.hinting?.shown = true
                // Letters typed while they were being drawn.
                if let typed = self.hinting?.typed, !typed.isEmpty { self.filter(typed, in: browser) }
            }
        }
    }

    /// A key while hints are up. Nil when hints are over and the key is
    /// to be read as any other.
    private func hint(_ event: NSEvent, name: String?, _ hints: Hinting, in browser: Browser) -> Bool? {
        guard hints.page != nil, hints.tab == browser.activeID else {
            endHints()
            return nil
        }
        if event.modifierFlags.contains(.command) {
            endHints()
            return false
        }
        if name == "<esc>" {
            endHints()
            return true
        }
        if event.keyCode == 51 {  // ⌫: the last letter taken back
            guard !hints.typed.isEmpty else { return true }
            hinting?.typed.removeLast()
            if hints.shown { filter(hinting?.typed ?? "", in: browser) }
            return true
        }
        guard let letter = name?.lowercased(), letter.count == 1, hints.alphabet.contains(letter) else {
            return true  // anything else does nothing while they are up
        }
        // A letter no hint goes on with: not taken.
        let typed = hints.typed + letter
        guard hints.goesOn(typed) else { return true }
        hinting?.typed = typed
        if hints.shown { filter(typed, in: browser) }
        return true
    }

    private func filter(_ typed: String, in browser: Browser) {
        guard let page = hinting?.page else { return }
        page.callInSearch(VimPage.filterHints, arguments: ["typed": typed]) { [weak self, weak page] answer in
            guard let self, let page, let hints = self.hinting, hints.page === page else { return }
            let answer = answer as? [String: Any] ?? [:]
            switch answer["state"] as? String {
            case "hit":
                self.hinting = nil
                self.follow(answer, on: page, newTab: hints.newTab, in: browser)
            case "none", "more":
                // Letters no hint goes on with are turned away before they
                // are asked about (Hinting.goesOn).
                break
            default:
                // Scrolled or gone with the page: nothing to pick from.
                self.hinting = nil
            }
        }
    }

    /// The hint picked: a click where it is, as the hand's would be; with
    /// F, its link in a tab behind this one, or a ⌘-click if it has none.
    private func follow(_ hit: [String: Any], on page: PageView, newTab: Bool, in browser: Browser) {
        guard let x = hit["x"] as? Double, let y = hit["y"] as? Double else { return }
        if newTab, let href = hit["href"] as? String, let url = URL(string: href),
           ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            let source = browser.tabs.first { $0.built === page }
            browser.open(url, foreground: false, from: source)
            return
        }
        PageHands.click(page, at: [x, y], held: newTab ? .command : [])
    }

    private func endHints() {
        guard let hints = hinting else { return }
        hinting = nil
        hints.page?.evaluateInSearch(VimPage.removeHints)
    }
}

// MARK: - the page

/// What Vim does to a page, one call at a time, in Search's own world.
@MainActor
enum VimPage {
    /// One press of j, in points: Vimium's.
    static let step: Double = 60

    enum Scroll {
        case by(dx: Double, dy: Double)
        /// Half of what shows, down (1) or up (-1).
        case half(Double)
        case top, bottom
    }

    /// The page the keys act on: a peek in front, as ⌘R reloads it, or the
    /// tab's (in Split View, the pane that has the keys).
    static func page(_ browser: Browser) -> PageView? {
        if browser.peekInFront, let peek = browser.peekTab?.built { return peek }
        return browser.active?.built
    }

    static func scroll(_ browser: Browser, _ scroll: Scroll, smooth: Bool) {
        guard let page = page(browser) else {
            scrollNatively(browser, scroll)
            return
        }
        var arguments: [String: Any] = ["dx": 0, "dy": 0, "half": 0, "to": "", "smooth": smooth]
        switch scroll {
        case .by(let dx, let dy): arguments["dx"] = dx; arguments["dy"] = dy
        case .half(let sign): arguments["half"] = sign
        case .top: arguments["to"] = "top"
        case .bottom: arguments["to"] = "bottom"
        }
        page.callInSearch(scrollBody, arguments: arguments)
    }

    /// The thing to scroll is the one Vimium would pick: what holds the
    /// focus, if it scrolls; else the page, if it scrolls; else whatever
    /// scrolls under the middle of the window, as in a web app whose page
    /// stands still and whose panes scroll (Gmail, Slack).
    static let scrollBody = #"""
    const vertical = dy !== 0 || half !== 0 || to !== '';
    const root = document.scrollingElement || document.documentElement;
    if (!root) return;
    const scrolls = (el) => {
      if (!el || el.nodeType !== 1) return false;
      if (el === root) return vertical ? root.scrollHeight > innerHeight + 1 : root.scrollWidth > innerWidth + 1;
      const style = getComputedStyle(el);
      const overflow = vertical ? style.overflowY : style.overflowX;
      if (!/(auto|scroll|overlay)/.test(overflow)) return false;
      return vertical ? el.scrollHeight > el.clientHeight + 1 : el.scrollWidth > el.clientWidth + 1;
    };
    const up = (el) => {
      while (el) {
        if (el === document.body || el === root) return null;
        if (scrolls(el)) return el;
        el = el.parentElement || (el.getRootNode && el.getRootNode().host) || null;
      }
      return null;
    };
    const focused = document.activeElement && document.activeElement !== document.body ? document.activeElement : null;
    const target = up(focused) || (scrolls(root) ? root : null)
      || up(document.elementFromPoint(innerWidth / 2, innerHeight / 2)) || root;
    const behavior = smooth ? 'smooth' : 'instant';
    const height = target === root ? innerHeight : target.clientHeight;
    const scroller = target === root ? window : target;
    if (to === 'top') scroller.scrollTo({ top: 0, behavior });
    else if (to === 'bottom') scroller.scrollTo({ top: target.scrollHeight, behavior });
    else scroller.scrollBy({ left: dx, top: half !== 0 ? half * height / 2 : dy, behavior });
    """#

    /// Everything on the page a hint can go on, in sight and not under
    /// something else, in the page, its open shadow roots and its frames of
    /// the same site; kept in Search's world for drawHints. Answers how many.
    static let collectHints = #"""
    const old = globalThis.__vimHints;
    if (old) { old.end(); }
    const SEL = 'a[href],area[href],button:not([disabled]),input:not([type=hidden]):not([disabled]),' +
      'select:not([disabled]),textarea:not([disabled]),summary,[contenteditable]:not([contenteditable=false]),' +
      '[role=button],[role=link],[role=checkbox],[role=radio],[role=switch],[role=tab],[role=menuitem],' +
      '[role=menuitemcheckbox],[role=menuitemradio],[role=option],[role=treeitem],[role=combobox],' +
      '[onclick],[tabindex]:not([tabindex="-1"]),label[for]';
    const W = innerWidth, H = innerHeight;
    const found = [];
    const seen = new Set();
    const shown = (el) => {
      if (el.checkVisibility && !el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) return false;
      return !el.closest('[aria-hidden=true],[inert]');
    };
    // The first box of it in sight (a link that wraps has several), and a
    // point in it nothing else covers.
    const spot = (el, dx, dy, root) => {
      for (const r of el.getClientRects()) {
        const left = Math.max(r.left + dx, 0), top = Math.max(r.top + dy, 0);
        const right = Math.min(r.right + dx, W), bottom = Math.min(r.bottom + dy, H);
        if (right - left < 3 || bottom - top < 3) continue;
        const points = [[(left + right) / 2, (top + bottom) / 2], [left + 2, top + 2], [right - 2, bottom - 2]];
        for (const [x, y] of points) {
          const hit = (root.elementFromPoint ? root : document).elementFromPoint(x - dx, y - dy);
          if (!hit || hit === el || el.contains(hit) || hit.contains(el) && hit.tagName !== 'BODY' && hit.tagName !== 'HTML') {
            return { left, top, x, y };
          }
        }
      }
      return null;
    };
    const walk = (root, dx, dy) => {
      for (const el of root.querySelectorAll(SEL)) {
        if (seen.has(el)) continue;
        seen.add(el);
        // A button inside a link (or a link's own icon) is the link's.
        const outer = el.parentElement && el.parentElement.closest('a[href],button');
        if (outer && seen.has(outer)) continue;
        if (!shown(el)) continue;
        const at = spot(el, dx, dy, root);
        if (!at) continue;
        const href = el.href && typeof el.href === 'string' ? el.href : (el.href && el.href.baseVal) || null;
        found.push({ el, href, ...at });
      }
      for (const host of root.querySelectorAll('*')) {
        if (host.shadowRoot) walk(host.shadowRoot, dx, dy);
      }
      for (const frame of root.querySelectorAll('iframe,frame')) {
        let inner = null;
        try { inner = frame.contentDocument; } catch (e) { inner = null; }
        if (!inner || !inner.documentElement) continue;
        const r = frame.getBoundingClientRect();
        if (r.bottom + dy < 0 || r.top + dy > H || r.right + dx < 0 || r.left + dx > W) continue;
        walk(inner, dx + r.left + frame.clientLeft, dy + r.top + frame.clientTop);
      }
    };
    walk(document, 0, 0);
    const state = { items: found.map((f) => ({ ...f })), host: null };
    // Where everything a hinted thing is inside stood when the hints were
    // collected: each box up to the page, through shadow roots, slots and
    // same-site frames, and each frame's page. Every one, scrollable now or
    // not, as a box can grow and scroll later; one that never scrolls never
    // moves. A scroll is heard where it happens: in the page, in a frame's
    // page or in a shadow root, which a box's scroll doesn't leave.
    const scrollers = new Map();
    const roots = new Set([document]);
    const at = (t) => t.nodeType === 9
      ? [t.defaultView ? t.defaultView.scrollX : 0, t.defaultView ? t.defaultView.scrollY : 0]
      : [t.scrollLeft, t.scrollTop];
    const looked = new Set();
    for (const item of state.items) {
      for (let el = item.el; el && !looked.has(el);) {
        looked.add(el);
        const next = el.assignedSlot || el.parentNode;
        if (!next) break;
        if (next.nodeType === 11) {  // a shadow root: on to its host, which can scroll too
          roots.add(next);
          el = next.host;
          if (el) scrollers.set(el, at(el));
        } else if (next.nodeType === 9) {  // a page: on to its frame, if any
          scrollers.set(next, at(next));
          roots.add(next);
          el = next.defaultView && next.defaultView.frameElement;
        } else {
          scrollers.set(next, at(next));
          el = next;
        }
      }
    }
    scrollers.set(document, at(document));
    const size = [innerWidth, innerHeight];
    // A page's own scroll comes from its document, its root element or its
    // scrolling element: all the page.
    const where = (t) => {
      if (!t) return null;
      if (t.nodeType === 9) return t;
      const doc = t.ownerDocument;
      return doc && (t === doc.documentElement || t === doc.scrollingElement) ? doc : t;
    };
    // Whether anything under a hint has moved, or the window changed size.
    state.moved = () => {
      if (innerWidth !== size[0] || innerHeight !== size[1]) return true;
      for (const [t, was] of scrollers) {
        const now = at(t);
        if (now[0] !== was[0] || now[1] !== was[1]) return true;
      }
      return false;
    };
    // Only a scroll that moved something a hint is on takes them away: a
    // carousel, a ticker or an animation scrolling a box of its own beside
    // them (github.com's front page) leaves them be.
    state.scrolled = (e) => {
      const target = where(e.target);
      const was = scrollers.get(target);
      if (!was) return;
      const now = at(target);
      if (now[0] === was[0] && now[1] === was[1]) return;
      state.lost();
    };
    // The window's own size, not a video's (a <video> sends resize too,
    // and the capture hears it).
    state.resized = (e) => {
      if (e.target !== window) return;
      if (innerWidth === size[0] && innerHeight === size[1]) return;
      state.lost();
    };
    state.listen = () => {
      for (const root of roots) root.addEventListener('scroll', state.scrolled, true);
      addEventListener('resize', state.resized, true);
      addEventListener('pagehide', state.lost, true);
    };
    // Still on the page: in the document, and each frame it is in still in
    // its own (a removed frame's page keeps its nodes "connected").
    state.live = (el) => {
      if (!el.isConnected) return false;
      for (let doc = el.ownerDocument; doc && doc !== document;) {
        const frame = doc.defaultView && doc.defaultView.frameElement;
        if (!frame || !frame.isConnected) return false;
        doc = frame.ownerDocument;
      }
      return true;
    };
    state.end = () => {
      if (globalThis.__vimHints === state) globalThis.__vimHints = null;
      if (state.kept) state.kept.disconnect();
      if (state.host) state.host.remove();
      for (const root of roots) root.removeEventListener('scroll', state.scrolled, true);
      removeEventListener('resize', state.resized, true);
      removeEventListener('pagehide', state.lost, true);
    };
    // Taken away by the page, not by a key: Search is told, so the keys
    // stop being the hints'.
    state.lost = () => {
      if (globalThis.__vimHints !== state) return;
      state.end();
      try { webkit.messageHandlers.officeScroll.postMessage({ vimHints: 'gone' }); } catch (e) {}
    };
    globalThis.__vimHints = state;
    return found.length;
    """#

    /// The hints drawn over what they go on, in a closed root of their own
    /// the page can't style or see into. Scrolling takes them away, as the
    /// things under them have moved. False when they can't be drawn: a
    /// page of XML or SVG has no HTML to put them in.
    static let drawHints = #"""
    const state = globalThis.__vimHints;
    if (!state) return false;
    // Already drawn (f again before the first answer came back).
    if (state.host) return true;
    // Moved between being collected and drawn: the places are old.
    if (state.moved()) {
      state.end();
      return false;
    }
    const XHTML = 'http://www.w3.org/1999/xhtml';
    const make = (name) => document.createElementNS(XHTML, name);
    const root = document.body || document.documentElement;
    if (!root || root.namespaceURI !== XHTML) {
      state.end();
      return false;
    }
    const host = make('search-vim-hints');
    host.style.cssText = 'all:initial;position:fixed;inset:0;z-index:2147483647;pointer-events:none;';
    let shadow;
    try { shadow = host.attachShadow({ mode: 'closed' }); } catch (e) {
      state.end();
      return false;
    }
    const style = make('style');
    style.textContent = `
      .h { position: fixed; padding: 1px 4px; border-radius: 4px; font: 700 11px/14px ui-monospace, Menlo, monospace;
           letter-spacing: .02em; text-transform: uppercase; color: #2b2200; background: #ffd84d;
           border: 1px solid #c9a400; box-shadow: 0 1px 3px rgba(0,0,0,.3); white-space: nowrap; }
      .h b { font-weight: 700; color: #9a8100; }
      .h.gone { display: none; }`;
    shadow.appendChild(style);
    state.items.forEach((item, i) => {
      const node = make('div');
      node.className = 'h';
      node.style.left = Math.max(0, Math.min(item.left, innerWidth - 24)) + 'px';
      node.style.top = Math.max(0, Math.min(item.top, innerHeight - 16)) + 'px';
      node.textContent = labels[i];
      item.label = labels[i];
      item.node = node;
      shadow.appendChild(node);
    });
    const parent = document.documentElement || document.body;
    parent.appendChild(host);
    state.host = host;
    // A page putting its own markup back in <html> (hydrating) can take
    // the hints out with it: they go back in, a few times at most, so a
    // page that keeps taking them out isn't fought forever. Once what they
    // go on is gone, or <html> itself, they are over.
    let back = 0;
    state.kept = new MutationObserver(() => {
      if (globalThis.__vimHints !== state || host.isConnected) return;
      if (!parent.isConnected || back++ >= 3 || state.items.some((item) => !state.live(item.el))) {
        state.lost();
        return;
      }
      parent.appendChild(host);
    });
    state.kept.observe(parent, { childList: true });
    state.kept.observe(document, { childList: true });
    state.listen();
    return true;
    """#

    /// The hints that still go on with what is typed. "hit" with where to
    /// click when one is left; "none" when no hint goes on with it.
    static let filterHints = #"""
    const state = globalThis.__vimHints;
    if (!state || !state.host) return { state: 'gone' };
    const left = state.items.filter((item) => item.label.startsWith(typed));
    if (left.length === 0) return { state: 'none' };
    const hit = left.length === 1 && left[0].label === typed ? left[0] : null;
    if (hit) {
      state.end();
      return { state: 'hit', x: hit.x, y: hit.y, href: hit.href };
    }
    for (const item of state.items) {
      const on = item.label.startsWith(typed);
      item.node.classList.toggle('gone', !on);
      if (on) {
        item.node.textContent = '';
        const done = document.createElementNS('http://www.w3.org/1999/xhtml', 'b');
        done.textContent = typed;
        item.node.append(done, item.label.slice(typed.length));
      }
    }
    return { state: 'more' };
    """#

    static let removeHints = "globalThis.__vimHints && globalThis.__vimHints.end(); void 0"

    /// gi: the first field in sight to type in, the caret at its end.
    static let focusInput = #"""
    (function () {
      const fields = document.querySelectorAll('input:not([type=hidden]):not([disabled]):not([readonly]),' +
        'textarea:not([disabled]):not([readonly]),[contenteditable]:not([contenteditable=false])');
      const text = /^(text|search|email|url|tel|password|number|)$/i;
      for (const el of fields) {
        if (el.tagName === 'INPUT' && !text.test(el.getAttribute('type') || '')) continue;
        const r = el.getBoundingClientRect();
        if (r.width < 2 || r.height < 2 || r.bottom < 0 || r.top > innerHeight) continue;
        if (el.checkVisibility && !el.checkVisibility({ checkVisibilityCSS: true })) continue;
        el.focus();
        if (typeof el.setSelectionRange === 'function' && typeof el.value === 'string') {
          try { el.setSelectionRange(el.value.length, el.value.length); } catch (e) {}
        }
        return true;
      }
      return false;
    })()
    """#

    /// Escape in a box on the page: the box, or the one inside a frame of
    /// the same site, lets the caret go.
    static let blur = #"""
    (function () {
      let el = document.activeElement;
      while (el && el.tagName === 'IFRAME') {
        try { el = el.contentDocument && el.contentDocument.activeElement; } catch (e) { break; }
      }
      if (el && el.blur) el.blur();
      if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
    })(); void 0
    """#

    /// A tab with no web page (Settings, History and the rest): the
    /// scroll view under the middle of the page scrolls instead.
    private static func scrollNatively(_ browser: Browser, _ scroll: Scroll) {
        guard let window = browser.window, let content = window.contentView else { return }
        let middle = NSPoint(x: content.bounds.midX, y: content.bounds.midY)
        guard let hit = content.hitTest(middle) else { return }
        var view: NSView? = hit
        var found: NSScrollView?
        while let current = view {
            if let scroller = current as? NSScrollView ?? current.enclosingScrollView,
               let document = scroller.documentView, document.frame.height > scroller.contentSize.height + 1 {
                found = scroller
                break
            }
            view = current.superview
        }
        guard let scroller = found, let document = scroller.documentView else { return }
        let clip = scroller.contentView
        let visible = clip.bounds.height
        let top: CGFloat = document.isFlipped ? 0 : max(0, document.frame.height - visible)
        let bottom: CGFloat = document.isFlipped ? max(0, document.frame.height - visible) : 0
        let down: CGFloat = document.isFlipped ? 1 : -1
        var origin = clip.bounds.origin
        switch scroll {
        case .by(let dx, let dy): origin.x += dx; origin.y += dy * down
        case .half(let sign): origin.y += sign * visible / 2 * down
        case .top: origin.y = top
        case .bottom: origin.y = bottom
        }
        origin.y = min(max(origin.y, min(top, bottom)), max(top, bottom))
        origin.x = max(0, min(origin.x, max(0, document.frame.width - clip.bounds.width)))
        clip.scroll(to: origin)
        scroller.reflectScrolledClipView(clip)
    }
}

// MARK: - what shows

/// The mode in the page's corner while it isn't the usual one, and the
/// list of keys (?) over the page.
struct VimLayer: View {
    @ObservedObject var vim: VimKeys
    /// The tab in front, so the badge follows a tab change (i is per tab).
    let activeID: Tab.ID?
    @ObservedObject private var tabs: VimTabCursor
    /// For Settings › Hide the page behind the field, changed while a
    /// leader's panel is up.
    @ObservedObject private var prefs = Shared.prefs

    init(vim: VimKeys, activeID: Tab.ID?) {
        self.vim = vim
        self.activeID = activeID
        tabs = vim.tabCursor
    }

    /// Settings › Hide the page behind the field, for the leader's panels.
    private var hidesPage: Bool { prefs.fieldHidesPage }

    var body: some View {
        ZStack {
            // The page out of the way while a leader's panel is up, as under
            // ⌘K's field (Omnibox.swift). One cover for both panels, so going
            // from what can follow to the tabs or the spaces doesn't take it
            // away and bring it back. A click on it puts the panel away, as
            // a click on ⌘K's does, rather than landing on a page the cover
            // hides.
            if covering {
                Rectangle()
                    .fill(Palette.ground.opacity(hidesPage ? 1 : 0.74))
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { vim.putAwayLeader() }
                    .transition(.opacity)
            }
            if let menu = vim.menu {
                VimMenuPanel(menu: menu)
                    .transition(.opacity)
            } else if vim.showsNext, !vim.pending.isEmpty {
                VimNextPanel(typed: vim.pending, map: vim.map)
                    .transition(.opacity)
            }
            // Above the cover: Settings › Vim keys › Show can bring it up
            // while a leader's panel is.
            if vim.helping {
                VimHelp(vim: vim, map: vim.map, insert: vim.insertMap) { vim.helping = false }
                    .transition(.opacity)
            }
            if let words = badge {
                Text(words)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.separator, lineWidth: 0.5))
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(Motion.quick, value: badge)
        .animation(Motion.quick, value: vim.helping)
        .animation(Motion.quick, value: vim.menu == nil)
        .animation(Motion.quick, value: vim.showsNext)
        .animation(Motion.quick, value: covering)
    }

    /// A leader's panel is up: a menu, or what can follow the keys typed.
    private var covering: Bool {
        vim.menu != nil || (vim.showsNext && !vim.pending.isEmpty)
    }

    private var badge: String? {
        if let hints = vim.hinting { return hints.typed.isEmpty ? "-- HINT --" : "-- HINT -- \(hints.typed.uppercased())" }
        if vim.insertTab != nil, vim.insertTab == activeID { return "-- INSERT --" }
        if !vim.pending.isEmpty { return VimKeys.shown(vim.pending) }
        if tabs.id != nil { return "-- TABS --" }
        return nil
    }
}

/// Every key, by what it is for (?), and every command keys can be mapped
/// to, found by typing: what each is called in a line of the mappings,
/// what it does and its keys. Tab goes between the two, Return runs the
/// command picked, Escape puts it away.
struct VimHelp: View {
    @ObservedObject var vim: VimKeys
    let map: [String: VimAction]
    /// A field's keys (imap): a group of their own, while there are any.
    var insert: [String: VimAction] = [:]
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            finder
            if vim.helpCommands {
                commands
            } else {
                keys
            }
        }
        .padding(20)
        .frame(maxWidth: vim.helpCommands ? 640 : nil)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Vim keys").font(.headline).padding(.trailing, 6)
            choice("Keys", on: !vim.helpCommands) { vim.helpCommands = false }
            choice("Commands", on: vim.helpCommands) { vim.helpCommands = true }
            Spacer(minLength: 16)
            Text("Tab to switch · Esc to close").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func choice(_ title: String, on: Bool, _ pick: @escaping () -> Void) -> some View {
        Text(title)
            .font(.system(size: 12, weight: on ? .semibold : .regular))
            .foregroundStyle(on ? Palette.ink : Palette.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background {
                if on { Capsule().fill(Palette.wash) }
            }
            .contentShape(Capsule())
            .onTapGesture {
                pick()
                vim.helpPicked = 0
            }
    }

    /// What is typed, as a field would show it: the keys are Vim's own,
    /// read in VimKeys.helpKey, so there is no field to give the caret to.
    private var finder: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.secondary)
            if vim.helpQuery.isEmpty {
                Text("Type to find a command").font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                Text(vim.helpQuery.replacingOccurrences(of: " ", with: "␣"))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Palette.ink)
                Rectangle().fill(Color.accentColor).frame(width: 1.5, height: 14)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Palette.wash, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    // MARK: the keys

    private var keys: some View {
        // Groups with a key in them (unmapAll can leave none), side by
        // side while the window has room, else in rows of fewer.
        // Keys mapped to lines go with Other, rather than a group of their
        // own that would be a row of the grid more, past the window's foot.
        let groups = (VimCommand.Group.allCases.map { ($0.rawValue, rows($0) + ($0 == .other ? lines : [])) }
            + [("In a field", fieldRows)])
            .filter { !$0.1.isEmpty }
        return VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                ForEach([groups.count, 3, 2, 1].filter { $0 <= groups.count && $0 > 0 }, id: \.self) { across in
                    Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 16) {
                        ForEach(Array(stride(from: 0, to: groups.count, by: across)), id: \.self) { start in
                            GridRow(alignment: .top) {
                                ForEach(groups[start..<min(start + across, groups.count)], id: \.0) { entry in
                                    column(entry.0, entry.1)
                                }
                            }
                        }
                    }
                }
            }
            if groups.isEmpty {
                Text("No keys are mapped").font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }

    private struct KeyRow { let keys: String; let title: String }

    private func column(_ title: String, _ rows: [KeyRow]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(rows, id: \.keys) { row in
                HStack(spacing: 10) {
                    Text(row.keys)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .frame(minWidth: 44, alignment: .leading)
                    Text(row.title).font(.system(size: 12)).fixedSize()
                }
            }
        }
    }

    /// A command's keys together (K, gt), in the order Vimium lists them.
    private func rows(_ group: VimCommand.Group) -> [KeyRow] {
        VimCommand.allCases.filter { $0.group == group }.compactMap { command in
            let keys = map.filter { $0.value == .command(command) }.keys.sorted { ($0.count, $0) < ($1.count, $1) }
            return keys.isEmpty ? nil : KeyRow(keys: keys.map(VimKeys.shown).joined(separator: " "), title: command.title)
        }
    }

    /// Keys mapped to a line of the command line's (map ␣, settings).
    private var lines: [KeyRow] {
        map.compactMap { keys, action -> KeyRow? in
            guard case .line = action else { return nil }
            return KeyRow(keys: VimKeys.shown(keys), title: action.title)
        }
        .sorted { ($0.keys.count, $0.keys) < ($1.keys.count, $1.keys) }
    }

    /// Keys typed in a field (imap jj <esc>), and what they press.
    private var fieldRows: [KeyRow] {
        insert.map { KeyRow(keys: VimKeys.shown($0.key), title: $0.value.title) }
            .sorted { ($0.keys.count, $0.keys) < ($1.keys.count, $1.keys) }
    }

    // MARK: the commands

    /// A command keys can be mapped to: its name as a line of the mappings
    /// writes it, what it does, its keys now.
    struct Row: Equatable, Identifiable {
        let name: String
        let title: String
        let keys: String?
        let symbol: String
        var id: String { name }

        /// Vim keys' commands, the command line's own, the menus'.
        var section: String {
            switch symbol {
            case "keyboard": "Vim keys"
            case "menubar.rectangle": "Menus"
            default: "Command line"
            }
        }
    }

    /// Every command for what is typed, best first: the one the keys typed
    /// run (gt), then by name and the words of what it does
    /// (VimCommandLine.ranked). All of them, Vim keys' first, for nothing.
    @MainActor static func commandRows(_ query: String, map: [String: VimAction]) -> [Row] {
        let shown = VimKeysShown(map)
        var rows = VimCommandLine.ranked(query, among: VimMapLine.targets).map { command in
            Row(name: command.name, title: command.title, keys: shown.of(command), symbol: VimMapLine.symbol(of: command))
        }
        let keys = VimMappings.normal(query.replacingOccurrences(of: " ", with: "<space>"))
        if !query.isEmpty, let action = map[keys] {
            let name: String? = switch action {
            case .command(let command): command.rawValue
            case .line(let text, _): VimCommandLine.known(VimCommandLine.read(text).name)?.name
            case .keys: nil
            }
            let target = name.flatMap { name in VimMapLine.targets.first { $0.name == name } }
            if let target {
                rows.removeAll { $0.name == target.name }
                rows.insert(Row(name: target.name, title: target.title, keys: VimKeys.shown(keys),
                                symbol: VimMapLine.symbol(of: target)), at: 0)
            }
        }
        return rows
    }

    private var commands: some View {
        let rows = VimHelp.commandRows(vim.helpQuery, map: map)
        let picked = rows.indices.contains(vim.helpPicked) ? rows[vim.helpPicked].id : nil
        return VStack(alignment: .leading, spacing: 8) {
            if rows.isEmpty {
                Text("No command matches \(vim.helpQuery)").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            // The sections' names while nothing is typed;
                            // what is found is in one list, best first.
                            if vim.helpQuery.isEmpty, index == 0 || rows[index - 1].section != row.section {
                                Text(row.section)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, index == 0 ? 0 : 10)
                                    .padding(.bottom, 3)
                            }
                            line(row, picked: row.id == picked)
                                .id(row.id)
                                .contentShape(Rectangle())
                                .onTapGesture { vim.run(row) }
                        }
                    }
                }
                .frame(maxHeight: 380)
                .onChange(of: picked) { _, now in
                    if let now { reader.scrollTo(now) }
                }
            }
            Text("Return runs it. Map keys to it by its name: map <keys> \(picked ?? "name"), in Settings › Vim keys or with :map")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func line(_ row: Row, picked: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: row.symbol)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(row.name)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .frame(width: 250, alignment: .leading)
            Text(row.title)
                .font(.system(size: 12))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let keys = row.keys {
                Text(keys)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background {
            if picked {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.wash)
            }
        }
    }
}

/// Settings › Vim keys › Hint letters: a short box, monospaced, which goes
/// back to Vimium's letters when emptied. Return on its row puts the caret
/// in it, and Escape lets it go, the keys Vim's again, as the mappings'.
struct VimHintField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, prompt: Text(Preferences.vimHintDefault))
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(Palette.ink)
            .focused($focused)
            .onExitCommand { focused = false }
            .frame(width: 150)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Palette.wash, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .onSubmit { if text.isEmpty { text = Preferences.vimHintDefault } }
            .onVimPress { focused = true }
    }
}

// MARK: - lists of Search's own

/// The rows of one of Search's own pages (Settings), for Vim's keys to walk:
/// j and k go from row to row, h and l from section to section, Return and
/// Space press the row's control, Escape lets go of the row. / is the
/// page's own find (Browser.openFind), as ⌘F.
/// The page says what its rows are now; the keys say which is picked.
@MainActor
final class VimList: ObservableObject {
    /// The tab the page is drawn in: only the tab in front has the keys.
    var tab: Tab.ID?
    /// The row picked, by its id, lit and kept in sight by the page.
    @Published var selected: String?
    /// Bumped by Return and Space: the picked row's control acts.
    @Published private(set) var presses = 0
    /// The row the last press was on, and which press it was. A row is
    /// told of a press only if it was its own, so a row that hasn't been
    /// drawn picked yet (a window not on screen draws late) still takes
    /// it, and a row picked after it doesn't.
    private var pressed: (row: String, count: Int)?
    /// Which press a control has already acted on, so one press is one
    /// control's, never every control of the row's.
    let claim = VimPress.Claim()

    /// The rows the page draws now, in their order.
    var rows: () -> [String] = { [] }
    /// h and l: the section before or after.
    var section: (Int) -> Void = { _ in }
    /// Return on a row with no control of the usual kinds (a fold, a page
    /// to open): true when the page did it itself.
    var activate: (String) -> Bool = { _ in false }
    /// / : the page's own field, where it has one; else Browser.openFind.
    var find: (() -> Void)?
    /// O: the row's page in a new tab in front.
    var openInNewTab: ((String) -> Void)?
    /// yy: the row's address.
    var address: (String) -> URL? = { _ in nil }
    /// dd: the row out of the list, as its own Remove does.
    var remove: ((String) -> Void)?

    /// The row picked, while it is still drawn.
    var picked: String? {
        guard let selected, rows().contains(selected) else { return nil }
        return selected
    }

    /// Down or up so many rows. From none picked, j takes the first, k the
    /// last; a picked row gone from the page counts as none.
    func move(_ step: Int) {
        let rows = rows()
        guard !rows.isEmpty else { return }
        guard let here = selected.flatMap(rows.firstIndex(of:)) else {
            selected = step > 0 ? rows.first : rows.last
            return
        }
        selected = rows[min(max(here + step, 0), rows.count - 1)]
    }

    func toEnd(_ last: Bool) {
        let rows = rows()
        selected = last ? rows.last : rows.first
    }

    /// Return or Space. False with no row picked, for the key to go on.
    func press() -> Bool {
        guard let picked else { return false }
        if !activate(picked) {
            pressed = (picked, presses + 1)
            presses += 1
        }
        return true
    }

    /// The page gone: what it said of itself let go of, and the keys with
    /// it. The closures hold the page, which holds this.
    func letGo() {
        tab = nil
        selected = nil
        rows = { [] }
        section = { _ in }
        activate = { _ in false }
        find = nil
        openInNewTab = nil
        address = { _ in nil }
        remove = nil
    }

    /// For a row drawn with no list: nothing is ever picked.
    static let none = VimList()

    /// What a row's controls are told: the last press, if it was on this
    /// row and it is still the one picked.
    func press(for id: String) -> VimPress? {
        guard selected == id, let pressed, pressed.row == id else { return nil }
        return VimPress(count: pressed.count, claim: claim)
    }
}

/// Return or Space on a row Vim's keys picked, as its controls see it.
struct VimPress: Equatable {
    let count: Int
    let claim: Claim

    final class Claim {
        var taken = -1
    }

    static func == (a: VimPress, b: VimPress) -> Bool { a.count == b.count && a.claim === b.claim }
}

private struct VimPressKey: EnvironmentKey {
    static let defaultValue: VimPress? = nil
}

extension EnvironmentValues {
    var vimPress: VimPress? {
        get { self[VimPressKey.self] }
        set { self[VimPressKey.self] = newValue }
    }
}

/// A control acting on a press of its row's: the first in the row to hear
/// it takes it, once.
private struct VimPressed: ViewModifier {
    @Environment(\.vimPress) private var press
    let act: () -> Void

    func body(content: Content) -> some View {
        // Initial too: a row drawn for the first time with its press waiting.
        content.onChange(of: press, initial: true) { _, new in
            guard let new, new.claim.taken != new.count else { return }
            new.claim.taken = new.count
            act()
        }
    }
}

private struct VimListKey: EnvironmentKey {
    static let defaultValue: VimList? = nil
}

extension EnvironmentValues {
    /// The list a page's rows are walked in, for rows drawn deep inside it
    /// (a bookmark's, in the outline).
    var vimList: VimList? {
        get { self[VimListKey.self] }
        set { self[VimListKey.self] = newValue }
    }
}

/// The row Vim's keys have picked: the accent, faint under it and drawn
/// round it, the same in light and dark, in place of the focus ring. Each
/// row watches the list itself, so a key redraws two rows, not the page.
private struct VimRowMark: ViewModifier {
    let id: String
    @ObservedObject var list: VimList

    func body(content: Content) -> some View {
        let picked = list.selected == id
        return content.overlay {
            if picked {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.10))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 1.5))
                    .allowsHitTesting(false)
            }
        }
        .accessibilityAddTraits(picked ? .isSelected : [])
        .environment(\.vimPress, list.press(for: id))
    }
}

/// A row reading its list from the environment.
private struct VimRowInList: ViewModifier {
    let id: String
    @Environment(\.vimList) private var list

    func body(content: Content) -> some View {
        content.modifier(VimRowMark(id: id, list: list ?? .none))
    }
}

extension View {
    /// What the control does when Return or Space presses its row.
    func onVimPress(_ act: @escaping () -> Void) -> some View { modifier(VimPressed(act: act)) }

    /// A row Vim's keys walk to: lit while picked, its controls told of
    /// presses.
    func vimRow(_ id: String, in list: VimList?) -> some View {
        modifier(VimRowMark(id: id, list: list ?? .none))
    }

    /// The same, with the list the page put in the environment.
    func vimRow(_ id: String) -> some View { modifier(VimRowInList(id: id)) }

    /// The picked row kept in sight, by the id it is drawn with. A turn
    /// later: `$selected` tells of the row before it is the one picked, and
    /// scrolling there and then drew the rows with the row before lit. j
    /// lit nothing at first, and k went down one more before going up.
    func vimKeepsInSight<ID: Hashable>(_ list: VimList, with reader: ScrollViewProxy,
                                       id: @escaping (String) -> ID?) -> some View {
        onReceive(list.$selected) { picked in
            guard let picked, let id = id(picked) else { return }
            DispatchQueue.main.async {
                guard list.selected == picked else { return }
                withAnimation(Motion.quick) { reader.scrollTo(id) }
            }
        }
    }

    func vimKeepsInSight(_ list: VimList, with reader: ScrollViewProxy) -> some View {
        vimKeepsInSight(list, with: reader) { $0 }
    }
}


/// gs: the tab lit in the tab list while the list has the keys.
@MainActor
final class VimTabCursor: ObservableObject {
    @Published var id: Tab.ID?
}

/// A tab of the list, lit while gs has it on that tab: the same accent ring
/// as a row of Search's own pages. Watching the cursor itself, so a key
/// redraws two tabs and not the column.
private struct VimTabMark: ViewModifier {
    let id: Tab.ID
    @ObservedObject var cursor: VimTabCursor

    func body(content: Content) -> some View {
        let picked = cursor.id == id
        return content.overlay {
            if picked {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.9), lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

extension View {
    /// A tab of the column or the row across the top, lit while gs is on
    /// it. `live`: a tab drawn for a look at another space is never lit.
    func vimTab(_ id: Tab.ID, _ browser: Browser, live: Bool = true) -> some View {
        modifier(VimTabMark(id: id, cursor: live ? browser.vim.tabCursor : VimTabCursor.none))
    }
}

extension VimTabCursor {
    /// For a tab drawn for a look only: nothing is ever lit on it.
    static let none = VimTabCursor()
}

// MARK: - dialogs

/// A question of Search's or the Mac's over the window, an alert or a sheet
/// of buttons: j and l light the next button, k and h the one before, and
/// Return presses the one lit, as it does the one a dialog comes with.
/// Escape still cancels. A dialog where the caret is in a field, or one
/// with a list (an open or save panel), keeps its keys.
@MainActor
enum VimDialog {
    /// Every window's key monitor hears the same key: the first answers it.
    private static weak var last: NSEvent?
    private static var lastTaken = false
    /// Each button's own key as the dialog came with it, while the keys
    /// have moved Return to another.
    private static var originals: [ObjectIdentifier: String] = [:]
    private static weak var dialog: NSWindow?

    static func take(_ event: NSEvent) -> Bool {
        if let last, last === event { return lastTaken }
        last = event
        lastTaken = decide(event)
        return lastTaken
    }

    private static func decide(_ event: NSEvent) -> Bool {
        guard let window = event.window, let content = window.contentView,
              !(window.firstResponder is NSText),
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        else { return false }
        if dialog !== window {
            dialog = window
            originals = [:]
        }
        let buttons = order(pushButtons(in: content))
        guard buttons.count >= 2, !holdsList(content) else { return false }
        for button in buttons where originals[ObjectIdentifier(button)] == nil {
            originals[ObjectIdentifier(button)] = button.keyEquivalent
        }
        let lit = buttons.firstIndex { $0.keyEquivalent == "\r" }
        if event.keyCode == 53 {
            // Return moved onto Cancel took Escape with it: the dialog's own
            // keys back, and Cancel pressed.
            guard let cancel = buttons.first(where: { originals[ObjectIdentifier($0)] == "\u{1b}" }),
                  cancel.keyEquivalent != "\u{1b}" else { return false }
            restore(buttons)
            cancel.performClick(nil)
            return true
        }
        let step: Int
        switch event.charactersIgnoringModifiers {
        case "j", "l": step = 1
        case "k", "h": step = -1
        default: return false
        }
        let next = VimDialog.step(from: lit, by: step, count: buttons.count)
        light(buttons[next], among: buttons, in: window)
        return true
    }

    /// Where the next lit button is: from none lit, j takes the first and
    /// k the last; at either end it stays.
    static func step(from lit: Int?, by step: Int, count: Int) -> Int {
        guard let lit else { return step > 0 ? 0 : count - 1 }
        return min(max(lit + step, 0), count - 1)
    }

    /// The buttons as they are read: top to bottom, then left to right.
    static func order(_ buttons: [NSButton]) -> [NSButton] {
        let frames: [CGRect] = buttons.map { $0.convert($0.bounds, to: nil) }
        return readingOrder(frames).map { buttons[$0] }
    }

    /// The places of `frames` (a window's, y up) in reading order.
    static func readingOrder(_ frames: [CGRect]) -> [Int] {
        frames.indices.sorted { i, j in
            let a = frames[i], b = frames[j]
            if abs(a.midY - b.midY) > 4 { return a.midY > b.midY }
            return a.minX < b.minX
        }
    }

    private static func light(_ button: NSButton, among buttons: [NSButton], in window: NSWindow) {
        for other in buttons {
            let own = originals[ObjectIdentifier(other)] ?? ""
            other.keyEquivalent = other === button ? "\r" : own == "\r" ? "" : own
        }
        window.defaultButtonCell = button.cell as? NSButtonCell
    }

    private static func restore(_ buttons: [NSButton]) {
        for button in buttons {
            button.keyEquivalent = originals[ObjectIdentifier(button)] ?? button.keyEquivalent
        }
    }

    private static func pushButtons(in view: NSView) -> [NSButton] {
        var found: [NSButton] = []
        for sub in view.subviews where !sub.isHidden {
            if let button = sub as? NSButton, button.bezelStyle == .push, button.isEnabled {
                found.append(button)
            } else {
                found += pushButtons(in: sub)
            }
        }
        return found
    }

    private static func holdsList(_ view: NSView) -> Bool {
        view is NSTableView || view is NSBrowser || view is NSCollectionView || view is NSTextView
            || view.subviews.contains(where: holdsList)
    }
}
