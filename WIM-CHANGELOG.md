# Wim changelog

What Wim adds on top of Search, release by release, newest first. What
comes from Search itself is in [CHANGELOG.md](CHANGELOG.md), which stays
Search's own so merges from upstream don't trip over it.

A Wim version is the Search version it is built on, with a fourth number
for Wim's own releases on top of it: 1.0.22.1 is the first Wim on Search
1.0.22. **Unreleased** gathers what has landed since the last one;
`./release.sh` wants the section for the version it is releasing, so
before a release, rename **Unreleased** to that version and its date. The
section becomes the notes on the GitHub release. See [FORK.md](FORK.md).

## Unreleased

## 1.0.24.1 — 2026-12-01

On Search 1.0.24 (140 commits since the last merge): what those bring is under 1.0.23 and 1.0.24 in [CHANGELOG.md](https://github.com/dmuko/Wim/blob/wim-1.0.24.1/CHANGELOG.md).

### Changed

- Vim keys: `:set` knows the settings Search added in 1.0.23 and 1.0.24 (`general.exportBookmarks`, `sidebar.foldStays`, `fold.saysOpenedBehind`, `window.squareFolded`, `sidebar.roomy.squares`, `extensions.atAddress`, `sidebar.narrowIcons`, `tabs.privateWindow`, `tabs.closeWindowWithPage`, `tabs.closeUnderField`, `tabs.keysLeaveOutPins`, `tabs.memory`, `tabs.tidy`, `spaces.spread`, `tabs.dropOnto`, `tabs.splitRow`, `bookmarks.fromMenu`), and keeps settings that now have sub-options (`sidebar.roomy`, `tabs.newPlace`, `tabs.keepWindow`) accessible from `:set`. The site card's new Share… row is walkable with Vim keys (`j`/`k`). `swift test --filter VimSetTests`
- Search Tabs in All Spaces (`⇧⌘K`) and Vim's space keys (`<leader>s`, `gn`/`gp`, `:space`, `:spacenew`) follow Search's separate private window (`Browser.showsSpaces`): in a private window `⇧⌘K` stays off and `<leader>s` shows that window's own tabs instead of listing regular spaces. `swift test --filter 'SearchAllSpacesTests|VimTests'`

## 1.0.22.5 — 2026-12-01

### Added

- Vim keys: keys typed in a field can press others, as Vim's imap. `imap jj <esc>` in Settings › Keyboard & Mouse › Vim keys › Custom key mappings, or on the command line (`:imap`, `:inoremap`, `:iunmap`), makes jj typed in a page's field, the address field, ⌘K or in `i` press Escape, as the Escape key itself does: the field let go of, `i` ended, the address field or ⌘K put away. imap presses `<esc>`, `<cr>`, `<tab>` and `<bs>`, one or more. The first j waits until the next key says whether it is jj's; any other key lets it into the field first, and so do a second gone by, a click, a ⌘ key, a key held down and a word being composed. Not on the command line, nor in the mappings' own field. Both complete the lines, and `?` lists them under In a field. `swift test --filter VimFieldKeysTests`, `python3 Tests/vim_keys.py`

## 1.0.22.4 — 2026-11-30

### Added

- Vim keys: keys can be mapped to any of Wim's commands, not only Vimium's. A mapping names a command of the command line or a menu's (`map <leader>, settings`, `map <leader>r view.reader`) or writes a whole line as Vim does (`map <leader>g :open github.com<cr>`; without `<cr>` the command line comes up with the line in it). `?` now finds commands: type to search every command by its name, what it does or its keys, Tab goes between the keys and the commands, and Return runs the one picked. Settings › Vim keys › Show all commands opens the same list, and Custom key mappings completes the line you are typing (Tab, ↓ ↑), as `:map` does. `swift test --filter VimMapLineTests`, `python3 Tests/vim_command.py`

### Fixed

- Vim keys: link hints (`f`, `F`) stay up while the page animates beside them. Any scroll or resize the page made took them away at once, so a carousel or ticker scrolling its own box, or a video changing size, flashed them for a moment (github.com's front page, signed out). Now only a scroll that moves the page or a box a hinted link is in, through shadow roots and same-site frames, or the window really changing size, ends them. A page putting its own markup back puts the hints back too, and a late answer to an earlier `f` is no longer drawn as this one's. `python3 Tests/vim_keys.py`

## 1.0.22.3 — 2026-11-29

### Added

- Search Tabs in All Spaces (⇧⌘K): ⌘K's list across the tabs of every space of the window's profile, with spaces on. Each row ends with its space's icon in the space's colour and its name, and the space on screen says "here". Typing a space's name finds its tabs, after the pages found by their own words; a pin kept in every space is offered once. Return or a click goes to that space and that tab, and a tab that closed while the list was up opens nowhere. Pressed over ⌘K's list, it widens that list to every space and keeps what was typed. Pages are never given ⇧⌘K first, as they never are ⌘K; with spaces off, the key is the page's. `swift test --filter SearchAllSpacesTests`

### Changed

- Vim keys: the leader's panels (which-key, ␣s's spaces, ␣t's tabs) stand on the same solid ground as ⌘K's field, over the page dimmed as under it (or hidden, with Settings › Hide the page behind the field), with the keys in bold ink instead of the accent colour. Going from which-key to the spaces or tabs no longer shows the page in between, and a click on the dimmed page puts the panel away. `swift test --filter VimTests`

## 1.0.22.2 — 2026-11-29

On Search's main as of 2026-11-29, 104 commits past 1.0.22: what those bring is under Unreleased in [CHANGELOG.md](https://github.com/dmuko/Wim/blob/wim-1.0.22.2/CHANGELOG.md).

### Changed

- What people see says Wim in the eight places the rename missed: Welcome's Make Wim the default, Settings › General's Open links from other apps, a coding agent's hint after it lets go, Apple Passwords' code prompt, Themes' kept copy, the Chrome theme refusal, importing passwords and the developer tools' debugger error.
- Vim keys: :set knows the settings Search added since 1.0.22 (pins.crossDeletes, tabs.doubleClickTitleBar, news.note). `swift test --filter VimSetTests`

## 1.0.22.1 — 2026-11-29

The first Wim release, on Search 1.0.22 and what Search had merged after it.

### Added

- Vim keys: :map and :unmap on the command line. map <c-d> scrollPageDown writes its line into Settings › Vim keys › Custom key mappings, taking out the key's own lines first (however they were written, <C-D> or <c-d>, <leader>x or ,x), so the field stays readable and a Vimium configuration still pastes. unmap x takes the key's lines out, and writes unmap x if it is still one of the defaults. map x says what x does now, map alone lists every key. Tab offers the keys mapped now, then the commands by Vimium's names, each with its key. `swift test --filter VimMapLineTests`, `python3 Tests/vim_command.py`
- Vim keys: :set, on the command line. Every row of Settings with a control, by its id, as Vim writes it: set vim.keys and set novim.keys, set tabs.layout=left, set glyph! for the next value, set look? for what it is now, set pageZoom=110. Tab completes the id (or, when no id begins with what is typed, the words Find a setting knows) and then its values, and the form above the list says what the setting is now, what it takes and whether it counts just now. Several on a line are checked before any changes. A row that asks something first, opens a panel or is a button (Sync with iCloud, the downloads folder, Clear History…) opens Settings on its row instead, and says why; so does :settings and any setting's id. `swift test --filter VimSetTests`, `python3 Tests/vim_command.py`
- Vim keys: the command line, as Vim's and Vieb's :. : raises the address field over the page as a command line, and so does a : typed first in any address field (⌘T's, ⌘L's, a blank tab's); ⌫ on it empty makes it an address field again, Escape puts it away. The list completes the word the caret is in and Tab writes the next row into the field, ⇧Tab the one before, as Vim's wildmenu; the command's form stands above the list, the parameter being typed lit. open, tabnew, buffer (an open tab by its name or place), close, tabnext, tabprevious, reload, back, forward, space, spacenew, pin, mute, split, print, reader, devtools, pip, hide, bookmarks, history, downloads, settings (on a page) and help, with Vim's short names (o, b, q, tabe…); every Vim key's command by its Vimium name (:scrollToBottom) and every menu command by its id (:view.reader). A line that can't run stays in the field, which shivers and says why. An empty line lists the lines run before. Only with Vim keys on. `swift test --filter VimCommandLineTests`, `python3 Tests/vim_command.py`
- Vim keys: the leader, Space unless let mapleader = "," in the mappings says another key. ␣s puts the spaces in a panel at the page's foot, each behind a letter of the home row, the strongest fingers first (j f k d l s ö a h g; two letters past ten): a letter goes to that space at once, and the panel lists its tabs as the tab list draws them, a letter picking one. ⌫ goes back to the spaces, Escape puts it away. ␣t lists this space's tabs alone, ␣␣ goes to the tab in front before this one, in whichever space. A key begun with the leader waits as long as it takes, and after a moment the panel shows what can follow (which-key). map <leader>x removeTab puts any command after it. Space no longer presses the row picked in Settings and lists while it is the leader: Return does. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys: spaces. gn and gp go to the next and previous space, as Next Space and Previous Space do (stopping at the ends, sliding in, every profile's with profiles in one window). In the tab list (gs) down the column, h and l do the same and the list keeps the keys, lit on the new space's tab in front once it is in; across the top h and l still walk the row, and gn and gp change the space there. A longer key's last key held down now repeats that key (gt goes on to the next tab), never the key alone: the n of gn held is not the next match. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys: your own keys, as Vimium's lines, in Settings › Keyboard & Mouse › Vim keys › Custom key mappings. map <c-d> scrollPageDown, unmap x and unmapAll, each line over the ones before, comments starting with " or #; commands go by Vimium's names, so a Vimium configuration pastes as it is. A line not understood is said under the field, by its number, and the others still count. Show all keys lists them as they are now, mappings included, as ? does. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys in the tab list, the tab switcher, the site card, Downloads by its button and dialogs. gs puts the keys in the tab list, down the column or across the top (a folded column slides out): j and k light the tab below and above, gg and G the ends, Return picks the one lit, p pins or unpins it, x or dd closes it, yy copies its address, Escape or any other key leaves the list (-- TABS -- in the corner meanwhile). In the ⌃Tab switcher h, j, k and l move as the arrows do, pressed with the key it is held by. The site card's lines and the Downloads card's rows are walked with j and k while they are up (⌃J and ⌃K while the address has the caret), Return or Space presses the line or flips its switch, h and l zoom on the Zoom line and go in and out of Site Permissions and the connection's line. In an alert or a sheet of buttons, j and l light the next button and k and h the one before, Return presses it and Escape still cancels; one with a field or a list (an open or save panel) keeps its keys. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys in History, Downloads and Bookmarks: j and k go from row to row, gg and G to the ends, / searches the list, Return opens the row in its tab, O in a new tab in front, yy copies its address, dd takes it out of the list (a bookmark folder with something in it asks first). In Bookmarks, h and l close and open folders and go up out of one and into it, as in a file tree. In Downloads, Return opens the file (or pauses, resumes or tries again one under way), O shows it in the Finder, dd takes it off the list, the file staying. With Vim keys on, their search fields no longer take the keys as they open. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys in Settings: j and k go from setting to setting (the one picked lit in the accent, kept in sight), h and l from section to section, gg and G to the first and last, Return or Space turn the picked switch, move a choice on or press its button, Escape lets go. The Advanced fold is a row of its own. With Vim keys on, Find a setting no longer takes the keys as Settings opens: / puts them there, and Return in it gives them back at the first setting found. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys: opening, as Vimium's Vomnibar. o raises the address field over the page (⌘L), O a new tab's (⌘T), T the list of open tabs (⌘K), b and B a field that offers bookmarks alone, for this tab or a new one (the first picked, so Return opens it, one Escape puts it away), ge and gE the page's address with the caret after it, to change and go to here or in a new tab. ⌃J/⌃N and ⌃K/⌃P walk the field's list with the caret still in it; with no list, ⌃K is the field's as ever. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys: link hints. f puts a letter or two on every link, button and field in sight (in open shadow roots and frames of the same site too, never on what is covered); typing it clicks there as the hand would. F opens the link in a tab behind, gi puts the caret in the first field. ⌫ takes a letter back, Escape or a scroll takes the hints away. Their letters are Vimium's sadfjklewcmpgh unless changed in Settings › Keyboard & Mouse › Vim keys › Hint letters. Drawn in a closed root of their own, put on the page only while they are up. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`
- Vim keys, as Vimium has them, read by Search itself: j/k/h/l, d/u, gg/G scroll the page (or whatever pane of it scrolls, as in Gmail), K/J and gt/gT change tabs (with the tabs down a column J is the one below and K the one above, across the top K is right as in Vimium), g0/g$ go to the first and last, x/X close and reopen, t opens one, yt duplicates, H/L go back and forward, r reloads, / n N find, yy copies the address, i hands every key to the page until Escape, ? lists them all. A key is what the layout types, so on a Finnish keyboard / is ⇧7. Never with ⌘ held; a field with the caret keeps every key, and Escape lets it go. Nothing is put into pages: a key that needs the page runs one call when pressed. Off unless turned on, in Settings › Keyboard & Mouse › Vim keys. The first of the steps in docs/VIM.md. `swift test --filter VimTests`, `python3 Tests/vim_keys.py`

### Changed

- Wim is its own app: `Wim.app`, bundle id `com.dmuko.wim`, data in `~/Library/Application Support/Wim/`. It runs beside an installed Search, and the first time it opens it copies Search's folder and settings across: tabs, pins, spaces, bookmarks and history come along; cookies, sign-ins and saved passwords stay with Search.
- No Office Commun services: no update feed (so no developer tools packages or AI engine downloads), no news by email or iPhone beta. Wim updates through Homebrew: `brew install --cask dmuko/tap/wim`, then `brew upgrade`. Help › Send Feedback… opens an issue in dmuko/Wim.
- Wim has its own icon and mark, "Leader": the space bar's sign ␣ with a pressed key inside it, cream and coral on ink. Wim's leader is the space bar (␣s, ␣t, ␣␣). The Dock icon (`Icon/icon.swift`, with its Dark and Tinted styles) and the mark in Welcome and Settings › About (`WimMark.swift`) draw the same shapes; a dev build is ink on yellow. Search's pill stays in the code as `Logomark`, unused, so merges from upstream stay easy.

### Not in this build

- Passkeys and Sync with iCloud: both need entitlements tied to a provisioning profile that Wim doesn't have yet, so the build is signed without them. Saved passwords in the keychain work as before.
