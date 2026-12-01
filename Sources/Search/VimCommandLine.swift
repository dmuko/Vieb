import AppKit

// Vim's command line, in the field ⌘T and ⌘L use (docs/VIM.md, section 12).
// : in Normal raises it, and so does a : typed first in the field, both
// only with Vim keys on. The list under the field completes the word the
// caret is in, the command's name or what it takes, and Tab writes the next
// row into the field as Vim's wildmenu does (Browser.completeCommand). The
// command's form stands above the list, the part being typed lit.
//
// The commands are of three kinds, in one list, the first of a name
// winning: Vim's and Vieb's own (open, tabnew, buffer…), every Vim key's
// command by its Vimium name (scrollToBottom, LinkHints.activateMode), and
// every menu command by its id (view.reader), as the field offers them.

/// The form of the command being typed, above the field's list: its name,
/// what it takes, the one being typed lit, and what it does.
struct VimCommandHint: Equatable {
    let name: String
    /// As written: [address] if it can be left out, {tab} if not.
    let params: [String]
    /// The one being typed, or nil while the name still is.
    let lit: Int?
    let detail: String
}

@MainActor
enum VimCommandLine {
    /// What a command takes, and what the list offers for it.
    enum Param: String {
        /// An address or words to search for: the field's own places.
        case address
        /// An open tab, by its name or its place in the tab list from 1.
        case tab
        case space
        /// A page of Settings, by its name.
        case page
        /// A command, by its name (help).
        case command
        /// A page of Settings or a setting (settings).
        case pageOrSetting
        /// Settings by their ids, and their values (set, VimSet.swift).
        case setting
        /// Keys, then a command (map, VimMapLine.swift).
        case mapping
        /// Keys mapped now (unmap).
        case mapped
        /// A field's keys, then the keys they press (imap).
        case insertMapping
        /// A field's keys mapped now (iunmap).
        case insertMapped

        var mapsKeys: Bool { [.mapping, .mapped, .insertMapping, .insertMapped].contains(self) }
        var unmaps: Bool { self == .mapped || self == .insertMapped }
        var inField: Bool { self == .insertMapping || self == .insertMapped }

        /// What it is called in the form and when it is missing.
        var noun: String {
            switch self {
            case .pageOrSetting: "page|setting"
            case .mapping, .mapped, .insertMapping, .insertMapped: "keys"
            default: rawValue
            }
        }
    }

    /// What went wrong with a line, said where the list would be. Refused:
    /// the field shivers, as at an address it can't go to; a line that only
    /// answers (help tabnew) doesn't.
    struct Problem: Error, Equatable {
        let message: String
        var refused = true
        init(_ message: String, refused: Bool = true) {
            self.message = message
            self.refused = refused
        }
    }

    typealias Prepared = Result<() -> Void, Problem>

    struct Command {
        let name: String
        var aliases: [String] = []
        let title: String
        var param: Param? = nil
        /// The parameter can be left out.
        var optional = false
        /// The Vim key's command that does the same, for the key its row
        /// shows; a Vim key's command is its own.
        var vim: VimCommand? = nil
        /// The menu command it is, or does the same as, for its key.
        var menu: String? = nil
        var available: @MainActor (Browser) -> Bool = { _ in true }
        /// What the words after the name come to: something to run once
        /// the field is put away, or why not, with the field still up.
        let prepare: @MainActor (Browser, String) -> Prepared

        var usage: String { ([name] + params).joined(separator: " ") }
        var params: [String] {
            guard let param else { return [] }
            switch param {
            case .setting: return ["{setting}[=value]…"]
            case .mapping: return ["[keys]", "[command]"]
            case .insertMapping: return ["[keys]", "[keys]"]
            default: return [optional ? "[\(param.noun)]" : "{\(param.noun)}"]
            }
        }
        var names: [String] { [name] + aliases }
    }

    // MARK: the commands

