# Vim keys — plan

Status: **draft for review** · 2026-11-27 · branch `vim-spec`

Native, Vimium-level keyboard control for the whole browser: web pages and
the browser's own views (Settings, History, Downloads, Bookmarks, the tab
list, ⌘K, the address field, popovers and dialogs). The feature sits behind
a switch and is off by default.

## 1. Why native and not the Vimium extension

Vimium works in Search as an extension (upstream ROADMAP: *"Vim mode — Vimium
works"*), but only inside the page. An extension can't reach Settings, the
panels, the tab list or dialogs. That is the core of this work.

Upstream's own attempt, [driceroland/Search#160](https://github.com/driceroland/Search/pull/160),
was closed for three reasons. This plan avoids all of them:

| The problem with #160 | In this plan |
|---|---|
| Scripts were injected into every page and frame, even with the feature off | There are no user scripts at all. Keys are read in Swift. Code runs on the page only at the moment of a command (`evaluateInSearch` / `callInSearch`). With the feature off, it costs one `if`. |
| Required the macOS 27 SDK (closed shadow roots) | No new SDK requirements. Closed shadow roots are left out of v1. |
| Vimium already does the same | Only a native implementation can handle the native views. |

The code is MIT-licensed, so #160's `Vim.swift` (locally on the branch
`upstream-pr-160`) is fine as a source, for example for filtering hints and
handling frames. Its architecture (keys in JS) is not copied.

## 2. Decisions from the interview

