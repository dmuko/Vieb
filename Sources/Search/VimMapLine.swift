import Foundation

// :map and :unmap, on Vim's command line (VimCommandLine.swift, docs/VIM.md
// 12.11): lines written into Settings › Vim keys › Custom key mappings, the
// same lines that field takes (VimMappings), so what the command line maps
// is there to read and change, and a Vimium configuration still pastes.
//
//     map <c-d> scrollPageDown     the key's own lines out, this one in
//     unmap x                      the key's own lines out, and an unmap
//                                  line if it is still one of the defaults
//     map x                        what x does now, in the field
//     map                          every key (?)
//     imap jj <esc>                a field's keys (docs/VIM.md 14): jj
//     iunmap jj                    typed in a field presses Escape

@MainActor
enum VimMapLine {
    // MARK: running

    /// map, or with `insert` imap: a field's keys.
    static func prepareMap(_ words: String, in browser: Browser, insert: Bool = false) -> VimCommandLine.Prepared {
        let parts = words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let keys = parts.first else { return .success { browser.vim.helping = true } }
        guard parts.count > 1 else {
            return .failure(.init(now(keys, in: browser, insert: insert), refused: false))
        }
        let line = ([insert ? "imap" : "map"] + parts).joined(separator: " ")
        if let problem = VimMappings(line).problems.first { return .failure(.init(problem.message)) }
        return .success {
            let prefs = browser.prefs
            prefs.vimMappings = written(without(keys, in: prefs.vimMappings, insert: insert) + [line])
        }
    }

    /// unmap, or with `insert` iunmap.
    static func prepareUnmap(_ words: String, in browser: Browser, insert: Bool = false) -> VimCommandLine.Prepared {
        let name = insert ? "iunmap" : "unmap"
        let parts = words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 1, let keys = parts.first else {
            return .failure(.init(insert ? "iunmap needs one key: iunmap jj" : "unmap needs one key: unmap x"))
        }
        if let problem = VimMappings("\(name) \(keys)").problems.first { return .failure(.init(problem.message)) }
        let prefs = browser.prefs
        guard mapped(keys, in: prefs.vimMappings, prefs: prefs, insert: insert) != nil else {
            return .failure(.init("\(keys) isn't mapped" + (insert ? " in a field" : "")))
        }
        return .success {
            var lines = without(keys, in: prefs.vimMappings, insert: insert)
            // Still one of the defaults with its own lines gone: unmapped.
            // A field's keys have none.
            if !insert, mapped(keys, in: written(lines), prefs: prefs) != nil { lines.append("unmap \(keys)") }
            prefs.vimMappings = written(lines)
        }
    }

    // MARK: the mappings' lines

    /// The mappings' lines with those for `keys` taken out (map and unmap
    /// lines of the same key, however it was written: <C-D> is <c-d>, and
    /// <leader> the leader; with `insert`, imap and iunmap lines, so a
    /// field's jj and the usual keys' jj are each their own). Comments and
    /// the rest stay as they are.
    static func without(_ keys: String, in text: String, insert: Bool = false) -> [String] {
        let leader = VimMappings(text).leader
        let wanted = key(keys, leader: leader)
        let kinds: Set<String> = insert ? ["imap", "inoremap", "iunmap"] : ["map", "unmap"]
        var lines = text.components(separatedBy: .newlines)
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        return lines.filter { line in
            let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard words.count >= 2, kinds.contains(words[0]) else { return true }
            return key(words[1], leader: leader) != wanted
        }
    }

    private static func written(_ lines: [String]) -> String { lines.joined(separator: "\n") }

    private static func key(_ written: String, leader: String) -> String {
        VimMappings.normal(written).replacingOccurrences(of: "<leader>", with: leader)
    }

    /// What `keys` run with these lines over the defaults, if anything;
    /// with `insert`, what they press in a field.
    static func mapped(_ keys: String, in text: String, prefs: Preferences, insert: Bool = false) -> VimAction? {
        let mappings = VimMappings(text)
        return every(text, prefs: prefs, insert: insert)[key(keys, leader: mappings.leader)]
    }

    /// Every key these lines over the defaults map, as :map and :unmap
    /// read them: a window's, not a list's (dd lives in a list's keys
    /// alone, and no line maps or unmaps it), so the rows offered are the
    /// keys Return can take.
    static func every(_ text: String, prefs: Preferences, insert: Bool = false) -> [String: VimAction] {
        if insert { return VimMappings(text).insertMap }
        return VimMappings(text).applied(to: VimCommand.defaults(column: prefs.sidebar))
    }