    /// Vim's and Vieb's own, with Vim's short names.
    static let own: [Command] = [
        Command(name: "open", aliases: ["o", "e", "edit"], title: "Open an address or search in this tab",
                param: .address, optional: true, vim: .openField) { browser, words in
            guard !words.isEmpty else { return .success { browser.edit() } }
            return go(words, newTab: false, in: browser)
        },
        Command(name: "tabnew", aliases: ["tabe", "tabedit", "tabopen"], title: "Open a new tab, with an address or a search",
                param: .address, optional: true, vim: .openFieldNewTab) { browser, words in
            guard !words.isEmpty else { return .success { browser.launch() } }
            return go(words, newTab: true, in: browser)
        },
        Command(name: "buffer", aliases: ["b"], title: "Switch to an open tab", param: .tab, vim: .openTabs) { browser, words in
            guard let tab = tab(words, in: browser) else { return .failure(Problem("No open tab matches \(words)")) }
            return .success { if browser.activeID != tab.id { browser.select(tab) } }
        },
        Command(name: "close", aliases: ["q", "quit", "tabclose"], title: "Close the tab", vim: .removeTab) { browser, _ in
            .success { browser.closeFront() }
        },
        Command(name: "tabnext", aliases: ["tabn"], title: "Next tab", vim: .nextTab) { browser, _ in
            .success { browser.step(1) }
        },
        Command(name: "tabprevious", aliases: ["tabp", "tabNext", "tabN"], title: "Previous tab", vim: .previousTab) { browser, _ in
            .success { browser.step(-1) }
        },
        Command(name: "reload", aliases: ["r"], title: "Reload the page", vim: .reload) { browser, _ in .success { browser.reload() } },
        Command(name: "back", title: "Back", vim: .goBack) { browser, _ in .success { browser.back() } },
        Command(name: "forward", title: "Forward", vim: .goForward) { browser, _ in .success { browser.forward() } },
        Command(name: "space", title: "Go to a space", param: .space,
                available: { $0.prefs.usesSpaces }) { browser, words in
            guard let space = space(words, in: browser) else { return .failure(Problem("No space named \(words)")) }
            return .success { if space.id != browser.spaceID { browser.goToSpace(space.id) } }
        },
        Command(name: "spacenew", title: "New space", available: { $0.prefs.usesSpaces }) { browser, _ in
            .success { browser.askForSpace() }
        },
        Command(name: "pin", title: "Pin or unpin the tab", vim: .togglePinTab) { browser, _ in
            .success { browser.vim.perform(.togglePinTab) }
        },
        menu("mute", "tabs.mute"),
        menu("split", "tabs.split", aliases: ["vsplit"]),
        menu("print", "file.print"),
        menu("reader", "view.reader"),
        menu("devtools", "view.inspector"),
        menu("pip", "view.float"),
        menu("hide", "view.hide"),
        Command(name: "bookmarks", title: "Show bookmarks", menu: "bookmarks.show") { browser, _ in
            .success { AddressCommand.bookmarks.run(on: browser) }
        },
        Command(name: "history", title: "Show history", menu: "history.show") { browser, _ in
            .success { AddressCommand.history.run(on: browser) }
        },
        Command(name: "downloads", title: "Show downloads", menu: "history.downloads") { browser, _ in
            .success { AddressCommand.downloads.run(on: browser) }
        },
        Command(name: "settings", title: "Open Settings, on a page or a setting's row", param: .pageOrSetting,
                optional: true, menu: "app.settings") { browser, words in
            guard !words.isEmpty else { return .success { AddressCommand.settings.run(on: browser) } }
            if let item = SettingsIndex.item(words), VimSet.settings[words] != nil {
                return .success { VimSet.open(item, in: browser) }
            }
            guard let page = page(words) else { return .failure(Problem("No Settings page or setting named \(words)")) }
            return .success { AddressCommand.page(page).run(on: browser) }
        },
        Command(name: "set", aliases: ["se"], title: "Change a setting", param: .setting) { browser, words in
            VimSet.prepare(words, in: browser)
        },
        Command(name: "map", aliases: ["nmap", "nnoremap"], title: "Map keys to a command, in Vim keys' mappings",
                param: .mapping, optional: true) { browser, words in
            VimMapLine.prepareMap(words, in: browser)
        },
        Command(name: "unmap", aliases: ["nunmap"], title: "Unmap keys, in Vim keys' mappings", param: .mapped) { browser, words in
            VimMapLine.prepareUnmap(words, in: browser)
        },
        Command(name: "imap", aliases: ["inoremap"], title: "Map keys typed in a field to Escape, Return, Tab or ⌫",
                param: .insertMapping, optional: true) { browser, words in
            VimMapLine.prepareMap(words, in: browser, insert: true)
        },
        Command(name: "iunmap", title: "Unmap a field's keys, in Vim keys' mappings", param: .insertMapped) { browser, words in
            VimMapLine.prepareUnmap(words, in: browser, insert: true)
        },
        Command(name: "help", aliases: ["h"], title: "Show the keys, or what a command takes", param: .command,
                optional: true, vim: .showHelp) { browser, words in
            guard !words.isEmpty else { return .success { browser.vim.helping = true } }
            guard let command = lookup(words, in: browser) else {
                return .failure(Problem("Not a command: \(words)"))
            }
            return .failure(Problem("\(command.usage)   \(command.title)", refused: false))
        },
    ]

