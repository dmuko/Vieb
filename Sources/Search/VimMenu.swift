import AppKit
import SwiftUI

// The leader's menus (docs/VIM.md, section 11): <leader>s puts the spaces
// in a panel at the foot of the page, each behind a letter or two of the
// home row; a letter goes to that space at once, and the panel lists its
// tabs, a letter picking one. <leader>t lists this space's tabs alone.
// <leader><leader> goes back to the tab in front before this one.
//
// Nothing here runs with Vim keys off: the menus are VimKeys' state, and
// VimKeys only hears keys with them on.

/// A menu of the leader's while it is up: its rows, each behind its
/// letters, and the letters typed so far.
struct VimMenu: Equatable {
    enum Kind: Equatable { case spaces, tabs }

    struct Row: Identifiable, Equatable {
        /// The space's id, or the tab's.
        let id: UUID
        let label: String
        let title: String
        /// A space's icon and colour; a tab's site icon.
        var symbol: String? = nil
        var tint: Color? = nil
        var icon: NSImage? = nil
        /// The space on screen, or the tab in front.
        var current = false
        /// Over the first space of a profile, with profiles in one window.
        var heading: String? = nil
        /// A space's tabs, where they are known.
        var count: Int? = nil
    }

    /// A tab in front, and the space it was in front in.
    struct Place: Equatable {
        let space: UUID
        let tab: Tab.ID
    }

    var kind: Kind
    var title: String
    var rows: [Row] = []
    var typed = ""
    /// The letters its labels are made of, read from the layout once as it
    /// opens, so a layout changed while it is up doesn't change them.
    var letters = VimMenu.letters
    /// Tabs: come from the spaces' menu, which ⌫ goes back to.
    var back = false
    /// Tabs: the space picked still sliding in, its rows not the window's
    /// yet. Letters typed meanwhile wait in `typed`.
    var waiting = false

    /// The home row, the strongest fingers first: forefingers, middle
    /// fingers, ring fingers, little fingers, then g and h, a forefinger's
    /// reach. The right little finger's is what the layout in use types
    /// where US keys have ; (ö on a Finnish keyboard, m on AZERTY).
    static var letters: [String] { letters(littleFinger: KeyLayout.plain(41)) }  // kVK_ANSI_Semicolon

    /// The home row with the right little finger's key as a layout types
    /// it: ; when it types nothing usable (a dead key, a space, a letter
    /// the row has already).
    static func letters(littleFinger typed: String?) -> [String] {
        let others = ["j", "f", "k", "d", "l", "s", "a", "h", "g"]
        var key = typed?.lowercased() ?? ""
        if key.count != 1 || key.contains(where: { $0.isWhitespace || $0.isNewline }) || others.contains(key)
            || key.unicodeScalars.contains(where: { $0.value < 0x21 || (0xF700...0xF8FF).contains($0.value) }) {
            key = ";"
        }
        return Array(others.prefix(6)) + [key] + Array(others.suffix(3))
    }

    /// Letters for so many rows, in the rows' order: one letter each while
    /// there are enough, else as many of the first rows as can keep one,
    /// the letters after them beginning two (g: gj gf gk…), and three past
    /// a hundred. None is the start of another.
    static func labels(_ count: Int, letters: [String] = letters) -> [String] {
        let n = letters.count
        guard count > 0, n >= 2 else { return [] }
        if count <= n { return Array(letters.prefix(count)) }
        var singles = n - 1
        while singles > 0, (n - singles) * n < count - singles { singles -= 1 }
        var labels = Array(letters.prefix(singles))
        let starts = Array(letters[singles...])
        var left = count - singles
        if left <= starts.count * n {
            for start in starts where left > 0 {
                let take = min(n, left)
                labels += letters.prefix(take).map { start + $0 }
                left -= take
            }
        } else {
            for (index, start) in starts.enumerated() {
                let take = (left + (starts.count - index) - 1) / (starts.count - index)
                labels += VimMenu.labels(take, letters: letters).map { start + $0 }
                left -= take
            }
        }
        return labels
    }

    /// The rows the letters typed still go with.
    var matching: [Row] { rows.filter { $0.label.hasPrefix(typed) } }
}

extension VimKeys {
    // MARK: opening