    private static func now(_ keys: String, in browser: Browser, insert: Bool) -> String {
        let shown = VimKeys.shown(keys)
        guard let action = mapped(keys, in: browser.prefs.vimMappings, prefs: browser.prefs, insert: insert) else {
            return "\(shown) isn't mapped" + (insert ? " in a field" : "")
        }
        return "\(shown)  \(action.written)  \(action.title)"
    }

    // MARK: the list and the form

    /// The word being typed: the keys (0), or the command after them (1).
    static func lit(_ rest: String) -> Int {
        rest.drop { !$0.isWhitespace }.isEmpty ? 0 : 1
    }

    /// The rows for map: the keys mapped now, to map again; once they are
    /// typed, what they can be mapped to (targets), by name or the words
    /// of its title, or, after a :, a line of the command line's.
    static func mapValues(for line: VimCommandLine.Line, in browser: Browser, insert: Bool = false) -> [Suggestion] {
        guard lit(line.rest) == 1 else { return keyRows(line, in: browser, insert: insert) }
        let keys = String(line.rest.prefix { !$0.isWhitespace })
        let typed = line.rest.dropFirst(keys.count).trimmingCharacters(in: .whitespaces)
        if insert {
            return pressRows(typed).map { row in
                Suggestion(key: line.head + keys + " " + row.written, title: row.title, url: blank,
                           kind: .line(shown: row.written, keys: nil, symbol: row.symbol))
            }
        }
        let shown = VimKeysShown(browser)
        return rows(typed, in: browser, shown: shown).map { row in
            Suggestion(key: line.head + keys + " " + row.written, title: row.title, url: blank,
                       kind: .line(shown: row.written, keys: row.keys, symbol: row.symbol))
        }
    }

    /// A row of what keys can be mapped to: the name a line writes, and
    /// what it does.
    struct TargetRow: Equatable {
        let written: String
        let title: String
        let keys: String?
        let symbol: String
    }

    /// What keys can be mapped to, by the name a line writes for it: the
    /// Vim keys' commands by Vimium's names first, as a name means one of
    /// them before the command line's (reload), then the command line's
    /// own (settings), then the menus' (view.reader). dd's too, which is
    /// a list's.
    static var targets: [VimCommandLine.Command] {
        let removeRow = VimCommandLine.Command(name: VimCommand.removeRow.rawValue, title: VimCommand.removeRow.title,
                                               vim: .removeRow) { _, _ in .success {} }
        var seen = Set<String>()
        return (VimCommandLine.vim + [removeRow] + VimCommandLine.own + VimCommandLine.menus).filter {
            seen.insert($0.name.lowercased()).inserted
        }
    }

    /// A Vim key's command, the command line's own, or a menu's.
    static func symbol(of command: VimCommandLine.Command) -> String {
        if VimCommand(rawValue: command.name) != nil { return "keyboard" }
        return MenuCommand.named(command.name) != nil ? "menubar.rectangle" : "command"
    }

    /// The targets for what is typed after the keys, best first: as
    /// itself (a name), or after a : as a line, <cr> after a command that
    /// takes nothing and a space after one that does.
    static func rows(_ typed: String, in browser: Browser, shown: VimKeysShown) -> [TargetRow] {
        let line = typed.hasPrefix(":")
        let needle = line ? String(typed.dropFirst()) : typed
        return VimCommandLine.ranked(needle, among: targets).prefix(VimCommandLine.limit).map { command in
            let written: String
            if line {
                written = ":" + command.name + (command.param == nil ? "<cr>" : " ")
            } else {
                written = command.name
            }
            return TargetRow(written: written, title: command.title, keys: shown.of(command), symbol: symbol(of: command))
        }
    }

