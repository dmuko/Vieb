import SwiftUI

// :set, on Vim's command line (VimCommandLine.swift, docs/VIM.md 12.6):
// every line of Settings with a control, by its SettingsIndex id, as Vim
// writes it.
//
//     set vim.keys          on          set vim.keys?      what it is
//     set novim.keys        off         set look=dark      a value
//     set vim.keys!         the other way (a choice: the next one)
//
// Each is written to the same property of Preferences as Settings' own
// control (Settings.swift), so its didSet saves it and does what it does.
// A row whose control asks something first, opens a panel or is a button
// is opened in Settings instead. The table is written by hand, so that
// Settings.swift stays as upstream has it; VimSetTests fails when a row
// of SettingsIndex is missing from it.

/// One setting as :set reads and writes it.
struct VimSetting {
    enum Kind: Equatable {
        case toggle
        case choice
        case number
        case text
        /// Not set from the line: Settings opens on its row, and says why.
        case settingsOnly(String)
    }

    let kind: Kind
    /// The value as :set writes it: on or off, a choice's name, a number.
    let read: @MainActor (Preferences) -> String
    /// What setting it to this value does, or nil when it takes no such value.
    let parse: @MainActor (Preferences, String) -> ((Preferences) -> Void)?
    /// A choice's values and their names in Settings, for the list.
    var values: [(name: String, title: String)] = []
    /// What a number can be, for the form above the list.
    var range: String? = nil

    // MARK: kinds

    /// On or off. `glide`: as the switch does it, sliding the window into
    /// its new shape. `inverted`: the switch is on when the property is off.
    static func toggle(_ path: ReferenceWritableKeyPath<Preferences, Bool>, glide: Bool = false,
                       inverted: Bool = false) -> VimSetting {
        VimSetting(kind: .toggle, read: { $0[keyPath: path] != inverted ? "on" : "off" }, parse: { _, value in
            guard let on = VimSet.bool(value) else { return nil }
            return { prefs in VimSet.glide(glide) { prefs[keyPath: path] = on != inverted } }
        }, values: [("on", "On"), ("off", "Off")])
    }

    /// One of an enum's cases, by its raw value.
    static func choice<T: VimChoice>(_ path: ReferenceWritableKeyPath<Preferences, T>, glide: Bool = false) -> VimSetting {
        choice(values: T.allCases.map { ($0.rawValue, $0.title) }, glide: glide,
               read: { $0[keyPath: path].rawValue },
               write: { prefs, name in
                   guard let value = T(rawValue: name) else { return false }
                   prefs[keyPath: path] = value
                   return true
               })
    }

    /// A choice by names of its own.
    static func choice(values: [(name: String, title: String)], glide: Bool = false,
                       read: @escaping @MainActor (Preferences) -> String,
                       write: @escaping @MainActor (Preferences, String) -> Bool) -> VimSetting {
        VimSetting(kind: .choice, read: read, parse: { _, value in
            guard let name = values.first(where: { $0.name.lowercased() == value.lowercased() })?.name else { return nil }
            return { prefs in VimSet.glide(glide) { _ = write(prefs, name) } }
        }, values: values)
    }

    static func number(_ path: ReferenceWritableKeyPath<Preferences, Double>, _ range: ClosedRange<Double>) -> VimSetting {
        VimSetting(kind: .number, read: { VimSet.written($0[keyPath: path]) }, parse: { _, value in
            guard let number = Double(value), range.contains(number) else { return nil }
            return { $0[keyPath: path] = number }
        }, range: "\(VimSet.written(range.lowerBound)) to \(VimSet.written(range.upperBound))")
    }

    /// A number Settings steps through, written as a percentage: 110%.
    static func percent(_ path: ReferenceWritableKeyPath<Preferences, Double>, stops: [Double]) -> VimSetting {
        VimSetting(kind: .number, read: { "\(Int(($0[keyPath: path] * 100).rounded()))%" }, parse: { _, value in
            let digits = value.hasSuffix("%") ? String(value.dropLast()) : value
            guard let number = Double(digits) else { return nil }
            // 110 and 110% are a percentage, 1.1 a factor, as the stops are.
            let factor = value.hasSuffix("%") || number > 5 ? number / 100 : number
            guard let stop = stops.first(where: { abs($0 - factor) < 0.001 }) else { return nil }
            return { $0[keyPath: path] = stop }
        }, range: stops.first.flatMap { low in stops.last.map { "\(Int(low * 100))% to \(Int($0 * 100))%, by 5" } })
    }