    /// <leader>s: every space this window can go to, in the order gn and
    /// ⌃1–⌃9 take them, each profile's under its name with profiles in
    /// one window. With spaces off, the one space's tabs.
    func openSpaces(in browser: Browser) {
        guard browser.prefs.usesSpaces else { return openTabs(in: browser, fromSpaces: false) }
        let list = browser.everySpace
        let shown = browser.spaceComing ?? browser.spaceID
        let letters = VimMenu.letters
        let labels = VimMenu.labels(list.count, letters: letters)
        let profiles = Set(list.map(\.profileID)).count > 1
        var rows: [VimMenu.Row] = []
        var last: UUID?
        for (index, space) in list.enumerated() {
            let heading = profiles && space.profileID != last
                ? Profiles.shared.list.first { $0.id == space.profileID }?.name : nil
            last = space.profileID
            let count = space.id == browser.spaceID ? browser.tabs.count : browser.parked[space.id]?.tabs.count
            rows.append(VimMenu.Row(id: space.id, label: labels[index], title: space.name, symbol: space.symbol,
                                    tint: space.tint, current: space.id == shown, heading: heading, count: count))
        }
        menu = VimMenu(kind: .spaces, title: "Spaces", rows: rows, letters: letters)
    }

    /// <leader>t, and a space picked: the space's tabs, in the order the
    /// tab list draws them (tabOrder), as gs walks them. While a space
    /// slides in, its rows wait for it to land (arrived).
    func openTabs(in browser: Browser, fromSpaces: Bool, typed: String = "") {
        var tabs = VimMenu(kind: .tabs, title: spaceTitle(browser.spaceComing ?? browser.spaceID, in: browser),
                           typed: typed, back: fromSpaces)
        if browser.spaceComing != nil {
            tabs.waiting = true
        } else {
            tabs.rows = tabRows(browser, letters: tabs.letters)
        }
        menu = tabs
        if !tabs.waiting, !typed.isEmpty { resolve(in: browser) }
    }

    private func spaceTitle(_ id: UUID, in browser: Browser) -> String {
        guard browser.prefs.usesSpaces else { return "Tabs" }
        return browser.everySpace.first { $0.id == id }?.name ?? "Tabs"
    }

    private func tabRows(_ browser: Browser, letters: [String]) -> [VimMenu.Row] {
        let order = VimKeys.tabOrder(browser)
        let here = browser.activeSplit?.left ?? browser.activeID
        let labels = VimMenu.labels(order.count, letters: letters)
        return order.enumerated().map { index, tab in
            VimMenu.Row(id: tab.id, label: labels[index], title: tab.label, icon: tab.icon, current: tab.id == here)
        }
    }

    // MARK: keys

    /// A key while a menu is up: its letters pick, ⌫ takes one back (or,
    /// with none typed, goes back to the spaces), Return takes this space's
    /// tabs or puts the tabs away, Escape puts it away. Anything else does
    /// nothing; ⌘ keys put it away and go on.
    func menuKey(_ event: NSEvent, name: String?, in browser: Browser) -> Bool? {
        if menu?.waiting == true { arrived() }
        guard var shown = menu else { return nil }
        if event.modifierFlags.contains(.command) {
            menu = nil
            return false
        }
        // A letter held: it picked once, and its repeats aren't the next
        // menu's.
        if event.isARepeat { return true }
        if name == "<esc>" {
            menu = nil
            return true
        }
        switch event.keyCode {
        case 51:  // ⌫
            if !shown.typed.isEmpty {
                shown.typed.removeLast()
                menu = shown
            } else if shown.kind == .tabs, shown.back {
                openSpaces(in: browser)
            } else {
                menu = nil
            }
            return true
        case 36, 76:  // Return
            if shown.kind == .spaces { openTabs(in: browser, fromSpaces: true) } else { menu = nil }
            return true
        default:
            break
        }
        guard let letter = name?.lowercased(), shown.letters.contains(letter) else { return true }
        shown.typed += letter
        menu = shown
        if !shown.waiting { resolve(in: browser) }
        return true
    }

    /// The letters typed: a row's whole label picks it; a letter no row
    /// goes on with is let go of.
    private func resolve(in browser: Browser) {
        guard var shown = menu else { return }
        while !shown.typed.isEmpty, shown.matching.isEmpty { shown.typed.removeLast() }
        menu = shown
        guard !shown.typed.isEmpty, let row = shown.rows.first(where: { $0.label == shown.typed }) else { return }
        switch shown.kind {
        case .spaces:
            pickSpace(row.id, in: browser)
        case .tabs:
            menu = nil
            if let tab = browser.tabs.first(where: { $0.id == row.id }), browser.activeID != tab.id {
                browser.select(tab)
            }
        }
    }