| Question | Decision |
|---|---|
| Where it works | Pages, Settings, History/Downloads/Bookmarks, the tab list and ⌘K, dialogs and popovers |
| Keyboard layout | **By the character typed.** On a Finnish keyboard `/` is ⇧7 and `[` is ⌥8, as in Vimium. |
| Default | A switch in Settings › Keyboard & Mouse, **off by default** |
| Mode indicator | A small badge in the window's bottom corner, only when the mode isn't normal |
| Commands in v1 | Basic + Opening (the table in section 5). Visual/caret, marks, `[[ ]]` and counts come later. |
| Customisation | A text field in Settings: `map` / `unmap` / `unmapAll` |
| Pages' own shortcuts | **Vim always wins.** A page's keys are available in `i` mode. There is no per-site exclusion list. |
| Hint characters | `sadfjklewcmpgh` (Vimium's default), changeable in Settings |
| Insert mode | Starts automatically when a text field gets focus. Esc leaves the field. |
| Suggestion lists | ⌃J/⌃K and ⌃N/⌃P move the selection |
| Highlight in native views | Its own highlight based on the accent colour, not the system focus ring |
| How it proceeds | This spec, then PRs in steps (section 9) |

**A departure from the interview:** key mappings are not synced through iCloud
in v1. Search syncs only the `SharedSettings` set (ICloudSync.swift:96), which
is a contract shared with the iOS app (SYNC.md). A new key would need changes
in both repositories. The mappings are stored locally in `Store.settings`,
the same way as `ShortcutStore`.

## 3. Modes

```
            i                         f / F
 INSERT ◀──────── NORMAL ────────────────────▶ HINT
 (pass)  ──Esc──▶   ▲  ▲ ──── Esc / choice ◀─────┘
                    │  │
      field focused │  └── Esc (blur)
                    ▼
                 TYPING   (automatic insert: a text field has focus)
```

- **NORMAL**: mapped keys belong to Vim. Unmapped keys go to the page or view
  as they are.
- **TYPING**: a text field has focus (`ContentView.caretIn()` /
  `Tab.typing`). Everything goes into the field. Esc removes focus (on a page
  `document.activeElement.blur()`, in native views `makeFirstResponder(nil)`)
  and returns to NORMAL. In suggestion lists ⌃J/⌃K/⌃N/⌃P work in this mode too.
- **INSERT** (`i`): every key goes to the page until Esc. This is how Gmail's
  and GitHub's own shortcuts become available.
- **HINT**: hints are shown. Letters filter, Esc cancels and ⌫ removes the
  last character.
- **Find** (`/`) uses the existing FindBar (`browser.openFind()`), so it
  needs no mode of its own.

⌘ combinations are never touched in any mode. Every existing shortcut works
as before.

The mode badge (`-- INSERT --`, `-- HINT --`, a sequence in progress such as
`g`) is a small SwiftUI overlay in the window's bottom right corner. It isn't
shown in NORMAL.

## 4. Architecture

### 4.1 One hook, no new monitors

Every key in a browser window already goes through `ContentView.take(_:)`
(App.swift:1933) before WebKit, SwiftUI and the menus. The hook is added
there, after modals and sheets are skipped and before the ⌘ switch:

```swift
if prefs.vimKeys, let handled = vim.take(event, surface: vimSurface()), handled { return nil }
```

With `prefs.vimKeys` off, nothing else runs. Separate monitors have hooks of
their own: `Little.swift:256` (small windows), `Launcher.swift:242` and
`LinkChooserPanel.swift:225`. The same one-line call is added to them.

### 4.2 New files

| File | Responsibility |
|---|---|
| `Vim.swift` | `VimKeys`: mode, sequence buffer (`gg`, `yy`, `gt`), timeout, mapping table, running commands. Pure logic, so it can be unit tested without windows. |
| `VimMap.swift` | Parsing the mappings (`map`/`unmap`/`unmapAll`, comments `"` and `#`), Vimium's command names ↔ our own actions, errors with line numbers |
| `VimPage.swift` | Scripts run on the page: scrolling, hints, `gi`. Run on request in `Web.world`. |
| `VimSurface.swift` | The protocol for native views and the SwiftUI highlight modifier (4.5) |
| `VimBadge.swift` | The mode badge and the `?` help window |

Existing files only get wiring: the hook in `take()`,
`Preferences.vimKeys`, the Settings rows and the `VimList` wiring in the
panels. That keeps upstream's changes easy to merge into the fork.

### 4.3 Reading a key

- A key is `event.characters`, the character the layout produces. It
  includes ⇧ and ⌥, so on a Finnish keyboard ⇧7 → `/` and ⌥8 → `[`.
- With ⌘ held, Vim always passes the event on.
- ⌃ + letter is read through `KeyCombo`, as `<c-j>`.
- Special keys get their name from the keyCode (`<esc>`, `<cr>`, `<space>`,
  `<bs>`, `<tab>`), as `KeyCombo` already does (Shortcuts.swift:45).
- Dead keys (`¨`, `´`, `^`) wait for a combination. `^` only comes on the
  second press. This is accepted, and the user can map another key.
- Non-Latin layouts (Russian, Hebrew) are not part of v1. `KeyLayout`
  doesn't translate keys without modifiers (KeyLayout.swift:97). A plain
  version can be added to `KeyLayout` later.

### 4.4 Pages

Nothing permanent is injected into the page. Every command is one call:

- **Scrolling** (`j k h l d u gg G`): `callInSearch` runs a small function that
  scrolls the active scrollable element (the nearest scrollable ancestor of
  what was focused or clicked, otherwise the largest visible scrollable
  element, otherwise the window). It is based on `PageScripts.scroll`
  (PageHands.swift:386). A held `j` repeats as `isARepeat` events, and the
  scrolling is smooth (`behavior: 'smooth'` only on the first press).
- **Hints** (`f F`): one call collects the candidates (`PageScripts.helpers`'
  `SEL` + `visible()`) and draws the labels into a closed shadow root at the
  same z-index as the ⇧⌘H mode (Curtain.swift:425). Swift keeps the hint
  state, and each letter is one `callInSearch('filter', …)`. The choice is
  clicked with a real mouse click through `PageHands.click` (PageHands.swift:409),
  so the page sees a genuine click and zoom works. `F` opens the link in a
  background tab through its `href`. Frames: the main frame and same-origin
  iframes in v1, cross-origin ones later (#160's frame code is the model).
- **`gi`**: focuses the first visible editable field. `Forms.swift`'s
  `focusin` switches the mode to TYPING by itself.
- **Detecting insert**: `Tab.typing` (Forms.swift:56) already exists, and it
  needs no new script.
- Pages where `Web.world` scripts don't run (PDF, extension pages):
  scrolling is done natively with scroll wheel events, and hints are
  skipped.

### 4.5 Native views

Settings, History, Downloads and Bookmarks are tabs in the main window
(InternalPages.swift). All of them are SwiftUI `ScrollView` + `LazyVStack`,
and none has a selection state. So one shared model is made:

The shared model is a class, `VimList` (Vim.swift), not a protocol: the view
owns it (`@StateObject`) and tells it what it has through closures.

```swift
@MainActor final class VimList: ObservableObject {
    var tab: Tab.ID?                      // the tab the view is in
    @Published var selected: String?      // the highlighted row, as its id
    var rows: () -> [String]              // the visible rows, in order
    var section: (Int) -> Void            // h / l
    var activate: (String) -> Bool        // Return on a row with no ordinary control (a fold, a page to open)
    var find: (() -> Void)?               // /, when the view has its own search field
    var openInNewTab: ((String) -> Void)? // O
    var address: (String) -> URL?         // yy
    var remove: ((String) -> Void)?       // dd; when set, d is the start of dd
}
```

The view registers the list with `browser.vim.register(_:)` when it appears,
and `letGo()` releases the closures when it goes. `VimKeys.list` is the list
of the tab in front. Rows are marked with `.vimRow(id, in: list)`. It draws
the highlight (a faint background and border in the accent colour, the same
in both themes) and passes a press to the row's controls as an environment
value (`\.vimPress`). Each row observes the list itself, so a key redraws
only two rows rather than the whole panel. Rows drawn deep down (the bookmark
tree) read the list from the environment (`\.vimList`, `.vimRow(id)`). A
control listens for it with `.onVimPress { … }`: a `Switch` flips, a
`Segmented` and `Pictures` move to the next option, a `Pill` presses itself.
Only the first control in a row takes the press, so on a row with two
buttons Return doesn't press both. The view scrolls the selected row into
sight with a `ScrollViewReader`.

Commands that scroll the page go through the list: `j/k` a row, `d/u` five
rows, `gg/G` the first and last, `h/l` a section. When a section has no rows
(Extensions, AI, What's New), `j/k` scroll it as before. `/` is the page's
own search (`Browser.openFind`, the same as ⌘F).

`VimKeys` asks `vimSurface()` which view is on top, in this order:
dialog/sheet → popover → ⌘K / address field → tab list (if focused) →
internal page → web page.

| View | Keys |
|---|---|
| **Settings** | `j/k` row, `h/l` section, `gg/G`, `/` the search field (the existing ⌘F), `<cr>`/`<space>` (`<space>` only when it isn't the leader, section 11.2) flips a switch or opens a choice, `Esc` clears the selection. In Vim mode the search field doesn't take the keys as Settings opens; Return in the search field gives the keys back at the first row found. The Advanced fold is a row of its own. In a setting with several rows, each row is a row of its own. |
| **History, Downloads, Bookmarks** | `j/k`, `u` five rows up, `gg/G`, `/` search, `<cr>` opens in this tab, `O` opens in a new tab, `yy` copies the address, `dd` removes (a bookmark folder with something in it asks first), `h/l` closes/opens a folder or goes into a folder and back out (Bookmarks). In lists that can remove, `d` is the start of `dd` and no longer half a page. In Downloads, `<cr>` opens the file (one under way is paused, resumed or tried again), `O` shows it in the Finder, `dd` removes it from the list (the file stays) or cancels one under way. In Vim mode the search field doesn't take the keys as the view opens. |
| **Tab list** (sidebar or top row) | `gs` moves the keys into the list (the page's tab highlighted, `-- TABS --` in the mode badge, a hidden sidebar slides out), then `j/k` (in the top row also `h/l`), `gg/G` to the ends, `<cr>`/`<space>` selects, `x` or `dd` closes, `p` pins/unpins, `yy` copies the address, `Esc` goes back to the page. In the sidebar `h`/`l` change the space, and the highlight moves to the new space's tab in front (section 10). Any other key leaves the list and works as usual. The order is the drawing order: in the sidebar pinned tiles, pinned rows (the contents of a folded folder left out), groups and the rest (`VimKeys.tabOrder`). |
| **⌘K and the address field** | ⌃J/⌃K/⌃N/⌃P → `browser.walk(±1)`, letters type as usual |
| **Tab switcher (⌃Tab)** | `h/j/k/l` with the same held key (⌃) as the arrows (`TabSwitcher.move`) |
| **Popovers** (site card, downloads popover) | `j/k` rows, `<cr>`/`<space>` presses the row or flips its switch, `Esc` closes. The cards don't take the keyboard, so they lend their list to the main window's hook with `VimKeys.lend` for as long as they are open. The site card is usually open while the address is being edited, when letters belong to the address: then `⌃J/⌃K` (`⌃N/⌃P`) walk the rows and Return presses the selected one. On the Zoom row `h/l` zoom out and in, Return resets the size; `l` opens the connection and permissions view, `h` comes back. The downloads popover gets the same keys as the Downloads page (`O`, `yy`, `dd`). |
| **Dialogs** (NSAlert, sheets) | `j/l` light the next button and `k/h` the previous one (in reading order: top to bottom, left to right), Return presses the lit one, `Esc` cancels as before. Return is moved with the buttons' `keyEquivalent`, so the highlight is the system's own default button. A dialog with the caret in a field or with a list (open and save panels) keeps its keys (`VimDialog`). |

## 5. Commands (v1)

The names are Vimium's, so the `map` lines of a Vimium configuration can be
pasted as they are.

**Basic**

| Key | Vimium command | Implementation |
|---|---|---|
| `j` `k` | scrollDown / scrollUp | VimPage scroll, 60 pt |
| `h` `l` | scrollLeft / scrollRight | VimPage scroll |
| `d` `u` | scrollPageDown / scrollPageUp | half the view |
| `gg` `G` | scrollToTop / scrollToBottom | |
| `f` `F` | LinkHints.activateMode / activateModeToOpenInNewTab | VimPage hints |
| `K` `gt` | nextTab | `browser.step(1)` |
| `J` `gT` | previousTab | `browser.step(-1)` |
| | | Tabs in the sidebar: `J` the tab below (nextTab) and `K` the one above (previousTab), like j/k in Vim. `gt`/`gT` don't change. |
| `g0` `g$` | firstTab / lastTab | `browser.select(index:)` |
| `x` | removeTab | `browser.closeFront()` |
| `X` | restoreTab | `browser.reopen()` |
| `t` | createTab | `browser.launch()` |
| `yt` | duplicateTab | `browser.duplicate()` |
| `H` `L` | goBack / goForward | `browser.back()` / `forward()` |
| `r` | reload | `browser.reload()` |
| `/` | enterFindMode | `browser.openFind()` |
| `n` `N` | performFind / performBackwardsFind | `browser.look(forward:)` |
| `yy` | copyCurrentUrl | `browser.copyAddress()` |
| `gi` | focusInput | VimPage |
| `i` | enterInsertMode | INSERT |
| `?` | showHelp | VimBadge: the current mapping, grouped |
| `gs` | *(own)* focusTabList | focus on the tab list (`VimKeys.tabCursor`) |
| `p` (in the list only) | togglePinTab | pins or unpins the tab highlighted in the list |
| `gn` `gp` | *(own)* nextSpace / previousSpace | `browser.stepSpace(±1)` (section 10) |
| `<leader>s` | *(own)* spaceMenu | spaces and their tabs behind letters (section 11) |
| `<leader>t` | *(own)* tabMenu | this space's tabs (section 11) |
| `<leader><leader>` | visitPreviousTab | the previous tab, even in another space (section 11) |
| `:` | *(own)* enterCommandMode | a command line in the address field (section 12) |

**Opening**

| Key | Vimium command | Implementation |
|---|---|---|
| `o` | Vomnibar.activate | `browser.edit()` (⌘L): the address selected, typing replaces it |
| `O` | Vomnibar.activateInNewTab | `browser.launch()` (⌘T) |
| `b` `B` | Vomnibar.activateBookmarks(InNewTab) | `browser.openBookmarksField(newTab:)`: an empty field that offers bookmarks only |
| `T` | Vomnibar.activateTabSelection | `browser.summon()` (⌘K) |
| `ge` `gE` | Vomnibar.activateEditUrl(InNewTab) | `browser.editAddress(newTab:)`: the current address, the caret after it |
| ⌃J ⌃N / ⌃K ⌃P | *(Vimium's list keys)* | `browser.walk(±1)`, when the caret is in the address field and the list is showing; with no list ⌃K stays the field's (deletes to the end of the line) |

The bookmarks field (`b`/`B`) belongs to the tab it was opened in, because a
blank tab's field shows without the `editing` state. Before two letters,
bookmarks come in the order they were saved (one letter narrows to the start
of a word of the name or of the address), after that by the address field's
own search. The first row is selected from the start, so Return opens it, and
one Esc closes the field (elsewhere Search's Esc first lets go of the
selected row).

The sequence timeout is 1 s. `g` stays visible in the mode badge until the
sequence completes or the timeout runs out.

## 6. Settings

Settings › Keyboard & Mouse, a new group **Vim keys**:

- **Vim keys** – a switch, off by default (`Preferences.vimKeys`)
- **Link hint characters** – a text field, default `sadfjklewcmpgh` (shown only when the switch is on)
- **Custom key mappings** – a multi-line field, errors with their line numbers under the field
  ```
  " Vimium-compatible
  map <c-d> scrollPageDown
  unmap x
  ```
- **Show all keys** – opens the `?` help
- **Show all commands** – opens the `?` help's list of commands (section 13.2)

Mappings (`VimMappings`, `Preferences.vimMappings`, key `vim.maps`) are read
as they are typed. `let mapleader = ","` changes the leader (section 11.7):
each line changes what the lines before it set (`unmapAll` clears everything
up to that point), a line that isn't understood is shown under the field with
its number, and the other lines still count. A command's name is read even
with the wrong capitals. Vimium's options (`count=3`), `<a-…>` and `<m-…>`,
and `<esc>` are errors. Mappings go on top of the lists' and the sidebar's
defaults (`d` → `dd` in lists). `togglePinTab` pins the tab in front, and in
the tab list (`gs`) the highlighted one. Return on the Edit row puts the
caret in the field, Esc gives the keys back.

Each row gets a `SettingsItem` (SettingsIndex.swift), so that the Settings
search finds them. Plus a CHANGELOG line under Unreleased.

## 7. Testing

- **Unit tests** (`Tests/SearchTests/VimTests.swift`, `swift test`): sequences
  and the timeout, mode transitions, the mapping parser (errors and
  `unmapAll`), the Finnish layout's characters (`/` from ⇧7, `[` from ⌥8)
  with synthetic `NSEvent`s.
- **Probe tests** (`Tests/vim_*.py`, run against the built app like the
  others): with the switch off nothing happens; scrolling; hints and
  choosing; tab commands; insert mode in a field and Esc; ⌘ keys untouched;
  j/k in Settings; `dd` in History.
- By hand: Gmail, GitHub, YouTube, Google Docs (contenteditable), PDF and
  Split View (commands go to the outlined pane).

## 8. Risks and open questions

1. **Upstream won't take this** (ROADMAP: not planned). The work stays in the
   fork. Changes are kept in their own files so that `git merge upstream/main`
   stays painless.
2. **`gs` for focusing the tab list** is our own invention, because Vimium has
   nothing like it. The alternative is `T` (⌘K) as the only way to pick a tab
   from the keyboard.
3. **A SwiftUI highlight without real focus** isn't visible to VoiceOver. That
   is an accepted choice, but `accessibilityAddTraits(.isSelected)` is added
   anyway.
4. **Cross-origin iframes and closed shadow roots** are missing from v1's hints.
5. **Vim always wins:** in Gmail `j/k` scroll instead of moving in the message
   list, unless the user presses `i`. If this starts to get in the way, a
   per-site exclusion is easy to add later.
6. **The site card doesn't take the keyboard.** Solved by lending the card's
   list to the main window's hook (`VimKeys.lend`). Since the address is
   usually being edited while the card is open, the rows are then walked with
   ⌃J/⌃K.

## 9. Steps

Each step is a PR of its own to `dmuko/Wim`, and each leaves the app working
with the switch off.

| # | PR | Contents |
|---|---|---|
| 1 | Spec | This document |
| 2 | Core | `Vim.swift`, the hook in `take()`, the switch, the mode badge, scrolling, tab, history and find commands, `yy`, `r`, `i`/Esc, `?`. Unit and probe tests. |
| 3 | Hints | `f` `F` `gi`, the hint characters setting |
| 4 | Opening | `o O b B T ge gE`, ⌃J/⌃K/⌃N/⌃P in suggestion lists |
| 5 | Native frame + Settings | `VimList`, `.vimRow`, the Settings page |
| 6 | Panels | History, Downloads, Bookmarks |
| 7 | Tabs and popovers | `gs`, the tab list, the ⌃Tab switcher, the site card, the downloads popover, dialogs |
| 8 | Mappings | The `map`/`unmap` field, Vimium names |
| 9 | Spaces | `gn`/`gp`, `h`/`l` in the tab list (section 10) |
| 10 | Leader | `<leader>`, the which-key hint, the `<leader> s` and `<leader> t` menus, `<leader><leader>` (section 11) |
| 11 | Command line | `:`, command mode in the address field, Tab completion, parameter hints, own commands, Vim and menu commands by name, command history (section 12) |
| 12 | `:set` | Every setting by name, completing values, `:settings <setting>`, a coverage test (section 12.6) |
| 13 | `:map` and `:unmap` | Lines into the mappings field from the command line (section 12.11) |

## 10. Spaces (step 9)

Status: **approved** · 2026-11-29 · decisions in section 10.5

Today you get from one space to another with ⌃1–⌃9, a swipe, and the
Settings › Shortcuts › Next/Previous Space commands, which have no default
key. Vim keys can't change the space at all. This step adds two commands and
gives the tab list's `h`/`l` a new job.

### 10.1 Commands

| Key | Command | Implementation |
|---|---|---|
| `gn` | *(own)* nextSpace | `browser.stepSpace(1)` |
| `gp` | *(own)* previousSpace | `browser.stepSpace(-1)` |

- Vimium has no spaces, so the names are Search's own, like `focusTabList`.
  They can be mapped (`map <c-l> nextSpace`).
- `stepSpace` is the same as Next/Previous Space: the order is the space
  menu's, it stops at the ends as a swipe does, and with profiles in one
  window every profile's spaces are included. The change slides in as with
  ⌃1–⌃9 (`goToSpace`), and Reduce Motion changes at once.
- With spaces off (`prefs.usesSpaces`), `gn`/`gp` do nothing. The key is still
  eaten, so that `n` isn't left to the page.
- Neither the `g` defaults (`gg gt gT g0 g$ gi ge gE gs`) nor Vimium's
  defaults have `gn` or `gp`, so there are no conflicts.
- In the help (`?`) the commands are in the Tabs group: "Next space" and
  "Previous space".
- Held down, the commands don't repeat, because each change slides.

**A fix along the way:** a repeat of a sequence's last key now runs that key
alone. With the `n` of `gn` held down, the repeats would run `performFind`,
because `n` repeats. For the same reason a held `gt` doesn't repeat as
`nextTab`. With the fix, `VimKeys` remembers the key that completed the
sequence. An `isARepeat` of the same keyCode repeats the sequence's command
if that command repeats (`gt`), and is eaten otherwise (`gn`).

### 10.2 The tab list (`gs`)

**In the sidebar** `h` goes to the previous space and `l` to the next. The
direction is the same as the spaces' order and the swipe. Right now `h`/`l`
walk the list like `k`/`j`, but in the sidebar that's redundant, because
`j`/`k` already do the same.

- The keys stay in the list: after the change, the highlight is on the new
  space's tab in front (in Split View, on the first of the pair). It is done
  entirely in `Vim.swift`: `VimKeys` subscribes to `browser.$spaceID`, and when
  the space changes while `tabCursor.id` is set, the highlight moves to
  `tabOrder`'s tab in front, or to the first. If an empty space has no rows at
  all, the list is closed.
- During the slide the new space's rows are drawn for looking at only
  (`vimTab(live: false)`), so the highlight shows only once the space has
  settled. During the slide (`spaceComing != nil`) `j/k/gg/G/x/p/Return` do
  nothing, so they don't hit the outgoing space's tabs. `h`/`l` work, and
  `stepSpace` already counts from `spaceComing`.
- A folded sidebar stays out (`peekedForTabs`) and tucks away again only when
  the keys leave the list.
- `gn`/`gp` work in the list the same as `h`/`l` and don't close the list.
- At the ends nothing happens. With spaces off, `h`/`l` walk the list as
  before.
- With profiles in one window, when `h`/`l` crosses a profile's boundary the
  window changes (`Browsers.join`). The state is owned by the per-window
  `VimKeys`, so the old window's list is closed and the new window's
  `VimKeys` opens its list (`enterTabs`). This is the only uncertain part of
  the implementation. If the handover doesn't work cleanly, in v1 the list is
  closed at a profile boundary.

**In the top row** `h`/`l` still walk the tabs, because the row runs left to
right. There, `gn`/`gp` change the space, and they don't close the list.

The commands go through `walkTabs` as now. `scrollLeft`/`scrollRight` mean
changing the space in the sidebar, so `unmap h` also takes the list's `h`,
just as `unmap j` already takes the list's `j`.

### 10.3 Changes

- `Vim.swift`: `nextSpace`/`previousSpace` (`VimCommand`, defaults, help
  text, group), the sidebar branch of `walkTabs`, the `$spaceID`
  subscription, the block during the slide and the sequence repeat fix.
- `docs/VIM.md`: the command table (section 5) and the tab list's row (4.5).
- `CHANGELOG.md`: a line under Unreleased.
- No other files need changes.

### 10.4 Tests

- **VimTests**: `gn`/`gp` in the defaults in both layouts and mappable by
  name. The repeat fix: `g`,`n` and then a repeat of `n` doesn't give
  `performFind`, and `g`,`t` and a repeat of `t` gives `nextTab`.
- **vim_keys.py** (two spaces, bench `spaces`/`space`): `gn` goes to the next
  and `gp` back. In the last space `gn` does nothing. With spaces off, `gn`
  neither changes the tab nor finds. In the sidebar, `gs` and `l`: the space
  changes, `tabCursor` is on the new space's tab in front and the list stays
  open. `h` goes back, and Esc closes the list. In the top row, `gs` and `l`
  move a tab forward as before. A held `gn` doesn't run a find.

### 10.5 Decisions

1. **The top row's `h`/`l`** stay with the tabs. In the tab list, `gn`/`gp`
   change the space in the top row.
2. **`gn`/`gp`** are the default keys. `g]`/`g[` and `]s`/`[s` were rejected,
   because `[` and `]` need ⌥ on a Finnish keyboard.
3. **`g1`–`g9`** (straight to a given space) are left out. ⌃1–⌃9 is enough
   for that.

## 11. Leader (step 10)

Status: **implemented** · 2026-11-29 · branch `vim-leader` ·
decisions from the interview in section 11.8

As in Vim, one key, the leader, starts sequences of their own. The default is
Space. The first commands change the space and the tab from a menu in which
every row is behind one or two home-row letters:

```
<leader> s      spaces in the panel
   j            space "Work" comes in (sliding), its tabs in the panel
   f            tab "Linear" is selected, the panel closes
```

### 11.1 Commands

| Key | Command | Implementation |
|---|---|---|
| `<leader>s` | *(own)* spaceMenu | the space menu (11.3) |
| `<leader>t` | *(own)* tabMenu | this space's tab menu (11.3) |
| `<leader><leader>` | visitPreviousTab | the previous tab, even in another space (11.5) |

- `visitPreviousTab` is Vimium's name (there it is `^`, which is a dead key on
  a Finnish keyboard, so it isn't taken as the default). `spaceMenu` and
  `tabMenu` are Search's own, like `focusTabList`.
- In the help (`?`) the commands are in the Tabs group. The leader is written
  in the help as it is: Space as `␣` (`␣s`, `␣␣`), a comma as `,s`.
- With spaces off (`prefs.usesSpaces`), `<leader>s` opens the tab menu
  straight away, because there is only one space.

### 11.2 The leader key

- **Space is now read as a Vim key.** `VimKeys.name(of:)` returns the name
  `<space>` for Space (keyCode 49, no modifiers). When `<space>` doesn't start
  any mapping, `feed` returns `.pass` and Space scrolls the page as before. If
  the leader is changed to, say, `,`, Space works everywhere as it does now.
- **The leader wins everywhere in NORMAL**: on web pages, in Settings,
  History, Downloads, Bookmarks and the `gs` tab list. In lists and in `gs`,
  Space no longer presses the row if `<space>` starts any mapping; Return
  presses as before. The check is made from the map
  (`map.keys.contains { $0.hasPrefix("<space>") }`), so `unmap` lines give
  Space back as the rows' presser.
- In a field (TYPING), in `i` mode, during hints and in dialogs
  (`VimDialog`), Space is unchanged.
- **The leader doesn't expire.** The sequence's 1-second timeout (`expire()`)
  doesn't apply to a sequence that starts with the leader: it waits for the
  next key or Esc. Repeats of a held leader (`isARepeat`) are eaten.
- In the mode badge, a leader in progress shows like `g`: `␣`.

### 11.3 Menus

The menu is a new state, `VimKeys.menu: VimMenu?` (`@Published`), in the same
way as `hinting`. While a menu is open, every key is its:

| Key | In the space menu | In the tab menu |
|---|---|---|
| a label's letter | changes to the space and opens its tabs | selects the tab and closes the menu |
| the 1st letter of a two-letter label | narrows to the rows whose label starts with it | the same |
| `⌫` | removes the letter typed | the letter, or when empty, back to the space menu (the space doesn't change back) |
| `<cr>` | the current space's tabs | closes the menu |
| `<esc>` | closes the menu | closes the menu; the space has already changed, so you are on its tab in front |
| a ⌘ combination | closes the menu and goes on | the same |
| anything else | nothing | nothing |

**The space menu** lists `everySpace` in the same order as `gn`/`gp` and
⌃1–⌃9. With profiles in one window, the profile's name is a small heading
above its group. A row has its label, the space's icon in its colour
(`Space.symbol`, `tint`), its name and the number of tabs. The current space
is highlighted. The current space's letter opens its tabs straight away.

**Picking a space changes the space at once** (`browser.goToSpace`, which
slides as ⌃1–⌃9 do; another profile's space goes through `switchSpace(to:)`
and `Browsers.join`). The panel turns into the tab menu right away, and its
rows fill in once the space has settled. It uses the same
`browser.$spaceID` subscription as `relight()`. Letters pressed during the
slide wait in `typed` and are filtered when the rows arrive, as with hints
before they are drawn. When a profile boundary is crossed, the menu moves to
the new window's `VimKeys` the same way `stepSpace` moves the `gs` list.

**The tab menu** lists the space's tabs in `VimKeys.tabOrder`'s order, that is
like the `gs` list and the sidebar: pinned tiles, pinned rows (the contents
of a folded folder left out), groups and the rest. A Split View pair is one
row, by the first page of the pair. A row has its label, favicon and title.
The tab in front is highlighted. Picking is `browser.select(tab)`. In an empty
space the panel says "No tabs", and Esc closes it.

### 11.4 Labels

The letters are `jfkdlsöahg` by default: index fingers first, then the middle,
ring and little fingers, finally g and h. The first row is always `j`.

Hints' `VimKeys.labels` sorts the labels alphabetically, so the menus get their
own `VimMenu.labels(count:letters:)`, which keeps the order:

- Up to 10 rows: each gets one letter, in order.
- Over 10 rows: as many of the first rows as possible get one letter, and the
  remaining letters start two-letter labels (`g` → `gj gf gk …`). For 11 rows
  that means nine single letters and the two labels `gj gf`. Labels stay
  prefix-free. Two letters fit 100 rows, and beyond that the same repeats
  with three.
- Once the first letter has been typed, the rows it doesn't fit dim, and the
  typed part of a label shows dimmer.

`ö` is read as a character from `event.characters` like the others.

### 11.5 The previous tab (`<leader><leader>`)

`VimKeys` remembers the last two tabs in front with their spaces, as
(space, tab) pairs. They are updated when `browser.$activeID` or `$spaceID`
changes and the slide has settled. The second pair is the target:

- The same space: `browser.select(tab)`.
- Another space: `goToSpace`, and once settled `select(tab)`.
- A closed tab or a removed space: nothing, and
  `browser.announce("No previous tab")`.

The ⌃Tab switcher's `recentIDs` won't do, because it only exists while the
switcher is in use, and it is per space.

### 11.6 The which-key hint

When a sequence starts with the leader and the next key doesn't come within
0.4 seconds, the panel shows what can follow: every key in the map that
starts with what was typed (`s  Spaces`, `t  Tabs in this space`,
`␣  Previous tab`, the user's own `<leader>` mappings with their command's
`title`). When a key that opens a menu is pressed during the hint, the same
panel turns into the menu. A quick `␣ s` never flashes the hint at all.

No hint is made for `g` sequences at this step. The same mechanism suits them
later.

### 11.7 Mappings

The leader is set in the mappings field with Vim's line:

```
let mapleader = ","
let mapleader = "<space>"
let mapleader = " "
map <leader>x removeTab
map <leader>b Vomnibar.activateBookmarks
unmap <leader><leader>
```

- `VimMappings.Change` gets the case `.leader(String)`. One character,
  `<space>` or `<c-x>` is accepted. ⌥ and ⌘ keys and `<esc>` are errors as now.
  Quotes are required, as in Vim.
- `check()` accepts the new names `<leader>` and `<space>`.
- `applied(to:)` replaces `<leader>` with the leader, the defaults included
  (`<leader>s` → `<space>s`). The map's keys are already strings, and
  `VimSequence.feed` compares prefixes as strings, so `<space>` + `s` works
  without changes to the sequence.
- **A departure from Vim:** in Vim, `mapleader` only affects the lines that
  come after it. Here the last `let mapleader` applies to every `<leader>` key,
  the defaults and earlier lines included. That way the order of the lines
  doesn't matter, and the defaults' leader never goes stale.
- The line `let mapleader = ","` is added to the mappings field's placeholder.
  "leader" and "which-key" go into `SettingsIndex`'s words.

### 11.8 Decisions from the interview

| Question | Decision |
|---|---|
| The menu's look | A which-key panel at the bottom centre of the page. Works the same with the sidebar, the top row and a folded sidebar. |
| Conflicts over Space | The leader wins everywhere in NORMAL. In lists a row is pressed with Return, and Space's page scrolling is lost (`d`/`u` remain). |
| Labels | The strongest fingers first: `jfkdlsöahg` |
| Picking a space | The space changes at once, and the tabs follow. Esc leaves you on the new space's tab in front. |
| A long list | Two-letter labels |
| Extra commands in v1 | `<leader>t`, `<leader><leader>`, the which-key hint and `map <leader>…` |
| Setting the leader | The mapping line `let mapleader = "…"`, default `<space>`. No settings row of its own. |
| The tab list's contents | Like the `gs` list (`tabOrder`) |
| Profiles in one window | Every profile's spaces, grouped by profile |
| Timing | The hint after 0.4 s, the leader doesn't expire. Open menus always wait. |

### 11.9 Changes

- **`VimMenu.swift`** (new): `VimMenu` (state: the kind `.spaces` / `.tabs(UUID)`,
  rows, labels, `typed`), `labels(count:letters:)`, the panel's SwiftUI view
  and the which-key hint's view.
- **`Vim.swift`**: `<space>` among the names, three commands (`VimCommand`,
  defaults, `title`, group), skipping the timeout for the leader, the
  condition for Space's press in lists and in `tabKey`, the menu's keys in
  `take()` before the `inserting` check (as with hints), the memory of the
  previous tab, `VimLayer` draws the panel.
- **`VimMappings`** (Vim.swift): `let mapleader`, `<leader>` and `<space>`.
- **`SettingsIndex.swift`**: search words.
- `docs/VIM.md` sections 5 and 6, `CHANGELOG.md` Unreleased.

### 11.10 Tests

- **VimTests**: `name(of:)` gives `<space>` for Space. Without a leader
  mapping, Space goes as `.pass`. `let mapleader` lines (`","`, `"<space>"`,
  `" "`) and errors (`"<a-x>"`, no quotes). `<leader>` changes in the defaults
  and in one's own lines, the last `let mapleader` wins. `<space>s` →
  `spaceMenu` with no timeout. `labels`: the order `j f k …`, 11 rows →
  9 + `gj gf`, 100 rows with two letters, prefix-freedom.
- **VimTests**, also: the leader waits over a second and shows what can
  follow, a held leader isn't `<leader><leader>`, Space doesn't press a list
  row as the leader but does when the leader is `,`. Space menu → tab menu →
  ⌫ back → picking a tab, `␣t`, ⌘ closes. `␣␣` in the same space and back
  from another space.
- **vim_keys.py** (two spaces, bench `spaces`/`space`): Space is the leader and
  what can follow shows. `␣s` lists the spaces (`j`, `f`), `f` changes the
  space and lists its tabs, `j` selects a tab. `␣t` and Esc. `␣␣` goes back to
  the previous tab in another space. `let mapleader = ","`: Space goes to the
  page and `,s` opens the menu.

### 11.11 Open questions

1. **Changing the labels.** In v1 `jfkdlsöahg` is fixed. If it should be
   changeable, the most natural way is another `let` line
   (`let menukeys = "…"`) in the mappings field.
2. **Space scrolling on web pages** is lost by default. If it is missed,
   `map <s-space> scrollPageDown` would need `<s-…>` names, which the mappings
   don't know yet.
3. **Pages' own Space** (YouTube's pause, say) now works only in `i` mode, like
   Vim's other keys (section 8.5).

## 12. Command mode (steps 11 and 12)

Status: **implemented** · 2026-11-29 · branches `vim-command-spec`, `vim-command` and `vim-set` ·
decisions from the interview in section 12.9

As in Vim and Vieb, `:` opens a command line. No separate line is made at the
bottom of the window: the command line is the same field as ⌘T's and ⌘L's, in
a new mode, in the same way as ⌘K's switcher and `b`'s bookmarks field. The
list under the field shows completions, and above it is a parameter hint.

```
:tabn⇥            →  :tabnew␣          (one candidate: it completes, with a space after)
:tabnew git⇥      →  :tabnew github.com/dmuko/Wim   (the address field's own suggestions)
:b lin⇥           →  :buffer Linear    (open tabs, as in ⌘K)
:set vim.h⇥       →  :set vim.hints=   (the hint shows the current value and an explanation)
```

### 12.1 Opening and closing

- **`:` in NORMAL** runs a new command, `enterCommandMode` (mappable,
  `map ö enterCommandMode`). The field rises over the page as with ⌘L, but
  empty. On a Finnish keyboard `:` is ⇧. and is read as the typed character
  like the others (4.3).
- **`:` as the first character in a field** switches any address field
  (⌘T, ⌘L, a blank tab's field, the address line) into command mode. The `:`
  doesn't stay in the field; it becomes a chip at the start of the field
  (12.2). In ⌘K's switcher and in the bookmarks field `:` types as an
  ordinary character.
- Both work only while Vim keys are on (`prefs.vimKeys`). An address never
  starts with `:`, so with the switch off the field works as before.
- **Esc** closes the command line, even when there is text in the field (as
  in Vim). A blank tab's field goes back to being an address field.
- **⌫ in an empty field** removes the `:` chip and brings back the ordinary
  address field, the way ⌫ now removes the site search chip (`siteChip`).
- **⌘ keys** (⌘T, ⌘L, ⌘K) switch the field to their own mode, as
  `bookmarksField` does now.

### 12.2 The field

- `Browser` gets `@Published var commanding = false`, in the same way as
  `summoning`. It resets along with `editing` (`didSet`), and `edit()`,
  `launch()` and `summon()` reset it as they do `bookmarksField`.
- At the start of the field is a `:` chip (`CommandChip`) in the site search
  chip's place and with the same drawing, in the address line too. The
  placeholder is "Command", and VoiceOver reads the field's name as "Command
  line". `FieldMode` didn't get a new case, because it is read elsewhere to
  tell ⌘T from ⌘L.
- `commanding` belongs to the tab (`commandLine: Tab.ID?`), like
  `bookmarksField`, because a blank tab's field shows without `editing`.
- `guess()` gets a branch before `onlyBookmarks`: `offers`, the parameter hint
  (`typing.hint`) and the note (`typing.commandNote`) come from
  `VimCommandLine.answer(_:in:)`. The search engine isn't asked anything:
  `:open`'s and `:tabnew`'s addresses come from the address field's own places
  (`placeOffers`).
- `submit()` gets a branch at the start: `VimCommandLine.run(typed, in:)`.
  Return always runs what the field says. A list row is already in the field,
  because Tab and the arrows write it there (12.3).
- An error (an unknown command, a missing or wrong parameter): the field
  shakes (`refusals += 1`), and the message shows in the list's place (the
  same place as `switcherNote`): "Not a command: foo", "set: vim.keys is on
  or off". The field stays open with its text, so it can be corrected. This
  departs from Vim, which closes the line.
- A successful command closes the field and saves the line in the history
  (12.5). A command that opens a view of its own (`:open` with no address,
  `:help`) takes care of the field itself.

### 12.3 Completion (Vim's wildmenu)

The list shows the candidates all the time for the word the caret is in: the
command's name or a parameter.

| Key | Action |
|---|---|
| Tab | writes the next candidate into the field in place of the word and highlights its row; the first Tab takes the first |
| ⇧Tab | the previous candidate |
| ↓ ↑, ⌃J ⌃K, ⌃N ⌃P | the same as Tab and ⇧Tab |
| a character | goes on typing after the completed word, and the list is worked out again |
| a space | accepts the word; the list changes to the next parameter's candidates |
| Return | runs the field's line |

- **One candidate:** Tab completes it and adds a space after it, if the
  command takes a parameter. `:tabn⇥` → `:tabnew␣`.
- Cycling goes from the end of the list back to the start. When a character
  is typed while cycling, the cycling stops and the candidates are worked out
  from the field's text.
- The Tab key already goes through `App.swift`'s hook
  (`browser.walk(±1)`, App.swift:2183), and so do the arrows and ⌃J/⌃K. In
  command mode `walk` calls `browser.completeCommand(±1)`, which writes the
  candidate into the field through `completed`, as with ⌘L's address
  (`want != synced`). While cycling, `typed` is written past `guess()`, so the
  list stays. When there are no candidates, Tab stays in the field.
- Clicking a row writes it into the field, like Tab.
- The grey ending (`ending`) isn't used in command mode, so that Tab always
  does the same thing.
- **Command names** are matched from the start of the name and its short
  names (`tab` → `tabnew`, `tabnext`, `close` by its short name `tabclose`),
  then from the start of the title's words (`pin` → `togglePinTab`, "Pin or
  unpin the tab") and finally by the order of the letters
  (`Fuzzy.abbreviates`, `sctb` → `scrollToBottom`). The order of letters isn't
  used when some name starts with what was typed, because it finds half the
  menu. A row has the name, the title and the key (`⇧⌘R`, a Vim key such as
  `gt`).
- Return runs a name, a short name, or the only command whose name starts
  with what was typed, like Vim's `:tabc`.
- At most 10 candidates are shown, as in the bookmarks field.

### 12.4 Commands and parameter hints

The line is parsed: the first word is the command, the rest are parameters
separated by spaces. The last parameter takes the rest of the line, so
`:open hello world` searches for two words. No quotes are needed.

Once the command is recognised, a **parameter hint** appears above the list:
one line with the command's form, the parameter being typed highlighted
(accent colour, bold) and a short explanation.

```
tabnew [address]   Open a new tab, with an address or words to search for
       ^^^^^^^^^
```

For `:set` the hint also has the setting's current value and its
`SettingsItem.detail` (12.6).

There are three kinds of commands. They are in the same list, and if names
collide, the higher one wins.

**1. Own commands** with Vim's and Vieb's names. The short names are Vim's.

| Command | Short names | Parameter and completion | Implementation |
|---|---|---|---|
| `open {address}` | `o`, `e`, `edit` | the address field's own suggestions (`placeOffers`), the same as in ⌘L | `destination(for:)` and `goFromField` in this tab |
| `tabnew [address]` | `tabe`, `tabopen` | the same | a new tab; with no parameter `browser.launch()` |
| `buffer {tab}` | `b` | open tabs (`openPages(matching:)`, ⌘K's list); a number is the place in `tabOrder`, starting from 1 | `browser.select(tab)` |
| `close` | `q`, `quit`, `tabclose` | – | `browser.closeFront()` |
| `tabnext`, `tabprevious` | `tabn`, `tabp` | – | `browser.step(±1)` |
| `reload`, `back`, `forward` | `r` | – | like `r`, `H`, `L` |
| `space {space}` | – | spaces (`everySpace`), the profile's name on the row when profiles are in one window | `goToSpace` / `switchSpace(to:)` like `<leader>s` |
| `spacenew` | – | – | `browser.askForSpace()` |
| `pin` | – | – | pins or unpins the tab in front (`togglePinTab`) |
| `mute` | – | – | Stop Sound in Tab (`tabs.mute`) |
| `split` | `vsplit` | – | Tabs › Split Current Page (`tabs.split`) |
| `print`, `reader`, `devtools`, `pip`, `hide` | – | – | the menu commands `file.print`, `view.reader`, `view.inspector`, `view.float`, `view.hide` |
| `bookmarks`, `history`, `downloads` | – | – | the panels, like `AddressCommand` |
| `settings [page \| setting]` | – | Settings' pages by name, then settings by id (12.6) | opens Settings on the page or at the setting's row |
| `set {setting}[=value]` | `se` | section 12.6 | section 12.6 |
| `map [keys] [command]`, `unmap {keys}` | `nmap`, `nnoremap`, `nunmap` | mapped keys, then commands | section 12.11 |
| `help [command]` | `h` | commands | the `?` help; with a command, its form and explanation in the list's place, the field stays open and doesn't shake |

Every command acts on the tab in front, and in Split View on the outlined
pane, like the Vim keys.

**2. Vim keys' commands** by Vimium's names (`VimCommand.allCases`):
`:scrollToBottom`, `:LinkHints.activateMode`, `:nextSpace`. They have no
parameters. The name is read even with the wrong capitals, as in mappings.
The row shows the command's `title` and its current key after mapping.
`enterCommandMode` and `showHelp` are included, even though they open a view.

**3. Menu commands** (`Command.all`) by their id: `:view.reader`,
`:file.print`. They have no parameters. Only those `AddressCommand.offers`
already offers are available, that is the ones enabled in the menu. The id is
stable and doesn't change with the title, and completion finds a command by
the words of its title, so the id doesn't have to be typed. A few have short
names of their own: `print`, `reader`, `devtools`, `pip`, `hide`.

The commands are in the table `VimCommandLine.commands`. Each has a name,
short names, parameters (name, required or not, completion source), a title,
availability (`available(in:)`, like `AddressCommand`) and `run`.

### 12.5 History

- Successful lines are saved, at most 100, newest first, without consecutive
  repeats (`Store.settings`, key `vim.commandHistory`). Lines from a private
  tab aren't saved.
- **An empty command line** shows the latest lines in the list. Tab, ↓ or ⌃J
  writes a line into the field and Return runs it. This is the same as ⌘T's
  recent places (`recentInNewTab`).
- Once something has been typed into the field, the history lines that start
  with the same come under the completions, as a group of their own.

### 12.6 `:set` (step 12)

Status: **implemented** · 2026-11-29 · branch `vim-set`

Every row of Settings that has a control can be changed by name.

**The names** are the `SettingsItem.id`s: `vim.keys`, `tabs.layout`,
`window.glass`. They are already stable, because bench and
`Tests/settings_layout.py` use them. Completion first offers the settings
whose id starts with what was typed. If there are none, it searches by the
words of the title and `words` (`SettingsIndex.find`), so `:set vimium⇥` finds
`vim.keys`. With three letters Find matches half of Settings, so it isn't
used when some id starts with what was typed. A row has the id, the title,
the row's own icon and the current value ("Settings" on a `.settingsOnly`
row).

**The form** is Vim's:

| Line | Switch | Choice, number, text |
|---|---|---|
| `set name` | on | shows the value in the field |
| `set noname` | off | an error |
| `set name!`, `set invname` | flips | the next option, from the end back to the start |
| `set name?` | shows the value | shows the value |
| `set name=value`, `set name:value` | `on`/`off`/`true`/`false`/`yes`/`no`/`1`/`0` | the value, ignoring case |

- A setting's own name is read before the `no` and `inv` prefixes, so
  `notifications.ask` is a setting and not `no` + `tifications.ask`.
- **`set name&` (the default value) was left out.** Preferences reads its
  defaults only at launch, and they can't be had separately without side
  effects (`SyncDefault.settle`).
- **Several settings on one line** (`set a b=c`): all are checked before
  anything changes, so a line with an error changes nothing. A line that only
  asks (`set look? glyph?`) answers in the list's place
  (`glyph=letters  look=system`), and the field neither shakes nor closes.
- After `=` the list shows the values: `on` and `off` for a switch, for a
  choice the options by their names (`rawValue`) and titles (`title`), the
  current one marked "(now)". Tab on a choice's name writes `=` after it, on
  a switch's nothing.
- The parameter hint has the setting's title, its current value and what it
  takes: "Tabs show: letters, takes letters, icons". For a number the range
  ("0 to 1"), for page zoom Settings' steps ("50% to 300%, by 5").

**Implementation:** a new `VimSet.swift`, with the table
`VimSet.settings: [String: VimSetting]`. Each row is one `SettingsItem.id`.
`VimSetting` is a struct with a kind (`toggle`, `choice`, `number`, `text`,
`settingsOnly(reason)`), reading the value as a string, and parsing that
returns a change or nil:

```swift
"vim.keys": .toggle(\.vimKeys),
"tabs.layout": .choice(\.tabsLayout, glide: true),   // VimChoice: CaseIterable, String-raw, title
"window.glass.clear": .number(\.glassClear, 0...1),
"pageZoom": .percent(\.pageZoom, stops: Preferences.zooms),
"vim.hints": .text(\.vimHintCharacters),
"sites.keep": .toggle(\.keepsSignIns, inverted: true),
"icloud": .settingsOnly("Sync with iCloud is turned on and off in Settings"),
```

- The value is written **to the same Preferences property as Settings'
  control** (Settings.swift, `case "vim.keys": Switch(on: $prefs.vimKeys)`),
  so `didSet` takes care of saving and side effects the same way. Combined
  controls (`tabsLayout`, `sleepChoice`, `floatOwn`, `peekChoice`) are
  computed properties of Preferences and work the same way. When a control
  slides the window into a new shape (`withAnimation(Motion.glide)`),
  `glide: true` does the same.
- Choices without a type of their own: `tabs.newPlace` (`next`, `top`, `end`),
  `tabs.close.after` (`never`, `halfDay`, `day`, `week`, `month`) and
  `search.shift` (`off` and the search engines).
- `.settingsOnly`: rows that ask something, open a panel or are buttons (Sync
  with iCloud, the default browser, picking a folder, Bring things over,
  search keywords, Contacts, the clear buttons, the three-checkbox rows
  `helm.shown` and `foot.shown`). `:set icloud` opens Settings at its row and
  says why (`browser.announce`). On a line with other settings it is an
  error. Rows with no control (`.note`) and containers of several rows
  (`within`) aren't included.
- **Settings at a row:** `Browser.settingsRow` and a small hook in
  Settings.swift (`showAsked`): Find a setting gets the row's title, and the
  row is selected for the Vim keys (`vim.selected`). The same hook serves
  `:settings <setting>`, which opens any setting's row.
- A setting that has no effect right now (`SettingsIndex.applies`) is
  included, and the hint says "No effect while … is off".
- The table is written by hand, and Settings.swift's controls aren't touched.
  **A coverage test** (`VimSetTests.testEveryRowOfSettingsIsInTheTable`) keeps
  the table up to date: every `SettingsIndex` row with a control is in the
  table, if only as `.settingsOnly`, and the table has no names `SettingsIndex`
  doesn't know. When upstream adds a setting, the test fails and names the
  row. A second test checks that every choice's and switch's current value is
  among its values.

### 12.7 Changes

- **`VimCommandLine.swift`** (new): the parser (`read`), the commands (`own`,
  `vim`, `menus`, `commands(in:)`, `lookup`), completions and the parameter
  hint (`answer`), `prepare`, the history. The wildmenu's cycling is in
  `Browser.completeCommand`.
- **`VimSet.swift`** (new, step 12): `VimSetting`, `VimChoice`, the settings
  table, parsing `:set` (`read`, `prepare`), completion (`values`, `found`)
  and the hint (`detail`).
- **`Settings.swift`** (step 12): `showAsked`, which opens `settingsRow`'s
  row.
- **`Vim.swift`**: `enterCommandMode` (`VimCommand`, default `:`, `title`,
  group Opening), a Commands group in the help.
- **`Browser.swift`**: `commandLine`/`commanding`, `openCommandLine`,
  `enterCommandLine(with:)`, `leaveCommandLine`, `closeCommandLine`,
  `completeCommand(_:)`, branches in `guess()`, `submit()`, `take()`,
  `dismiss()` and `walk()`.
- **`Omnibox.swift`**: the `:` chip, the placeholder, the parameter hint's line
  above the list, `:` as the first character in `controlTextDidChange`, ⌫ in
  an empty field.
- **`History.swift`**: `Suggestion.Kind.line(shown:keys:symbol:)` for the
  command line's candidates, like `.command`.
- **`App.swift`**: Esc closes the command line in one press, and Tab stays in
  the field when there are no candidates.
- **`AddressLine.swift`**: the `:` chip in the address line's field.
- **`Bench.swift`**: `commanding`, `hint`, `hintLit` and `commandNote` in the
  `suggest` verb's state.
- **`FieldState`**: `@Published var hint: CommandHint?`.
- **`SettingsIndex.swift`**: the search words "command line", "command mode",
  "ex", "vieb" (step 12: ":set").
- `docs/VIM.md` sections 5 and 6, `CHANGELOG.md` Unreleased.

### 12.8 Tests

- **VimCommandLineTests** (step 11, a file of its own): parsing (command,
  parameters, the last takes the rest, extra spaces). Matching names: exact,
  short name, start, words, nothing. The order of the three sources and
  collisions. Wildmenu: Tab and ⇧Tab cycle, one candidate adds a space, a
  character stops the cycling. The parameter hint's highlighted parameter at
  every position. `:` at the start of the field only with Vim keys on.
  History: no repeats, the limit of 100, a private tab isn't saved.
- **VimTests** (step 12): `set x`, `nox`, `x!`, `x?`, `x=on`, `x&`, a choice's
  `x=value` and errors. Several settings on a line. **Coverage:** every
  `SettingsIndex.items` row with a control is in `VimSet.settings`, and the
  table has no names that aren't in `SettingsIndex`.
- **vim_command.py** (bench): `:` opens the command line over the page, `tabn`
  and Tab → `tabnew `, Return opens a tab. `:b` and a tab's name switch to it.
  In ⌘T's field `:` switches the mode, ⌫ brings it back. An unknown command
  shakes and leaves the field open. `:set vim.hints=asdf` changes the setting
  (bench `settings`). An empty line shows the history. Vim keys off: `:` types
  into the field as an ordinary character.

### 12.9 Decisions from the interview

| Question | Decision |
|---|---|
| Opening | `:` in NORMAL and `:` as the first character of any address field |
| `:` without Vim keys | No. The command line exists only in Vim mode (`prefs.vimKeys`). With the switch off, `:` types into the field as an ordinary character. |
| Commands in v1 | Own Vim/Vieb-named commands with their parameters, every Vim key's command by Vimium's name, and the menu commands |
| Menu commands' names | The ids (`view.reader`, `file.print`), because they are stable. Completion finds them by the words of their titles. |
| `:set` | Every setting (a step of its own, 12) |
| `:set`'s names | The `SettingsItem.id`s (`vim.keys`, `tabs.layout`), the same as in bench and `settings_layout.py` |
| Tab | Vim's wildmenu: Tab writes the next candidate into the field, ⇧Tab the previous one |
| `:map` / `:unmap` | First postponed, then done as step 13 (12.11) |

### 12.10 Later

1. **A command line at the bottom**, as in Vim, is left out, because the field
   is the same as ⌘T's. If the address line is in use (`addressLine`), the
   command line rises into it as ⌘L does.
2. **`set name&`** (the default value), section 12.6.

### 12.11 `:map` and `:unmap`

Status: **implemented** · 2026-11-29 · branch `vim-map`

`:map` and `:unmap` write lines into the Settings › Vim keys › Custom key
mappings field (`vim.maps`). The lines are the same ones the field already
reads (`VimMappings`), so what is mapped from the command line shows in the
field, can be changed there, and a Vimium configuration can still be pasted
as it is.

| Line | What it does |
|---|---|
| `map {keys} {command}` | removes the key's own `map` and `unmap` lines and adds `map {keys} {command}` at the end |
| `map {keys}` | shows in the field what the key does now (`gt  nextTab  Next tab`) |
| `map` | the `?` help: every key |
| `unmap {keys}` | removes the key's own lines; if the key is still among the defaults, adds `unmap {keys}` |

- The short names `nmap`, `nnoremap` and `nunmap` work as in Vieb. Mappings
  aren't recursive, so `map` and `noremap` do the same.
- Lines for the same key are recognised however they are written: `<C-D>` is
  `<c-d>`, and `<leader>x` is the same as `,x` when the leader is `,`.
  Comments and other lines are left as they are.
- The errors are the same as in the field, e.g. "No command nothingLikeIt
  here" and "<a-x>: ⌥ and ⌘ aren't Vim's keys here". A line with an error
  isn't written.
- `unmap` for a key that isn't mapped is an error ("x isn't mapped").
- **Completion:** at the keys, the list shows the keys mapped now (`␣s`, `gt`)
  and their commands, so they can be mapped again. After the keys it shows the
  commands by Vimium's names or by the words of their titles, each with its
  current key. `unmap` shows the mapped keys.
- **Hint:** `map [keys] [command]`, with the one being typed highlighted. The
  explanation is what the keys do now ("x is removeTab now: Close tab") or
  what they will do ("x: Reload").
- `let mapleader` and `unmapAll` stay in the field. `:unmapAll` would also
  take the `:` key, and the command line could then be reached only with the
  field's `:` character.
- The code is in `VimMapLine.swift`. The tests are in `VimMapLineTests` and
  `Tests/vim_command.py`.

## 13. Mapping targets, the command list and completion (step 14)

Status: **implemented** · 2026-11-30 · branch `vim-map-targets` ·
decisions from the interview in section 13.5

Mappings knew only Vimium's names, so, for example, Settings couldn't be
opened with a key (`map <leader>, settings` was an error), and the commands'
names couldn't be found anywhere but in Vimium's help. Now:

```
map <leader>, settings                 a command line command by its name
map <leader>r view.reader              a menu command by its id
map <leader>g :open github.com<cr>     a whole command line
map <leader>o :open<space>             a line without <cr>: the command line opens
```

### 13.1 Targets

A mapping's target (`VimAction`) is either a Vim key's command
(`.command(VimCommand)`) or a command line (`.line(text, run:)`). The maps are
now `[String: VimAction]` (`VimMappings.applied`, `VimSequence`,
`VimKeys.map`).

| Line | Target | What it does |
|---|---|---|
| `map x reload` | Vimium's name first | `.command(.reload)`, as before |
| `map x settings`, `map x q` | a command line command's own name or short name | `.line("settings", run: true)`: run as Return on the command line runs it |
| `map x view.reader` | a menu command's id | the same |
| `map x buffer` | a command whose parameter is required | `.line("buffer ", run: false)`: the command line opens with the name |
| `map x :open github.com<cr>` | Vim's line | run as Return runs it; `<cr>`, `<enter>` or `<return>` at the end |
| `map x :open<space>` | a line without `<cr>` | the command line opens with the line, the caret at the end |
| `map x :` | an empty line | an empty command line |

- A name is looked up first among Vimium's names, so that a Vimium
  configuration means what it did before, then among the command line's
  commands by name or short name (`VimCommandLine.known`), in any case. A name
  isn't completed from its start (`map x sett` is an error); in Vim's line it
  is completed as on the command line (`:tabc<cr>`).
- In a `:` line, `<space>` is a space. Spaces at the end of a line would be
  lost in the field, so they are written as `<space>` (`VimAction.written`).
  A `<cr>` in the middle of a line is an error: one line per key.
- The line's command is checked as it is typed ("No command foo here"), but
  its parameters only when it runs (`VimCommandLine.prepare`), because a
  space, say, may have gone. An error when running shows as an announcement
  (`browser.announce`) and a beep, as on the command line.
- Lines don't repeat when held, and they don't go into the command line's
  history.
- The command line's `:map x` shows the target as it is written
  (`x  :open github.com<cr>  :open github.com`), and the `?` help's list of
  keys in the group **Other** (a group of their own would push the grid past
  the bottom of the window). Which-key (`␣`) shows the lines' titles.

### 13.2 The command list in the `?` help

The `?` help now has two views, **Keys** (the list from before) and
**Commands**, and a search line. Keys are read in `VimKeys.helpKey`, as for
menus and hints: there is no text field, so focus doesn't move anywhere.

| Key | Action |
|---|---|
| a letter, digit or space | into the search; the view changes to the commands |
| ⌫ | removes a character from the search |
| Tab | Keys ↔ Commands |
| ↓ ↑, ⌃J ⌃K, ⌃N ⌃P | the highlighted row |
| Return | runs the highlighted command (as `map x name` would run it) |
| `?` with an empty search, Esc | closes |
| a ⌘ combination | closes and goes on |

- The list is `VimHelp.commandRows`: every target (`VimMapLine.targets`), in
  order the Vim keys' commands, the command line's own and the menu commands,
  by section when there is no search. A row has the name to write in a
  mapping, the title and the current key (a Vim key, a line's mapping or the
  menu's key, `VimKeysShown`).
- The search ranks as the command line does (`VimCommandLine.ranked`: the
  start of the name, the title's words, the order of letters). If the search
  is a mapped key (`gt`), its command comes first.
- At the bottom it says how to map the highlighted one: `map <keys> settings`.
- **Settings** has a new row, Settings › Vim keys › **Show all commands**
  (`vim.commands`), which opens the help straight at the commands
  (`VimKeys.showCommands`). In the `:set` table it is `.settingsOnly`.
- A change from before: the help no longer closes on any key, because letters
  go into the search. Esc and `?` close it.

### 13.3 Completion in the mappings field

Settings › Vim keys › Custom key mappings is now an AppKit `NSTextView`
(`VimMapField.swift`), because SwiftUI's `TextEditor` doesn't tell where the
caret is on macOS 14, and doesn't give up Tab and the arrows. Under the field
comes a list of ways to go on with the caret's line (`VimMapLine.complete`):

| Caret | List |
|---|---|
| in the first word of the line | `map`, `unmap`, `unmapAll`, `let mapleader = ","` |
| after `map`'s keys | every target by name or by the words of its title, lines when starting with `:` (`:tabnext<cr>`, `:tabnew `) |
| in `unmap`'s keys | the mapped keys (the field's own lines too) |
| elsewhere, or the word already complete | no list |

- Tab takes the highlighted row or the first, ↓ ↑ (⌃N ⌃P) highlight, Return
  takes the highlighted one, and with nothing highlighted it starts a new
  line. Esc hides the list, a second Esc lets go of the field, and the keys
  are Vim's again. A click takes a row.
- macOS's substitutions (smart quotes, dashes, spelling correction) are
  turned off in the field, because `"` starts a comment and
  `let mapleader = ","` needs straight quotes.
- Settings' `mapping` is now `@State`, not `FocusState`: the field says itself
  when the caret is in it, and Edit (or Return on the row) puts it there.
- `:map`'s completion on the command line uses the same list
  (`VimMapLine.rows`), so every target can be found there too.

### 13.4 Changes

- **`Vim.swift`**: `VimAction` (`written`, `title`, `repeats`),
  `VimMappings` (`action`, `line`, `@MainActor init`), maps of
  `VimAction`s, `VimKeys.runLine`, `helpKey`, `showCommands`,
  `run(_ row:)`, `VimHelp` (Keys/Commands, search, `commandRows`).
- **`VimMapLine.swift`**: `targets`, `rows`, `symbol`, `target`, the field's
  completion `complete`.
- **`VimMapField.swift`** (new): `VimMappingsField`, `VimMappingsEditor`,
  `VimMapCompleter`.
- **`VimCommandLine.swift`**: `known`, `ranked`, `VimKeysShown` made visible,
  and the lines' keys.
- **`VimMenu.swift`**: which-key with `VimAction`s.
- **`Browser.swift`**: `openCommandLine(with:)`.
- **`Settings.swift`**, **`SettingsIndex.swift`**, **`VimSet.swift`**:
  `vim.commands`, the mappings row's help text, `mapping` as `@State`.
- **`Bench.swift`**: `vimkey` reports `helpCommands`, `helpQuery`, `helpRow`.

### 13.5 Decisions from the interview

| Question | Decision |
|---|---|
| The leader in the command line's `:map` | Already worked; the problem was a target that wasn't accepted |
| Syntax for native commands | Both: the name as it is (`map <leader>, settings`) and Vim's line (`:open github.com<cr>`, without `<cr>` to the command line) |
| The command list | A search and every command in the `?` help; a Show all commands row in Settings for the same list |
| Completion in the mappings field | Yes, a list under the field as on the command line |

### 13.6 Tests

- **VimMapLineTests**: names and lines (`settings`, `View.Reader`, `q`,
  `buffer`, `:open …<CR>`, `:open<space>`, `:`, `:tabc<cr>`), errors,
  `written` reads back the same, keys run the line (Settings open, the
  command line with the line, `:tabnew<cr>`), `:map`'s completion, the
  field's completion (`complete`).
- **VimTests**: the `?` help's keys (Tab, search, ⌫, ⌘), the command list's
  sections, searching by key (`gt`), Return runs the highlighted one.
- **vim_command.py** (bench): `:map <leader>, sett` → Tab → Return writes the
  line and `␣,` opens Settings, `:open<space>` stays on the command line,
  `:tabnew<cr>` runs, `?` + `read` finds `reader`.

## 14. A field's mappings: `imap jj <esc>` (step 15)

Status: **implemented** · 2026-12-01 · branch `vim-imap` ·
decisions from the interview in 14.5

A mapping's target can now be a key press. As in Vim, these go on an `imap`
line of their own, which holds in text fields and in `i`:

```
imap jj <esc>          in a field or in i, jj presses Escape
inoremap jk <esc>      the same as imap (mappings aren't recursive)
imap <c-l> <tab>
imap ;; <esc><cr>
iunmap jj
```

### 14.1 Lines

- **The left side** is as in `map`: characters, `<c-x>`, `<space>` and
  `<leader>`. `<esc>` is still an error ("Escape stays Escape"). A key that
  begins an imap key is held in every field: with the default leader,
  `imap <leader>x` holds every Space typed for up to a second.
- **The right side** is one or more of `<esc>`, `<cr>`, `<tab>` and `<bs>`.
  Vim's other names work too: `<Esc>`, `<enter>`, `<return>`, `<backspace>`
  and `<escape>`. Anything else is the error
  "imap presses keys: <esc>, <cr>, <tab>, <bs>".
- `map jj <esc>` is an error ("Keys pressing keys go in a field's mappings:
  imap jj <esc>"). `map` stays the mapping for normal mode.
- **There are no defaults.** `unmapAll` touches only normal mode's keys, and
  `iunmap` writes no `iunmap` line, since there is no default to undo.
- **Model:** `VimMappings.Change.imap` and `.iunmap`, `VimMappings.insertMap`
  (with the leader in place) and the target `VimAction.keys([String])`
  ("Press Escape").

### 14.2 In a field

`VimKeys.take` reads a field's mappings first, when the caret is in a field
or `i` is on (`fieldKey`). They have a `VimSequence` of their own.

| Case | What happens |
|---|---|
| a `j` that can begin `jj` | held back; the field doesn't see it |
| a second `j` | the held one is dropped and Escape is pressed |
| `x` after the held one | the held `j` into the field first, then `x` |
| `jjk` when the mapping is `jk` | the first `j` into the field, the second held |
| `jjjk` when the mapping is `jjk` | the first `j` into the field, `jj` held, `k` presses Escape: keys that follow none are forgotten one at a time, as in Vim (`VimSequence.forgetsOneAtATime`) |
| a second with no key | the held one into the field |
| a click in the window, a ⌘ key, a held key, a word being composed (IME, a dead key) | the held one into the field; the key goes on as before |

- A held key goes into the field through the window (`window.sendEvent`,
  `VimKeys.resend`), past the monitor. Its key up is held with it and sent
  after it, and the key ups of keys a mapping took never reach the field, so
  a page never sees a key go up before it went down (`VimKeys.keyUp`; the
  window's monitor hears key ups for this alone).
- Pressed keys go to the head of AppKit's queue (`NSApp.postEvent`,
  `VimKeys.press`, `VimKeys.events`). They pass through the whole key chain
  like a real press: Escape blurs the page's field (`leaveField`), ends `i`,
  and closes the address field or ⌘K. There is no logic alongside.
- Not on the command line (`browser.commanding`), nor in the mappings field
  (`VimMappingsEditor.identifier`), where `imap jj <esc>` is written, nor
  while the `?` list, the leader's menu or hints have the keys.
- Vim doesn't listen to the tab's own address field (`editingTab`) or a new
  space's name (`makingSpace`), so `ContentView.take` asks for a field's keys
  there separately (`VimKeys.typeKey`).
- `VimSequence.dropped` says which keys the last key made it forget. They are
  the first of the held ones, and they go into the field before the new one.
- The keys pressed each have a moment of their own, so `<esc><esc>` is two
  presses.

### 14.3 Completion and help

- **Command line:** `:imap` (alias `:inoremap`) and `:iunmap`,
  `VimCommandLine.Param` `.insertMapping` and `.insertMapped`. After the keys
  the list shows `<esc>`, `<cr>`, `<tab>` and `<bs>` (`VimMapLine.pressRows`),
  and `:iunmap` shows a field's mapped keys. `:imap jj` says what `jj` presses.
  `:map`/`:unmap` and `:imap`/`:iunmap` don't remove each other's lines.
- **Mappings field:** the first word's list gets `imap` and `iunmap`. After
  `imap`'s keys come the keys it can press, and after `iunmap` the mapped
  keys. The placeholder has the line `imap jj <esc>`.
- **`?` help:** the Keys view gets a group **In a field** while there are
  imap lines.
- **SettingsIndex:** the search words `imap`, `iunmap`, `inoremap`, `jj` and
  `escape`.

### 14.4 Tests

- **VimFieldKeysTests:**
  - lines, errors, the leader and `unmapAll`
  - the command line, and its lines kept apart from `map`'s
  - completion
  - in a field `jj` → Escape, `jx` → `j` and `x`, `jjk` → `j` and Escape
  - the timeout, a click, ⌘ and a held key
  - `i`, normal mode and no mappings
- **vim_keys.py:** in a page's field
  - `j` is held
  - `jx` writes `jx`
  - `jj` blurs the field and writes nothing
  - a lone `j` goes into the field after a second
  - in `i`, `jj` ends it
  - in the address field, `jj` closes it
- **Bench:** a hidden probe window has no key focus, so `vimkey` hooks
  `resend` and `press` to its own delivery (the same key hook and the page's
  `keyDown`). To try by hand: a real window, a page's field, the address field
  and ⌘K.

### 14.5 Decisions from the interview

| Question | Decision |
|---|---|
| Mode and syntax | `imap` for fields and `i`; `map` stays normal mode's mapping |
| The first `j` | Held back as in Vim, until the next key comes or the timeout (1 s) runs out |
| Targets | The special keys `<esc>`, `<cr>`, `<tab>` and `<bs>`, and runs of them |
| Fields | All but the command line (and the mappings field). Also not where Vim keys don't reach at all: the welcome and the veil, popup windows, small windows and the address field raised from another app. |

### 14.6 Later

- `:set timeoutlen`
- letters and commands as an imap target (`imap <c-k> openTabs`)
- key targets in normal mode (`map H gT`)