    /// What imap's keys can press, for what is typed after them: the
    /// keys written so far, and one more of Escape, Return, Tab and ⌫ that
    /// the rest begins.
    static func pressRows(_ typed: String) -> [TargetRow] {
        // A name half typed (<e) is the start of the next; one whole
        // (<esc>) is a key already, and the next can be any.
        let open = typed.lastIndex(of: "<").flatMap { typed[$0...].contains(">") ? nil : String(typed[$0...]) }
        let whole = open.map { String(typed.dropLast($0.count)) } ?? typed
        guard case .success(let done) = whole.isEmpty ? .success([]) : VimMappings.pressed(whole) else { return [] }
        return ["<esc>", "<cr>", "<tab>", "<bs>"]
            .filter { open == nil || $0.hasPrefix(open!.lowercased()) }
            .map { key in
                let all = done + [key]
                return TargetRow(written: all.joined(), title: VimAction.keys(all).title, keys: nil, symbol: "keyboard")
            }
    }

    /// The rows for unmap, and for map's keys: the keys mapped now that
    /// begin with what is typed, and what each runs. With `insert`, a
    /// field's (imap's).
    static func keyRows(_ line: VimCommandLine.Line, in browser: Browser, insert: Bool = false) -> [Suggestion] {
        let text = browser.prefs.vimMappings
        return keyRows(line, map: every(text, prefs: browser.prefs, insert: insert), leader: VimMappings(text).leader)
    }

    static func keyRows(_ line: VimCommandLine.Line, map: [String: VimAction], leader: String) -> [Suggestion] {
        let typed = line.words
        return map.keys.filter { begins($0, with: typed, leader: leader) }
            .sorted { ($0.count, $0) < ($1.count, $1) }
            .prefix(VimCommandLine.limit)
            .compactMap { keys in
                map[keys].map { action in
                    Suggestion(key: line.head + keys + (line.name.lowercased().contains("unmap") ? "" : " "),
                               title: action.title, url: blank,
                               kind: .line(shown: VimKeys.shown(keys), keys: action.written, symbol: "keyboard"))
                }
            }
    }

    /// Whether a key as the map writes it (<c-d>, the leader in place of
    /// <leader>) can be what is typed so far, written any way the lines
    /// take: <C-D> as <c-d>, <leader> as the leader, and a name half typed
    /// (<C-, <lea) as the start of one.
    static func begins(_ mapped: String, with typed: String, leader: String) -> Bool {
        guard !typed.isEmpty else { return true }
        var whole = Substring(typed)
        var open = ""
        if let start = typed.lastIndex(of: "<"), !typed[start...].contains(">") {
            whole = typed[..<start]
            open = typed[start...].lowercased()
        }
        let written = key(String(whole), leader: leader)
        guard mapped.hasPrefix(written) else { return false }
        let after = mapped.dropFirst(written.count)
        return after.hasPrefix(open) || ("<leader>".hasPrefix(open) && after.hasPrefix(leader))
    }

    /// What the keys typed do now, or what the command typed does.
    static func detail(for line: VimCommandLine.Line, unmapping: Bool, insert: Bool = false,
                       in browser: Browser) -> String? {
        let parts = line.words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let keys = parts.first else { return nil }
        if !unmapping, parts.count > 1, let action = target(line.words.dropFirst(keys.count), insert: insert) {
            return "\(VimKeys.shown(keys)): \(action.title)"
        }
        guard let action = mapped(keys, in: browser.prefs.vimMappings, prefs: browser.prefs, insert: insert) else {
            return "\(VimKeys.shown(keys)) isn't mapped now" + (insert ? " in a field" : "")
        }
        return "\(VimKeys.shown(keys)) is \(action.written) now: \(action.title)"
    }

    /// What the words after the keys map them to, if they make sense yet.
    static func target(_ words: Substring, insert: Bool = false) -> VimAction? {
        let written = words.trimmingCharacters(in: .whitespaces)
        if insert { return try? VimMappings.pressed(written).map(VimAction.keys).get() }
        if written.hasPrefix(":") { return try? VimMappings.line(written).get() }
        return VimMappings.action(written)
    }

    nonisolated private static let blank = URL(string: "about:blank")!
}

// MARK: - the mappings' field

// Settings › Vim keys › Custom key mappings completes the line the caret is
// in as the command line completes :map (VimMapField.swift): the line's
// first word, the keys an unmap takes, and after map's keys what they can
// be mapped to.
extension VimMapLine {
    struct FieldRow: Equatable {
        /// What goes in place of the word being typed.
        let insert: String
        let shown: String
        let title: String
        let keys: String?
        let symbol: String
    }

    struct FieldCompletion: Equatable {
        /// The word being typed, up to the caret, in the text's UTF-16.
        let range: NSRange
        let rows: [FieldRow]
    }

    static let fieldLimit = 8

