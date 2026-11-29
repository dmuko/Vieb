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

@MainActor
enum VimMapLine {
    // MARK: running

    static func prepareMap(_ words: String, in browser: Browser) -> VimCommandLine.Prepared {
        let parts = words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let keys = parts.first else { return .success { browser.vim.helping = true } }
        guard parts.count > 1 else {
            return .failure(.init(now(keys, in: browser), refused: false))
        }
        let line = (["map"] + parts).joined(separator: " ")
        if let problem = VimMappings(line).problems.first { return .failure(.init(problem.message)) }
        return .success {
            let prefs = browser.prefs
            prefs.vimMappings = written(without(keys, in: prefs.vimMappings) + [line])
        }
    }

    static func prepareUnmap(_ words: String, in browser: Browser) -> VimCommandLine.Prepared {
        let parts = words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 1, let keys = parts.first else { return .failure(.init("unmap needs one key: unmap x")) }
        if let problem = VimMappings("unmap \(keys)").problems.first { return .failure(.init(problem.message)) }
        let prefs = browser.prefs
        guard mapped(keys, in: prefs.vimMappings, prefs: prefs) != nil else {
            return .failure(.init("\(keys) isn't mapped"))
        }
        return .success {
            var lines = without(keys, in: prefs.vimMappings)
            // Still one of the defaults with its own lines gone: unmapped.
            if mapped(keys, in: written(lines), prefs: prefs) != nil { lines.append("unmap \(keys)") }
            prefs.vimMappings = written(lines)
        }
    }

    // MARK: the mappings' lines

    /// The mappings' lines with those for `keys` taken out (map and unmap
    /// lines of the same key, however it was written: <C-D> is <c-d>, and
    /// <leader> the leader). Comments and the rest stay as they are.
    static func without(_ keys: String, in text: String) -> [String] {
        let leader = VimMappings(text).leader
        let wanted = key(keys, leader: leader)
        var lines = text.components(separatedBy: .newlines)
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        return lines.filter { line in
            let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard words.count >= 2, words[0] == "map" || words[0] == "unmap" else { return true }
            return key(words[1], leader: leader) != wanted
        }
    }

    private static func written(_ lines: [String]) -> String { lines.joined(separator: "\n") }

    private static func key(_ written: String, leader: String) -> String {
        VimMappings.normal(written).replacingOccurrences(of: "<leader>", with: leader)
    }

    /// What `keys` run with these lines over the defaults, if anything.
    static func mapped(_ keys: String, in text: String, prefs: Preferences) -> VimCommand? {
        let mappings = VimMappings(text)
        return every(text, prefs: prefs)[key(keys, leader: mappings.leader)]
    }

    /// Every key these lines over the defaults map, as :map and :unmap
    /// read them: a window's, not a list's (dd lives in a list's keys
    /// alone, and no line maps or unmaps it), so the rows offered are the
    /// keys Return can take.
    static func every(_ text: String, prefs: Preferences) -> [String: VimCommand] {
        VimMappings(text).applied(to: VimCommand.defaults(column: prefs.sidebar))
    }

    private static func now(_ keys: String, in browser: Browser) -> String {
        let shown = VimKeys.shown(keys)
        guard let command = mapped(keys, in: browser.prefs.vimMappings, prefs: browser.prefs) else {
            return "\(shown) isn't mapped"
        }
        return "\(shown)  \(command.rawValue)  \(command.title)"
    }

    // MARK: the list and the form

    /// The word being typed: the keys (0), or the command after them (1).
    static func lit(_ rest: String) -> Int {
        rest.drop { !$0.isWhitespace }.isEmpty ? 0 : 1
    }

    /// The rows for map: the keys mapped now, to map again; once they are
    /// typed, the commands, by Vimium's names or their titles' words.
    static func mapValues(for line: VimCommandLine.Line, in browser: Browser) -> [Suggestion] {
        let map = every(browser.prefs.vimMappings, prefs: browser.prefs)
        guard lit(line.rest) == 1 else { return keyRows(line, in: browser) }
        let keys = String(line.rest.prefix { !$0.isWhitespace })
        let typed = line.rest.dropFirst(keys.count).trimmingCharacters(in: .whitespaces).lowercased()
        let byCommand = Dictionary(grouping: map, by: \.value).mapValues { $0.map(\.key).sorted { ($0.count, $0) < ($1.count, $1) } }
        let ranked = VimCommand.allCases.compactMap { command -> (Int, VimCommand)? in
            let name = command.rawValue.lowercased()
            if typed.isEmpty || name.hasPrefix(typed) { return (0, command) }
            let words = command.title.lowercased().split(whereSeparator: { !$0.isLetter })
            if typed.count >= 2, words.contains(where: { $0.hasPrefix(typed) }) { return (1, command) }
            return nil
        }
        return ranked.sorted { $0.0 < $1.0 }.prefix(VimCommandLine.limit).map { _, command in
            Suggestion(key: line.head + keys + " " + command.rawValue, title: command.title, url: blank,
                       kind: .line(shown: command.rawValue, keys: byCommand[command]?.first.map(VimKeys.shown), symbol: "command"))
        }
    }

    /// The rows for unmap, and for map's keys: the keys mapped now that
    /// begin with what is typed, and what each runs.
    static func keyRows(_ line: VimCommandLine.Line, in browser: Browser) -> [Suggestion] {
        let text = browser.prefs.vimMappings
        return keyRows(line, map: every(text, prefs: browser.prefs), leader: VimMappings(text).leader)
    }

    static func keyRows(_ line: VimCommandLine.Line, map: [String: VimCommand], leader: String) -> [Suggestion] {
        let typed = line.words
        return map.keys.filter { begins($0, with: typed, leader: leader) }
            .sorted { ($0.count, $0) < ($1.count, $1) }
            .prefix(VimCommandLine.limit)
            .compactMap { keys in
                map[keys].map { command in
                    Suggestion(key: line.head + keys + (line.name.lowercased().contains("unmap") ? "" : " "),
                               title: command.title, url: blank,
                               kind: .line(shown: VimKeys.shown(keys), keys: command.rawValue, symbol: "keyboard"))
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
    static func detail(for line: VimCommandLine.Line, unmapping: Bool, in browser: Browser) -> String? {
        let parts = line.words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let keys = parts.first else { return nil }
        if !unmapping, parts.count > 1, let command = VimMappings.command(parts[1]) {
            return "\(VimKeys.shown(keys)): \(command.title)"
        }
        guard let command = mapped(keys, in: browser.prefs.vimMappings, prefs: browser.prefs) else {
            return "\(VimKeys.shown(keys)) isn't mapped now"
        }
        return "\(VimKeys.shown(keys)) is \(command.rawValue) now: \(command.title)"
    }

    nonisolated private static let blank = URL(string: "about:blank")!
}