    static func text(_ path: ReferenceWritableKeyPath<Preferences, String>) -> VimSetting {
        VimSetting(kind: .text, read: { $0[keyPath: path] }, parse: { _, value in
            guard !value.isEmpty else { return nil }
            return { $0[keyPath: path] = value }
        })
    }

    static func settingsOnly(_ reason: String) -> VimSetting {
        VimSetting(kind: .settingsOnly(reason), read: { _ in "" }, parse: { _, _ in nil })
    }
}

/// An enum Settings offers as a choice: its raw value is its name on the
/// command line, its title the one Settings shows.
protocol VimChoice: CaseIterable, RawRepresentable where RawValue == String {
    var title: String { get }
}

extension Webmail: VimChoice {}
extension DownloadsOpening: VimChoice {}
extension Look: VimChoice {}
extension TabsLayout: VimChoice {}
extension AddressWidth: VimChoice {}
extension AddressPlace: VimChoice {}
extension GlassStyle: VimChoice {}
extension Glyph: VimChoice {}
extension SleepChoice: VimChoice {}
extension Engine: VimChoice {}
extension FloatStyle: VimChoice {}
extension FloatOwn: VimChoice {}
extension FastPages: VimChoice {}
extension PeekChoice: VimChoice {}

@MainActor
enum VimSet {
    // MARK: the table