    /// One of Search's own that is a menu command under a short name.
    private static func menu(_ name: String, _ id: String, aliases: [String] = []) -> Command {
        Command(name: name, aliases: aliases, title: menuTitle(id), menu: id,
                available: { AddressCommand.menu(id).available(in: $0) }) { browser, _ in
            .success { runMenu(id, in: browser) }
        }
    }

    private static func menuTitle(_ id: String) -> String {
        (MenuCommand.named(id)?.title ?? id).replacingOccurrences(of: "…", with: "")
    }

    /// Every command a Vim key can run, by Vimium's name. Not dd's, which
    /// means something only on a list's row.
    static let vim: [Command] = VimCommand.allCases.filter { $0 != .removeRow }.map { command in
        Command(name: command.rawValue, title: command.title, vim: command) { browser, _ in
            .success { browser.vim.perform(command) }
        }
    }

    /// Every menu command the field offers (AddressCommand.offers), by its
    /// id, which never changes with its name.
    static let menus: [Command] = MenuCommand.all.map { command in
        Command(name: command.id, title: command.title.replacingOccurrences(of: "…", with: ""), menu: command.id,
                available: { AddressCommand.menu(command.id).available(in: $0) }) { browser, _ in
            .success { runMenu(command.id, in: browser) }
        }
    }

    /// The commands there are now, the first of a name winning.
    static func commands(in browser: Browser) -> [Command] {
        var seen = Set<String>()
        return (own + vim + menus).filter { command in
            seen.insert(command.name.lowercased()).inserted && command.available(browser)
        }
    }

    /// The command a word names: its name or a short name in any case, else
    /// the one command whose name it begins, as Vim takes :tabc.
    static func lookup(_ word: String, in browser: Browser) -> Command? {
        let needle = word.lowercased()
        guard !needle.isEmpty else { return nil }
        let all = commands(in: browser)
        if let exact = all.first(where: { $0.names.contains { $0.lowercased() == needle } }) { return exact }
        let begun = all.filter { $0.names.contains { $0.lowercased().hasPrefix(needle) } }
        return begun.count == 1 ? begun[0] : nil
    }

    /// The command a word names, whether or not it is there now (space
    /// with spaces off), for a line of the mappings: its name or a short
    /// name in any case, else, `begun`, the one whose name it begins.
    static func known(_ word: String, begun: Bool = true) -> Command? {
        let needle = word.lowercased()
        guard !needle.isEmpty else { return nil }
        let all = own + vim + menus
        if let exact = all.first(where: { $0.names.contains { $0.lowercased() == needle } }) { return exact }
        guard begun else { return nil }
        let begins = all.filter { $0.names.contains { $0.lowercased().hasPrefix(needle) } }
        return begins.count == 1 ? begins[0] : nil
    }

    // MARK: reading a line

    struct Line: Equatable {
        /// What stands before the word being completed, as typed: the
        /// command and the spaces after it, or the spaces before it.
        let head: String
        let name: String
        /// What follows the name, trimmed: the last parameter takes the
        /// rest of the line, so `open hello world` searches both words.
        let words: String
        /// The words as typed, spaces after them and all, for completing.
        let rest: String
        /// The caret is still in the name: no space after it yet.
        let naming: Bool
    }

    static func read(_ text: String) -> Line {
        let lead = text.prefix { $0.isWhitespace || $0 == ":" }
        let body = text.dropFirst(lead.count)
        guard let space = body.firstIndex(where: \.isWhitespace) else {
            return Line(head: String(lead), name: String(body), words: "", rest: "", naming: true)
        }
        let name = body[..<space]
        let after = body[space...]
        let spaces = after.prefix(while: \.isWhitespace)
        let rest = after.dropFirst(spaces.count)
        return Line(head: String(lead) + name + spaces, name: String(name),
                    words: rest.trimmingCharacters(in: .whitespaces), rest: String(rest), naming: false)
    }

    // MARK: what the list offers

    struct Answer: Equatable {
        var offers: [Suggestion] = []
        var hint: VimCommandHint?
        var note: String?
    }