    /// A space picked: there at once, sliding in as ⌃1–⌃9 bring it, and
    /// its tabs in the panel once it has landed. Another profile's, with
    /// profiles in one window, is that profile's window: the menu goes
    /// with it.
    private func pickSpace(_ id: UUID, in browser: Browser) {
        if id == (browser.spaceComing ?? browser.spaceID) { return openTabs(in: browser, fromSpaces: true) }
        let tabs = VimMenu(kind: .tabs, title: spaceTitle(id, in: browser), back: true, waiting: true)
        menu = tabs
        browser.goToSpace(id)
        if let head = OneWindow.head(of: browser), head !== browser {
            menu = nil
            head.vim.menu = tabs
            head.vim.arrived()
        } else {
            arrived()
        }
    }

    // MARK: a space come in

    /// The space in, sliding or not: a menu waiting for its tabs has them,
    /// and a tab waiting to be picked (<leader><leader>) is.
    func arrived() {
        guard let browser, browser.spaceComing == nil else { return }
        if let id = selectOnArrival {
            selectOnArrival = nil
            if let tab = browser.tabs.first(where: { $0.id == id }), browser.activeID != tab.id { browser.select(tab) }
        }
        note()
        guard var shown = menu, shown.kind == .tabs, shown.waiting else { return }
        shown.waiting = false
        shown.title = spaceTitle(browser.spaceID, in: browser)
        shown.rows = tabRows(browser, letters: shown.letters)
        menu = shown
        if !shown.typed.isEmpty { resolve(in: browser) }
    }

    // MARK: the tab before (<leader><leader>)

    /// The last two tabs in front, by window: with profiles in one window,
    /// the merged window's, so the tab before can be another profile's.
    private static var history: [String: [VimMenu.Place]] = [:]

    /// By the merged window's id, else this window's own: never by where
    /// a Browser is in memory, which a new window can be given again.
    private static func historyKey(_ browser: Browser) -> String {
        (browser.mergeID ?? browser.vim.windowID).uuidString
    }

    /// The window closed for good: its tabs before go with it. A merged
    /// window's stay while another of its profiles' windows has them.
    func forgetHistory() {
        guard let browser, browser.mergeID == nil else { return }
        VimKeys.history[windowID.uuidString] = nil
    }

    /// The tab in front now, noted once its space has landed.
    func note() {
        guard let browser, browser.prefs.vimKeys, browser.spaceComing == nil, !browser.tucked,
              let id = browser.activeSplit?.left ?? browser.activeID else { return }
        let place = VimMenu.Place(space: browser.spaceID, tab: id)
        let key = VimKeys.historyKey(browser)
        let list = VimKeys.history[key] ?? []
        guard list.last != place else { return }
        VimKeys.history[key] = Array((list.filter { $0 != place } + [place]).suffix(2))
    }

    /// The tab before: in this space at once; in another, the space comes
    /// in first, and the tab is picked once it has landed.
    func visitPrevious(in browser: Browser) {
        note()
        let list = VimKeys.history[VimKeys.historyKey(browser)] ?? []
        guard list.count == 2 else { return browser.announce("No previous tab") }
        let target = list[0]
        if target.space == browser.spaceID {
            guard let tab = browser.tabs.first(where: { $0.id == target.tab }) else {
                return browser.announce("No previous tab")
            }
            browser.select(tab)
            return
        }
        let here = browser.spaces.contains { $0.id == target.space }
        guard browser.prefs.usesSpaces, browser.everySpace.contains(where: { $0.id == target.space }),
              !here || browser.parked[target.space]?.tabs.contains(where: { $0.id == target.tab }) == true
        else { return browser.announce("No previous tab") }
        browser.goToSpace(target.space)
        let owner = OneWindow.head(of: browser) ?? browser
        owner.vim.selectOnArrival = target.tab
        if owner.spaceComing == nil, owner.spaceID == target.space { owner.vim.arrived() }
    }

    // MARK: what can follow (which-key)