    /// What the line the caret is in can go on with, if anything: never
    /// for a line with nothing on it yet, nor once what is typed is all
    /// there is to it.
    static func complete(_ text: String, caret: Int, in browser: Browser) -> FieldCompletion? {
        let ns = text as NSString
        let caret = min(max(caret, 0), ns.length)
        let lineStart = ns.lineRange(for: NSRange(location: caret, length: 0)).location
        let head = ns.substring(with: NSRange(location: lineStart, length: caret - lineStart))
        let words = head.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first else { return nil }
        let spaced = head.last?.isWhitespace == true
        let index = spaced ? words.count : words.count - 1
        let typed = spaced ? "" : words[words.count - 1]
        // Where the word being typed begins, from the end of the line.
        func range(_ word: String) -> NSRange {
            let length = (word as NSString).length
            return NSRange(location: caret - length, length: length)
        }
        func done(_ rows: [FieldRow], _ word: String) -> FieldCompletion? {
            // A word already whole has nothing more to it, whatever else
            // its letters are the start or the words of.
            if rows.contains(where: { $0.insert.trimmingCharacters(in: .whitespaces) == word }) { return nil }
            let left = Array(rows.prefix(fieldLimit))
            return left.isEmpty ? nil : FieldCompletion(range: range(word), rows: left)
        }
        if index == 0 {
            let rows = lineKinds.filter { $0.insert.lowercased().hasPrefix(typed.lowercased()) }
            return done(rows, typed)
        }
        switch first {
        case "imap" where index >= 2, "inoremap" where index >= 2:
            // What follows the keys: the keys they press, until they are
            // keys it can press.
            guard index == 2, !typed.isEmpty ? (try? VimMappings.pressed(typed).get()) == nil : true else { return nil }
            let rows = pressRows(typed).map {
                FieldRow(insert: $0.written, shown: $0.written, title: $0.title, keys: nil, symbol: $0.symbol)
            }
            return done(rows, typed)
        case "map" where index >= 2:
            // What follows the keys, to the caret: a name, or a line up to
            // the space after its command's name.
            guard let keysEnd = head.range(of: words[1], range: head.range(of: first)!.upperBound..<head.endIndex)?.upperBound
            else { return nil }
            let target = String(head[keysEnd...].drop(while: \.isWhitespace))
            guard !target.contains(where: \.isWhitespace) else { return nil }
            let shown = VimKeysShown(browser)
            let rows = VimMapLine.rows(target, in: browser, shown: shown).map {
                FieldRow(insert: $0.written, shown: $0.written, title: $0.title, keys: $0.keys, symbol: $0.symbol)
            }
            return done(rows, target)
        case "unmap" where index == 1, "iunmap" where index == 1:
            let map = every(text, prefs: browser.prefs, insert: first == "iunmap")
            let leader = VimMappings(text).leader
            let rows = map.keys.filter { begins($0, with: typed, leader: leader) }
                .sorted { ($0.count, $0) < ($1.count, $1) }
                .compactMap { keys in
                    map[keys].map { FieldRow(insert: keys, shown: VimKeys.shown(keys), title: $0.title, keys: $0.written, symbol: "keyboard") }
                }
            return done(rows, typed)
        default:
            return nil
        }
    }

    /// What a line of the mappings can begin with.
    private static let lineKinds: [FieldRow] = [
        FieldRow(insert: "map ", shown: "map", title: "Map keys to a command: map <keys> <command>", keys: nil, symbol: "keyboard"),
        FieldRow(insert: "unmap ", shown: "unmap", title: "Take keys away: unmap <keys>", keys: nil, symbol: "keyboard"),
        FieldRow(insert: "imap ", shown: "imap", title: "Keys typed in a field press others: imap jj <esc>", keys: nil, symbol: "keyboard"),
        FieldRow(insert: "iunmap ", shown: "iunmap", title: "Take a field's keys away: iunmap <keys>", keys: nil, symbol: "keyboard"),
        FieldRow(insert: "unmapAll", shown: "unmapAll", title: "Take every key away, the usual ones too", keys: nil, symbol: "keyboard"),
        FieldRow(insert: "let mapleader = \",\"", shown: "let mapleader", title: "Make another key the leader", keys: nil, symbol: "keyboard"),
    ]
}

/// The menus' commands (Shortcuts.swift), beside the command line's own.
private typealias MenuCommand = Command