    static let settings: [String: VimSetting] = [
        // General
        "general.default": .settingsOnly("macOS asks before Wim opens links from other apps"),
        "mail.webmail": .choice(\.webmail),
        "mail.default": .settingsOnly("macOS asks before Wim opens email links"),
        "general.import": .settingsOnly("Bringing things over is a page of its own"),
        "general.exportSpaces": .settingsOnly("Exporting asks where to save the file"),
        "general.exportBookmarks": .settingsOnly("Exporting asks where to save the file"),
        "icloud": .settingsOnly("Sync with iCloud is turned on and off in Settings"),
        "icloud.erase": .settingsOnly("Deleting Wim's data from iCloud asks first"),
        "handoff": .toggle(\.handoff),
        "sync": .settingsOnly("Syncing through a folder asks for the folder"),
        "quit.confirm": .toggle(\.confirmsQuit),
        "downloads.folder": .settingsOnly("The downloads folder is picked in a panel"),
        "downloads.ask": .toggle(\.asksWhereToSave),
        "downloads.button": .toggle(\.alwaysShowsDownloads),
        "downloads.screenshots": .toggle(\.screenshotsInDownloads),
        "downloads.open": .choice(\.downloadsOpening),

        // Appearance
        "look": .choice(\.look),
        "pages.dusk": .toggle(\.darkensPages),
        "inspector.chrome": .toggle(\.inspectorChrome),
        "inspector.dark": .toggle(\.inspectorDark),
        "tabs.layout": .choice(\.tabsLayout, glide: true),
        "sidebar.hides": .toggle(\.sideHides),
        "sidebar.slides": .toggle(\.slidesColumn),
        "sidebar.foldIcons": .toggle(\.foldsToIcons),
        "sidebar.foldStays": .toggle(\.foldStaysPut),
        "fold.saysOpenedBehind": .toggle(\.saysOpenedBehind),
        "fold.loadingLine": .toggle(\.showsLoadingLine),
        "layout.cards": .toggle(\.cards, glide: true),
        "layout.cardsFullScreen": .toggle(\.cardsInFullScreen),
        "window.squareFolded": .toggle(\.squareFolded),
        "toolbar.left": .toggle(\.navigationLeft),
        "tabs.compact": .toggle(\.compactStrip, glide: true),
        "address.shown": .toggle(\.addressLine),
        "address.width": .choice(\.addressWidth),
        "address.place": .choice(\.addressPlace, glide: true),
        "scrollbars.fade": .toggle(\.scrollbarsFade),
        "window.glass": .toggle(\.glass),
        "window.glass.style": .choice(\.glassStyle),
        "window.glass.clear": .number(\.glassClear, 0...1),
        "window.glass.grain": .number(\.glassGrain, 0...1),
        "tabs.liquid": .toggle(\.liquidTabs),
        "sidebar.roomy": .toggle(\.roomyTabs, glide: true),
        "sidebar.roomy.squares": .toggle(\.roomySquares, glide: true),
        "sidebar.doorsUp": .toggle(\.doorsUp, glide: true),
        "extensions.atAddress": .toggle(\.extensionsAtAddress, glide: true),
        "helm.shown": .settingsOnly("Back, Forward and Reload are three ticks of one row"),
        "foot.shown": .settingsOnly("New tab, Extensions, Bookmarks and Profile are four ticks of one row"),
        "sidebar.foldButton": .toggle(\.foldButton),
        "sidebar.narrowIcons": VimSetting(kind: .toggle, read: { $0.narrowsToIcons ? "on" : "off" }, parse: { _, value in
            guard let on = VimSet.bool(value) else { return nil }
            return { prefs in VimSet.glide(true) { prefs.narrowsToIcons = on; if !on { prefs.narrowed = false } } }
        }, values: [("on", "On"), ("off", "Off")]),
        "glyph": .choice(\.glyph),
        "tabs.highContrast": .toggle(\.highContrastText),
        "bookmarks.bar": .toggle(\.bookmarksBar),
        "bookmarks.side": .toggle(\.bookmarksInSidebar, glide: true),
        "bookmarks.iconsOnly": .toggle(\.bookmarksIconsOnly),
        "bookmarks.newTabOnly": .toggle(\.bookmarksNewTabOnly),
        "motion.downloads": .toggle(\.animatesDownloads),
        "motion.instant": .toggle(\.instantMotion),

        // Home background
        "home.theme": .settingsOnly("A background is picked from its pictures"),

        // Tabs
        "tabs.newPlace": .choice(values: [("next", "After current"), ("top", "Top or leftmost"), ("end", "Bottom or rightmost")],
                                 read: { $0.newTabPlace.rawValue },
                                 write: { prefs, name in
                                     guard let place = NewTabPlace(rawValue: name) else { return false }
                                     prefs.newTabPlace = place
                                     return true
                                 }),
        "tabs.privateWindow": .toggle(\.privateTabsInSeparateWindow),
        "tabs.keepWindow": .toggle(\.keepWindowAfterLast),
        "tabs.closeWindowWithPage": .toggle(\.closesWindowWithLastPage),
        "tabs.closeUnderField": .toggle(\.closeUnderField),
        "tabs.closeGoesBack": .toggle(\.closeGoesBack),
        "home.tiles": .toggle(\.homeTiles),
        "tabs.switcherBehindFirst": .toggle(\.switcherBehindFirst),
        "tabs.switcherLeavesOutPins": .toggle(\.switcherLeavesOutPins),
        "tabs.keysLeaveOutPins": .toggle(\.tabKeysLeaveOutPins),
        "tabs.lazy": .toggle(\.lazyTabs),
        "tabs.sleep": .choice(\.sleepChoice),
        "tabs.sleep.dim": .toggle(\.dimsSleepingTabs),
        "tabs.memory": .toggle(\.showsTabMemory),
        "tabs.close.after": .choice(values: lives.map { ($0.name, $0.life.title) },
                                    read: { prefs in lives.first { $0.life == prefs.tabLife }?.name ?? "" },
                                    write: { prefs, name in
                                        guard let life = lives.first(where: { $0.name == name })?.life else { return false }
                                        prefs.tabLife = life
                                        return true
                                    }),
        "tabs.shortcuts": .toggle(\.showsTabShortcuts),
        "tabs.address": .toggle(\.showsAddress, glide: true),
        "tabs.clickKeepsName": .toggle(\.tabClickKeepsName),
        "tabs.clickRenames": .toggle(\.tabClickRenames),
        "tabs.doubleClickTitleBar": .toggle(\.tabRowDoubleClickLikeTitleBar),
        "tabs.tidy": .toggle(\.tidiesTitles),
        "tabs.mirror": .toggle(\.mirrorsTabs),

        // Browsing
        "search.engine": .choice(\.engine),
        "search.shift": .choice(values: [("off", "Off")] + Engine.allCases.map { ($0.rawValue, $0.title) },
                                read: { $0.shiftEngine?.rawValue ?? "off" },
                                write: { prefs, name in
                                    if name == "off" { prefs.shiftEngine = nil; return true }
                                    guard let engine = Engine(rawValue: name) else { return false }
                                    prefs.shiftEngine = engine
                                    return true
                                }),
        "search.suggest": .toggle(\.engineSuggests),
        "field.top": .toggle(\.returnTakesTop),
        "search.keywords": .settingsOnly("Keywords are added in their own editor"),
        "links.little": .toggle(\.littleLinks),
        "links.little.tabs": .toggle(\.linksFindTabs),
        "float.style": .choice(\.floatStyle),
        "float.own": .choice(\.floatOwn),
        "media.click": .toggle(\.waitsForPlay),
        "fullscreen.escapeTwice": .toggle(\.escapeTwice),
        "fullscreen.keepsWindow": .toggle(\.keepsWindow),
        "translate.target": .settingsOnly("The language is picked from the Mac's own"),
        "pageZoom": .percent(\.pageZoom, stops: Preferences.zooms),
        "pages.capture.copyOnly": .toggle(\.copiesCapturesOnly),
        "hiding.shapes": .toggle(\.hidingShapes),
        "sites.styles": .settingsOnly("Always on: Settings lists the sites with a style, to take one off"),
        "pages.120": .choice(\.fastPages),
        "autocorrect": .toggle(\.autocorrect),
        "inlinePredictions": .toggle(\.inlinePredictions),

        // Spaces & Pins
        "arc.setup": .settingsOnly("Setting up like Arc changes several settings at once"),
        "arc.import": .settingsOnly("Bringing Arc over is a page of its own"),
        "spaces": .toggle(\.usesSpaces),
        "spaces.commandNumbers": .toggle(\.spacesOnCommand),
        "spaces.buttons": .toggle(\.spaceButtons),
        "spaces.spread": .toggle(\.spreadDoor),
        "profiles": .settingsOnly("A new profile is named in a dialog"),
        "profiles.oneWindow": .toggle(\.profilesInOneWindow),
        "spaces.links": .toggle(\.sendsLinksToSpaces),
        "links.ask": .toggle(\.asksSpaceForLinks),
        "pins.list": .toggle(\.listsPins),
        "pins.folderPeek": .toggle(\.pinFolderPeek),
        "pins.crossDeletes": .toggle(\.pinCrossDeletes),
        "pins.commandNewTab": .toggle(\.pinCommandOpensTab),
        "pins.linksNewTab": .toggle(\.pinLinksOpenTabs),
        "newtab.floating": .toggle(\.floatingNewTab),
        "field.window": .toggle(\.fieldOnWindow),
        "newtab.arc": .toggle(\.arcTabPopup),
        "start.fresh": .toggle(\.startsFresh),
        "news.note": .toggle(\.updateNote),

        // Passwords, Privacy
        "passwords.open": .settingsOnly("Passwords are a page of their own"),
        "passwords.save": .toggle(\.savesPasswords),
        "passwords.fill": .toggle(\.fillsPasswords),
        "passwords.fill.prove": .toggle(\.asksBeforeFilling),
        "passkeys": .toggle(\.passkeys),
        "passwords.apple": .toggle(\.applePasswords),
        "contacts.fill": .settingsOnly("macOS asks whether Wim may read Contacts"),
        "shield": .toggle(\.shielded),
        "sites.keep": .toggle(\.keepsSignIns, inverted: true),
        "privacy.clickIDs": .toggle(\.removesClickIDs),
        "privacy.gpc": .toggle(\.sendsPrivacySignal),
        "privacy.httpsFirst": .toggle(\.triesHTTPSFirst),
        "notifications.ask": .toggle(\.siteNotifications),
        "privacy.forget": .settingsOnly("A button: forgetting is pressed in Settings"),
        "clear.history": .settingsOnly("A button: clearing is pressed in Settings"),
        "clear.cookies": .settingsOnly("A button: signing out is pressed in Settings"),
        "clear.cache": .settingsOnly("A button: clearing is pressed in Settings"),

        // Keyboard & Mouse
        "links.peek": .choice(\.peekChoice),
        "links.peek.stays": .toggle(\.peekStays),
        "links.optionSplit": .toggle(\.optionClickSplits),
        "split.controls": .toggle(\.splitControls),
        "tabs.dropOnto": .toggle(\.splitsOnDrop),
        "tabs.splitRow": .toggle(\.splitsSideBySide),
        "keys.backspaceBack": .toggle(\.backspaceGoesBack),
        "autoscroll": .toggle(\.autoScroll),
        "wheel.smooth": .toggle(\.wheelGlides),
        "bookmarks.fromMenu": .settingsOnly("Bookmark and Go to selected address are two ticks of one row"),
        "vim.keys": .toggle(\.vimKeys),
        "vim.hints": .text(\.vimHintCharacters),
        "vim.maps": .settingsOnly("Mappings are lines, written in their own field"),
        "vim.help": .settingsOnly("A button: :help shows the keys"),
        "vim.commands": .settingsOnly("A button: ? lists the commands too, Tab to them"),
        "launcher.on": .toggle(\.launcher),
        "launcher.key": .settingsOnly("The key is pressed into its box"),
        "launcher.little": .toggle(\.launcherLittle),

        // About
        "updates.version": .settingsOnly("The version, and a button to look for a newer one"),
        "updates.auto": .toggle(\.installsUpdates),
        "about.feedback": .settingsOnly("A button: feedback is written in a new tab"),
        "about.notes": .settingsOnly("A button: What's New is a page of its own"),
        "news.updates": .settingsOnly("An address is typed into its field"),
        "news.iphone": .settingsOnly("An address is typed into its field"),
        "devtools": .settingsOnly("Developer tools are a package of their own"),
        "developer.local": .toggle(\.developerLocal),
        "bench": .toggle(\.bench),
        "agents": .toggle(\.agents),
    ]