    /// The keys that can follow those typed, and what each runs.
    static func next(after typed: String, in map: [String: VimCommand]) -> [(keys: String, command: VimCommand)] {
        let typed = VimMappings.keys(typed)
        return map.compactMap { entry -> (keys: String, command: VimCommand)? in
            let keys = VimMappings.keys(entry.key)
            guard keys.count > typed.count, keys.starts(with: typed) else { return nil }
            return (keys.dropFirst(typed.count).joined(), entry.value)
        }
        .sorted { ($0.keys.count, $0.keys) < ($1.keys.count, $1.keys) }
    }

    /// Keys as the panels and the list of keys show them: Space as ␣.
    static func shown(_ keys: String) -> String {
        keys.replacingOccurrences(of: "<space>", with: "␣")
    }
}

// MARK: - what shows

/// The panel at the page's foot a menu or what can follow is drawn in.
private struct VimPanel<Content: View>: View {
    let title: String
    let hint: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline).foregroundStyle(Palette.ink).lineLimit(1)
                Spacer(minLength: 24)
                Text(hint).font(.caption).foregroundStyle(Palette.muted)
            }
            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .fixedSize(horizontal: true, vertical: false)
        // As solid as ⌘K's, ⌘O's and ⌘T's field (Omnibox.swift). The page
        // behind is put out of the way by VimLayer, once for both panels.
        .background(Palette.ground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.07), radius: 20, y: 6)
        .padding(.horizontal, 24)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false)
    }
}

/// A menu's rows in columns of a dozen, four columns at most (then
/// longer ones), each row behind its letters.
struct VimMenuPanel: View {
    let menu: VimMenu

    var body: some View {
        VimPanel(title: menu.title, hint: menu.back ? "⌫ spaces · Esc" : "Esc") {
            if menu.waiting {
                Text("…").font(.system(size: 13)).foregroundStyle(Palette.muted).frame(width: 220, alignment: .leading)
            } else if menu.rows.isEmpty {
                Text(menu.kind == .tabs ? "No tabs" : "No spaces")
                    .font(.system(size: 13)).foregroundStyle(Palette.muted).frame(width: 220, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(columns, id: \.first?.id) { column in
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(column) { row in
                                if let heading = row.heading {
                                    Text(heading)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Palette.muted)
                                        .padding(.top, row.id == menu.rows.first?.id ? 0 : 6)
                                        .padding(.leading, 6)
                                }
                                VimMenuRow(row: row, typed: menu.typed)
                            }
                        }
                        .frame(width: 240, alignment: .leading)
                    }
                }
            }
        }
    }

    private var columns: [[VimMenu.Row]] {
        let rows = menu.rows
        let tall = max(12, (rows.count + 3) / 4)
        return stride(from: 0, to: rows.count, by: tall).map { Array(rows[$0..<min($0 + tall, rows.count)]) }
    }
}

private struct VimMenuRow: View {
    let row: VimMenu.Row
    let typed: String

    var body: some View {
        let goes = row.label.hasPrefix(typed)
        HStack(spacing: 8) {
            (Text(typed.isEmpty || !goes ? "" : typed).foregroundColor(Palette.muted)
                + Text(goes ? String(row.label.dropFirst(typed.count)) : row.label).foregroundColor(Palette.ink))
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .frame(minWidth: 22, alignment: .leading)
            Group {
                if let symbol = row.symbol {
                    Image(systemName: symbol).foregroundStyle(row.tint ?? Palette.muted)
                } else if let icon = row.icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else {
                    Image(systemName: "globe").foregroundStyle(Palette.muted)
                }
            }
            .font(.system(size: 11, weight: .medium))
            .frame(width: 14, height: 14)
            Text(row.title.isEmpty ? " " : row.title)
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            if let count = row.count {
                Text("\(count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(Palette.muted)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background {
            if row.current {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.wash)
            }
        }
        .opacity(goes ? 1 : 0.3)
    }
}

/// What can follow the keys typed (which-key): after a moment of nothing
/// more after the leader.
struct VimNextPanel: View {
    let typed: String
    let map: [String: VimCommand]

    var body: some View {
        let next = VimKeys.next(after: typed, in: map)
        VimPanel(title: VimKeys.shown(typed) + " …", hint: "Esc") {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(next, id: \.keys) { row in
                    HStack(spacing: 10) {
                        Text(VimKeys.shown(row.keys))
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(Palette.ink)
                            .frame(minWidth: 22, alignment: .leading)
                        Text(row.command.title).font(.system(size: 12.5)).foregroundStyle(Palette.ink)
                    }
                }
            }
            .frame(minWidth: 220, alignment: .leading)
        }
    }
}