    static let limit = 10

    /// The list and the form for the line as typed.
    static func answer(_ text: String, in browser: Browser) -> Answer {
        let line = read(text)
        if line.naming {
            guard !line.name.isEmpty else { return Answer(offers: recent(matching: "")) }
            let keys = VimKeysShown(browser)
            let found = named(line.name, in: browser)
            var offers = found.map { command in
                Suggestion(key: line.head + command.name + (command.param == nil ? "" : " "), title: command.title,
                           url: blank, kind: .line(shown: command.name, keys: keys.of(command), symbol: "command"))
            }
            offers += recent(matching: text).prefix(max(0, min(3, limit - offers.count)))
            let exact = lookup(line.name, in: browser).flatMap { command in
                command.names.contains { $0.lowercased() == line.name.lowercased() } ? command : nil
            }
            return Answer(offers: offers, hint: exact.map { hint($0, lit: nil) },
                          note: offers.isEmpty ? "No command matches \(line.name)" : nil)
        }
        guard let command = lookup(line.name, in: browser) else {
            return Answer(note: "Not a command: \(line.name)")
        }
        var shown = hint(command, lit: command.param == nil ? nil : 0)
        if command.param == .setting, let detail = VimSet.detail(for: line.rest, in: browser) {
            shown = VimCommandHint(name: shown.name, params: shown.params, lit: shown.lit, detail: detail)
        }
        if let param = command.param, param.mapsKeys {
            let detail = VimMapLine.detail(for: line, unmapping: param.unmaps, insert: param.inField, in: browser)
                ?? command.title
            shown = VimCommandHint(name: shown.name, params: shown.params,
                                   lit: param.unmaps ? 0 : VimMapLine.lit(line.rest), detail: detail)
        }
        guard let param = command.param else {
            return Answer(hint: shown, note: line.words.isEmpty ? nil : "\(command.name) takes nothing after it")
        }
        return Answer(offers: Array(values(param, for: line, in: browser).prefix(limit)), hint: shown)
    }

    private static func hint(_ command: Command, lit: Int?) -> VimCommandHint {
        VimCommandHint(name: command.name, params: command.params, lit: lit, detail: command.title)
    }

    /// Commands for a name half typed: those it begins first, then those
    /// a word of whose title it begins, then those it abbreviates. Not the
    /// abbreviations while a name begins with it: letters in order find
    /// half the menu, and Tab would go round them all on the way to tabnew.
    static func named(_ typed: String, in browser: Browser) -> [Command] {
        Array(ranked(typed, among: commands(in: browser)).prefix(limit))
    }

    /// `commands` for a name half typed, as `named` ranks them: every one,
    /// in their own order, for nothing typed.
    static func ranked(_ typed: String, among commands: [Command]) -> [Command] {
        let needle = typed.lowercased()
        guard !needle.isEmpty else { return commands }
        var ranked: [(rank: Int, order: Int, command: Command)] = []
        for (order, command) in commands.enumerated() {
            let names = command.names.map { $0.lowercased() }
            let words = command.title.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            let rank: Int
            if names.contains(needle) { rank = 0 }
            else if names.contains(where: { $0.hasPrefix(needle) }) { rank = 1 }
            else if needle.count >= 2, words.contains(where: { $0.hasPrefix(needle) }) { rank = 2 }
            else if needle.count >= 3, names.contains(where: { Fuzzy.abbreviates(needle, $0) }) { rank = 3 }
            else { continue }
            ranked.append((rank, order, command))
        }
        if ranked.contains(where: { $0.rank <= 1 }) { ranked.removeAll { $0.rank == 3 } }
        return ranked.sorted { ($0.rank, $0.order) < ($1.rank, $1.order) }.map(\.command)
    }