    /// Close tabs after…: TabLife's cases by name, its raw values being hours.
    private static let lives: [(name: String, life: TabLife)] = [
        ("never", .never), ("halfDay", .halfDay), ("day", .day), ("week", .week), ("month", .month),
    ]

    /// Rows a setting's line needs: those with a control of their own, not
    /// a row of several lines (each line is its own) nor a note.
    static var rows: [SettingsItem] {
        let holders = Set(SettingsIndex.items.compactMap(\.within))
        return SettingsIndex.items.filter { $0.kind != .note && !(holders.contains($0.id) && $0.keys.isEmpty) }
    }

    nonisolated static func bool(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "on", "true", "yes", "1": true
        case "off", "false", "no", "0": false
        default: nil
        }
    }

    nonisolated static func written(_ number: Double) -> String {
        number == number.rounded() ? String(Int(number)) : String(format: "%g", number)
    }

    fileprivate static func glide(_ glides: Bool, _ change: () -> Void) {
        if glides { withAnimation(Motion.glide, change) } else { change() }
    }

    // MARK: reading a line

    /// One word of a :set line, as Vim writes it.
    enum Word: Equatable {
        /// set name: a switch on, anything else shown.
        case name(String)
        /// set noname
        case off(String)
        /// set name! or set invname
        case flip(String)
        /// set name?
        case show(String)
        /// set name=value (or name:value, as Vim takes it too)
        case value(String, String)
    }

    /// The word read, the setting it names first: `notifications.ask` is a
    /// setting, not no and tifications.ask.
    static func read(_ word: String) -> Word {
        if let equals = word.firstIndex(where: { $0 == "=" || $0 == ":" }) {
            return .value(String(word[..<equals]), String(word[word.index(after: equals)...]))
        }
        if word.hasSuffix("!") { return .flip(String(word.dropLast())) }
        if word.hasSuffix("?") { return .show(String(word.dropLast())) }
        if settings[word] != nil { return .name(word) }
        if word.hasPrefix("no"), settings[String(word.dropFirst(2))]?.kind == .toggle { return .off(String(word.dropFirst(2))) }
        if word.hasPrefix("inv"), settings[String(word.dropFirst(3))] != nil { return .flip(String(word.dropFirst(3))) }
        return .name(word)
    }

    // MARK: running

    /// :set's words: every change checked before any is made, so a line
    /// with a mistake in it changes nothing. A line that only asks (set
    /// look?) answers where the list would be, the field staying up.
    static func prepare(_ words: String, in browser: Browser) -> VimCommandLine.Prepared {
        let prefs = browser.prefs
        var changes: [(Preferences) -> Void] = []
        var shown: [String] = []
        for word in words.split(whereSeparator: \.isWhitespace).map(String.init) {
            let read = read(word)
            let name: String
            switch read {
            case .name(let n), .off(let n), .flip(let n), .show(let n), .value(let n, _): name = n
            }
            guard let setting = settings[name], let item = SettingsIndex.item(name) else {
                return .failure(.init("No setting \(name): :set and Tab lists them"))
            }
            if case .settingsOnly(let reason) = setting.kind {
                // Only alone: Settings opens on its row, saying why.
                guard words.trimmingCharacters(in: .whitespaces) == word || words.trimmingCharacters(in: .whitespaces) == name else {
                    return .failure(.init("\(name) is set in Settings: \(reason)"))
                }
                return .success { open(item, in: browser, saying: reason) }
            }
            let value: String
            switch read {
            case .show:
                shown.append("\(name)=\(setting.read(prefs))")
                continue
            case .name:
                guard setting.kind == .toggle else {
                    shown.append("\(name)=\(setting.read(prefs))")
                    continue
                }
                value = "on"
            case .off:
                value = "off"
            case .flip:
                let now = setting.read(prefs)
                let names = setting.values.map(\.name)
                guard let here = names.firstIndex(of: now), !names.isEmpty else {
                    return .failure(.init("\(name) has no other way to go: \(name)=…"))
                }
                value = names[(here + 1) % names.count]
            case .value(_, let given):
                value = given
            }
            guard let change = setting.parse(prefs, value) else {
                return .failure(.init("\(name) takes \(takes(setting)), not \(value.isEmpty ? "nothing" : value)"))
            }
            changes.append(change)
        }
        if changes.isEmpty {
            guard !shown.isEmpty else { return .failure(.init("set {setting}[=value]: which setting?")) }
            return .failure(.init(shown.joined(separator: "  "), refused: false))
        }
        // Asked and changed on one line: the field goes with the change,
        // so the answer is said where Search says things, not dropped.
        let answer = shown.joined(separator: "  ")
        return .success {
            for change in changes { change(prefs) }
            if !answer.isEmpty { browser.announce(answer) }
        }
    }

    /// What a setting takes, in words: on or off, its values, a range.
    static func takes(_ setting: VimSetting) -> String {
        switch setting.kind {
        case .toggle: "on or off"
        case .choice: setting.values.map(\.name).joined(separator: ", ")
        case .number: setting.range ?? "a number"
        case .text: "some letters"
        case .settingsOnly: "nothing here"
        }
    }

    /// Settings, on the row: Find a setting holds its name, the row lit.
    static func open(_ item: SettingsItem, in browser: Browser, saying reason: String? = nil) {
        browser.settingsRow = item.id
        AddressCommand.page(item.page).run(on: browser)
        if let reason { browser.announce(reason) }
    }

    // MARK: what the list offers

    /// The rows for the word being typed: settings by their id, or the
    /// words of their name; after an =, that setting's values.
    static func values(for rest: String, head: String, in browser: Browser) -> [Suggestion] {
        let prefs = browser.prefs
        // The last word is the one completed; those before it stay.
        let before = rest.lastIndex(where: \.isWhitespace).map { String(rest[...$0]) } ?? ""
        let word = String(rest.dropFirst(before.count))
        let lead = head + before
        if let equals = word.firstIndex(where: { $0 == "=" || $0 == ":" }) {
            let name = String(word[..<equals])
            let typed = String(word[word.index(after: equals)...]).lowercased()
            guard let setting = settings[name] else { return [] }
            let now = setting.read(prefs)
            return setting.values.filter { typed.isEmpty || $0.name.lowercased().hasPrefix(typed) }.map { value in
                Suggestion(key: lead + name + "=" + value.name, title: value.title + (value.name == now ? " (now)" : ""),
                           url: blank, kind: .line(shown: value.name, keys: nil, symbol: value.name == now ? "checkmark" : "circle"))
            }
        }
        return named(word).prefix(VimCommandLine.limit).map { item, negated in
            let setting = settings[item.id]
            let only = { if case .settingsOnly = setting?.kind { return true } else { return false } }()
            // A choice, a number or letters: the = for its value, typed next.
            let takesValue = !only && setting?.kind != .toggle
            let written = (negated ? "no" : "") + item.id + (takesValue && !negated ? "=" : "")
            return Suggestion(key: lead + written, title: item.title, url: blank,
                              kind: .line(shown: item.id, keys: only ? "Settings" : setting?.read(prefs), symbol: item.icon))
        }
    }

    /// The settings a word being typed can be, each with whether it is
    /// written after a no: first those it begins as it is (no is the start
    /// of notifications.ask too), then the toggles a no before it turns off,
    /// since only a toggle can be. By Find's words only when neither has any.
    static func named(_ word: String) -> [(item: SettingsItem, negated: Bool)] {
        func toggles(_ items: [SettingsItem]) -> [SettingsItem] {
            items.filter { settings[$0.id]?.kind == .toggle }
        }
        let stem = word.hasPrefix("no") ? String(word.dropFirst(2)) : nil
        let plain = found(word, wordsToo: false)
        let off = stem.map { toggles(found($0, wordsToo: false)) } ?? []
        guard plain.isEmpty, off.isEmpty else {
            return plain.map { ($0, false) } + off.map { ($0, true) }
        }
        return found(word).map { ($0, false) } + (stem.map { toggles(found($0)) } ?? []).map { ($0, true) }
    }

    /// Settings for a word: those whose id begins with it, else those
    /// Find a setting finds for it (`wordsToo`), as a command's name is
    /// looked for: Find's words for three letters are half of Settings.
    static func found(_ word: String, wordsToo: Bool = true) -> [SettingsItem] {
        let rows = rows.filter { settings[$0.id] != nil }
        let needle = word.lowercased()
        guard !needle.isEmpty else { return rows }
        let begun = rows.filter { $0.id.lowercased().hasPrefix(needle) }
        guard begun.isEmpty, wordsToo else { return begun }
        let named = Set(SettingsIndex.find(word).map(\.id))
        return rows.filter { named.contains($0.id) }
    }

    /// The form's words for the setting being typed: its name in Settings,
    /// what it is now, what it takes, and whether it counts just now.
    static func detail(for rest: String, in browser: Browser) -> String? {
        let word = rest.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? ""
        let name: String
        switch read(word) {
        case .name(let n), .off(let n), .flip(let n), .show(let n), .value(let n, _): name = n
        }
        guard let setting = settings[name], let item = SettingsIndex.item(name) else { return nil }
        if case .settingsOnly(let reason) = setting.kind { return "\(item.title): \(reason)" }
        var words = "\(item.title): \(setting.read(browser.prefs)), takes \(takes(setting))"
        if !SettingsIndex.applies(item, browser.prefs) {
            let parent = item.parent.flatMap(SettingsIndex.item)?.title
            words += parent.map { ". No effect while \($0) is off" } ?? ". No effect just now"
        }
        return words
    }

    nonisolated private static let blank = URL(string: "about:blank")!
}