    /// What can stand for the parameter, each row the whole line.
    private static func values(_ param: Param, for line: Line, in browser: Browser) -> [Suggestion] {
        let typed = line.words
        func row(_ value: String, _ title: String, url: URL = blank, symbol: String?, tab: Tab.ID? = nil) -> Suggestion {
            Suggestion(key: line.head + value, title: title, url: url,
                       kind: .line(shown: value, keys: nil, symbol: symbol), tab: tab)
        }
        switch param {
        case .address:
            guard !typed.isEmpty else { return [] }
            return browser.placeOffers(for: line.rest).offers.filter { !$0.kind.isCommand }.map {
                row($0.key, $0.title, url: $0.url, symbol: $0.kind.isPlace ? nil : "magnifyingglass")
            }
        case .tab:
            return browser.openPages(matching: typed).compactMap { offer in
                offer.tab.map { row(offer.key, offer.title, url: offer.url, symbol: nil, tab: $0) }
            }
        case .space:
            let needle = typed.lowercased()
            let spaces = browser.everySpace
            // With profiles in one window, each row says whose space it is,
            // as <leader>s's headings do.
            let profiles = Set(spaces.map(\.profileID)).count > 1
            return spaces
                .filter { needle.isEmpty || $0.name.lowercased().contains(needle) }
                .sorted { ($0.name.lowercased().hasPrefix(needle) ? 0 : 1) < ($1.name.lowercased().hasPrefix(needle) ? 0 : 1) }
                .map { space in
                    let owner = profiles ? Profiles.shared.list.first { $0.id == space.profileID }?.name : nil
                    let here = space.id == browser.spaceID ? "This space" : nil
                    return row(space.name, [owner, here].compactMap { $0 }.joined(separator: " · "), symbol: space.symbol)
                }
        case .page, .pageOrSetting:
            let needle = typed.lowercased()
            let named = pages.filter { needle.isEmpty || $0.title.lowercased().hasPrefix(needle) || $0.rawValue.hasPrefix(needle) }
                .map { row($0.title, "Settings", symbol: "gearshape") }
            guard param == .pageOrSetting, !needle.isEmpty else { return named }
            return named + VimSet.found(typed, wordsToo: named.isEmpty).map { row($0.id, $0.title, symbol: $0.icon) }
        case .setting:
            return VimSet.values(for: line.rest, head: line.head, in: browser)
        case .mapping, .insertMapping:
            return VimMapLine.mapValues(for: line, in: browser, insert: param == .insertMapping)
        case .mapped, .insertMapped:
            return VimMapLine.keyRows(line, in: browser, insert: param == .insertMapped)
        case .command:
            let keys = VimKeysShown(browser)
            return (typed.isEmpty ? Array(own.filter { $0.available(browser) }) : named(typed, in: browser)).map {
                row($0.name, $0.title, symbol: "command").withKeys(keys.of($0))
            }
        }
    }

    nonisolated private static let blank = URL(string: "about:blank")!

    // MARK: running

    /// The line as Return runs it: a closure for once the field is put
    /// away, or why it can't, with the field still up.
    static func prepare(_ text: String, in browser: Browser) -> Prepared {
        let line = read(text)
        guard !line.name.isEmpty else { return .success {} }
        guard let command = lookup(line.name, in: browser) else {
            let could = named(line.name, in: browser).prefix(4).map(\.name)
            return .failure(Problem(could.isEmpty
                ? "Not a command: \(line.name)"
                : "Not a command: \(line.name). Did you mean \(could.joined(separator: ", "))?"))
        }
        if command.param == nil, !line.words.isEmpty {
            return .failure(Problem("\(command.name) takes nothing after it"))
        }
        if let param = command.param, !command.optional, line.words.isEmpty {
            return .failure(Problem("\(command.usage): which \(param.noun)?"))
        }
        return command.prepare(browser, line.words)
    }

    /// An address or words, here or in a new tab, as the field takes them:
    /// Search's own pages (search://settings) in their own tab.
    private static func go(_ words: String, newTab: Bool, in browser: Browser) -> Prepared {
        guard let url = browser.destination(for: words) else {
            return .failure(Problem("Not an address, and no engine to search with"))
        }
        // A peek in front is the page the line was typed over, as Vim's
        // keys take it (VimPage.page): :open takes the peek there, as Return
        // in ⌘L's field over it does, not the tab underneath. Asked now:
        // the field put away before the line runs forgets it was the peek's.
        let peek = !newTab && browser.peekInFront ? browser.peekTab : nil
        return .success {
            if let page = InternalPage(url: url) {
                browser.show(page)
            } else if newTab {
                browser.open(url, foreground: true, from: browser.active, loose: true)
            } else if let peek, browser.peekInFront, browser.peekTab === peek {
                peek.go(to: url)
            } else {
                browser.submit(address: url)
            }
        }
    }

    /// An open tab: by its place in the tab list (from 1), by its whole
    /// name, else the one last looked at whose name or address has it.
    static func tab(_ words: String, in browser: Browser) -> Tab? {
        if let place = Int(words) {
            let order = VimKeys.tabOrder(browser)
            return order.indices.contains(place - 1) ? order[place - 1] : nil
        }
        let needle = words.lowercased()
        let open = browser.tabs.filter { !$0.isBlank }
        if let named = open.first(where: { $0.label.lowercased() == needle }) { return named }
        let id = browser.openPages(matching: words, front: true).first?.tab
        return open.first { $0.id == id }
    }

    static func space(_ words: String, in browser: Browser) -> Space? {
        let needle = words.lowercased()
        let spaces = browser.everySpace
        return spaces.first { $0.name.lowercased() == needle }
            ?? spaces.first { $0.name.lowercased().hasPrefix(needle) }
            ?? spaces.first { $0.name.lowercased().contains(needle) }
    }

    private static var pages: [SettingsPanel.Page] {
        SettingsPanel.Page.allCases.filter { $0 != .ai || AI.shipped }
    }

    static func page(_ words: String) -> SettingsPanel.Page? {
        let needle = words.lowercased()
        return pages.first { $0.title.lowercased() == needle || $0.rawValue == needle }
            ?? pages.first { $0.title.lowercased().hasPrefix(needle) }
    }

    // MARK: lines run before

    private static let historyKey = "vim.commandHistory"
    static let kept = 100

    static var history: [String] { Store.settings.stringArray(forKey: historyKey) ?? [] }

    /// A line run, newest first, once: never from a private tab, which
    /// keeps nothing.
    static func remember(_ text: String, in browser: Browser) {
        let line = text.trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty, browser.active?.shy != true else { return }
        let lines = [line] + history.filter { $0 != line }
        Store.settings.set(Array(lines.prefix(kept)), forKey: historyKey)
    }

    static func forget() { Store.settings.removeObject(forKey: historyKey) }

    /// The lines run before that begin with what is typed: all of them,
    /// newest first, for an empty line.
    private static func recent(matching typed: String) -> [Suggestion] {
        let start = typed.trimmingCharacters(in: .whitespaces).lowercased()
        return history.filter { start.isEmpty || ($0.lowercased().hasPrefix(start) && $0.lowercased() != start) }
            .prefix(limit)
            .map { Suggestion(key: $0, title: "", url: blank, kind: .line(shown: $0, keys: nil, symbol: "clock.arrow.circlepath")) }
    }
}

/// The keys a command's row shows: its Vim key as the mappings have it
/// (gt, or ␣, for a line mapped to it) or its menu key (⇧⌘R), worked out
/// once for a list.
@MainActor
struct VimKeysShown {
    private let commands: [VimCommand: String]
    /// Lines mapped with nothing after their command's name, by the name
    /// it goes by (q is close's).
    private let lines: [String: String]

    init(_ browser: Browser) {
        self.init(browser.vim.map)
    }

    init(_ map: [String: VimAction]) {
        var commands: [VimCommand: String] = [:]
        var lines: [String: String] = [:]
        func shorter(_ keys: String, than had: String?) -> Bool {
            guard let had else { return true }
            return (keys.count, keys) < (had.count, had)
        }
        for (keys, action) in map {
            switch action {
            case .command(let command):
                if shorter(keys, than: commands[command]) { commands[command] = keys }
            case .line(let text, run: true):
                let line = VimCommandLine.read(text)
                guard line.words.isEmpty, let name = VimCommandLine.known(line.name)?.name else { continue }
                if shorter(keys, than: lines[name]) { lines[name] = keys }
            case .line, .keys:
                continue
            }
        }
        self.commands = commands.mapValues(VimKeys.shown)
        self.lines = lines.mapValues(VimKeys.shown)
    }

    func of(_ command: VimCommandLine.Command) -> String? {
        if let vim = command.vim, let keys = commands[vim] { return keys }
        if let keys = lines[command.name] { return keys }
        return command.menu.flatMap { AddressCommand.menu($0).key }
    }

    func of(_ command: VimCommand) -> String? { commands[command] }
}

private extension Suggestion {
    func withKeys(_ keys: String?) -> Suggestion {
        guard case .line(let shown, _, let symbol) = kind else { return self }
        return Suggestion(key: key, title: title, url: url, kind: .line(shown: shown, keys: keys, symbol: symbol), tab: tab)
    }
}

/// The menus' commands (Shortcuts.swift), which VimCommandLine.Command
/// would hide inside the command line's own.
private typealias MenuCommand = Command

@MainActor private func runMenu(_ id: String, in browser: Browser) { MenuCommand.named(id)?.run(browser) }
