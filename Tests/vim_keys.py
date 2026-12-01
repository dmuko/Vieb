#!/usr/bin/env python3
"""Settings › Keyboard & Mouse › Vim keys (Vim.swift, docs/VIM.md).

Build first (`./build.sh`), then `python3 Tests/vim_keys.py`. Uses the split
suite's harness: started hidden, no window made or shown, everything removed
afterwards. Keys go through the window's own key handling (bench `vimkey`),
then to the page if nothing took them.

Off (as it ships), j is the page's. On: j/d/G/gg scroll the page, K and J
change tabs (J the tab below in a column, K the one to the right across the top), / opens the find bar, i hands every key to the page until
Escape, a box with the caret keeps every key and Escape lets it go, ? lists
the keys. imap jj <esc> makes jj in a box, in i and in the address field
Escape. f and F hint links, gi types in a field. o and ge raise the
address field, T ⌘K's, b and B one of bookmarks alone, and ⌃J/⌃K walk its
list. gs puts the keys in the tab list: j walks it, p pins, x closes,
Return picks, Escape leaves. gn and gp change spaces, and so do h and l
in the column's tab list. map and unmap lines change the keys. Space is
the leader: ␣s lists the spaces, a letter goes to one and lists its tabs,
a letter picks one; ␣t this space's tabs, ␣␣ the tab before; let
mapleader moves it. ⌘ keys are never Vim's.
"""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_view as sv  # noqa: E402

sv.use("vim-keys")
t = sv.T()

CODES = {"f": 3, "F": 3, "s": 1, "e": 14, "h": 4, "j": 38, "k": 40, "d": 2, "u": 32, "g": 5, "G": 5, "K": 40, "J": 38, "i": 34, "x": 7, "/": 26, "?": 27, "a": 0,
         "o": 31, "O": 31, "l": 37, "b": 11, "B": 11, "T": 17, "E": 14, "p": 35, "w": 13, "n": 45,
         " ": 49, "t": 17, ",": 43, "z": 6}


def key(ch, mods=None, ignoring=None, settle=0.5):
    req = {"do": "vimkey", "chars": ch, "code": 53 if ch == "\x1b" else CODES[ch], "mods": mods or []}
    if ignoring: req["ignoring"] = ignoring
    if ch.isupper() and "shift" not in req["mods"]: req["mods"].append("shift")
    answer = sv.cmd(req); time.sleep(settle)
    return answer


ESC = "\x1b"
# ⌃ and a letter: the control character it types, and its key.
CONTROL = {"j": ("\n", 38), "k": ("\x0b", 40), "n": ("\x0e", 45), "p": ("\x10", 35)}


def ctrl(letter, settle=0.3):
    chars, code = CONTROL[letter]
    answer = sv.cmd({"do": "vimkey", "chars": chars, "code": code, "mods": ["control"], "ignoring": letter})
    time.sleep(settle)
    return answer


def field(): return sv.cmd({"do": "suggest"})
def placeholder(): return sv.cmd({"do": "probe"})["placeholder"]
# The tab in front: a key nothing is mapped to answers with it.
def front(): return sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["active"].lower()


def y(id): return sv.ev(id, "Math.round(scrollY)")


try:
    sv.setup()
    sv.launch()
    a = sv.page("long"); b = sv.page("tall"); sv.sp("select", id=a); time.sleep(0.6)

    found = sv.cmd({"do": "settings", "find": "vimium"})
    t.ok("found by Settings' search", any("vim.keys" in i["keys"] for i in found["found"]), [i["id"] for i in found["found"]])
    t.ok("off by default", found["values"].get("vim.keys") is False, found["values"].get("vim.keys"))
    t.ok("off: j is the page's", key("j")["taken"] is False)

    sv.cmd({"do": "settings", "set": "vim.keys", "value": True}); time.sleep(0.5)

    # Scrolling.
    t.ok("j is Vim's", key("j", settle=0.8)["taken"] is True)
    t.ok("j scrolls down", y(a) > 0, y(a))
    before = y(a)
    key("d", settle=0.9)
    height = sv.ev(a, "innerHeight")
    t.ok("d scrolls half a page", abs(y(a) - before - height / 2) <= 2, (before, y(a), height))
    key("G", ignoring="g", settle=1.2)
    bottom = sv.ev(a, "document.documentElement.scrollHeight - innerHeight")
    t.ok("G goes to the bottom", abs(y(a) - bottom) <= 2, (y(a), bottom))
    first = key("g")
    t.ok("g waits for the next key", first["taken"] and first["pending"] == "g", first)
    key("g", settle=1.2)
    t.ok("gg goes to the top", y(a) == 0, y(a))
    first = key("g", settle=1.3)
    t.ok("a g let be is forgotten after a second", first["pending"] == "g" and sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["pending"] == "", first)

    # Tabs.
    moved = key("K")
    t.ok("K goes to the next tab", moved["active"].lower().startswith(b.lower()), (moved["active"], b))
    moved = key("J")
    t.ok("J comes back", moved["active"].lower().startswith(a.lower()), (moved["active"], a))
    # Tabs down a column: J is the tab below, K the one above.
    sv.cmd({"do": "ui", "sidebar": True}); time.sleep(0.8)
    moved = key("J")
    t.ok("in a column, J goes to the tab below", moved["active"].lower().startswith(b.lower()), (moved["active"], b))
    moved = key("K")
    t.ok("and K to the one above", moved["active"].lower().startswith(a.lower()), (moved["active"], a))
    sv.cmd({"do": "ui", "sidebar": False}); time.sleep(0.8)
    moved = key("K")
    t.ok("across the top again, K goes right", moved["active"].lower().startswith(b.lower()), (moved["active"], b))
    key("J")

    # gs: the tab list has the keys, in the column and across the top.
    c = sv.page("long"); time.sleep(0.5)
    for column in (True, False):
        where = "column" if column else "row"
        sv.cmd({"do": "ui", "sidebar": column}); time.sleep(0.8)
        sv.sp("select", id=a); time.sleep(0.5)
        key("g"); on = key("s")
        order = [o.lower() for o in on["order"]]
        here = next((i for i, o in enumerate(order) if o.startswith(a.lower())), None)
        t.ok(f"{where}: gs lights the tab in front", on["tabCursor"].lower().startswith(a.lower()) and here is not None, (on["tabCursor"], a, order))
        moved = key("j")
        t.ok(f"{where}: j lights the next one, the page staying", here is not None and here + 1 < len(order)
             and moved["tabCursor"].lower() == order[here + 1] and moved["active"].lower().startswith(a.lower()), moved)
        pinned = key("p")
        t.ok(f"{where}: p pins the tab lit", pinned["tabCursor"].lower() in [p.lower() for p in pinned["pinned"]], pinned)
        unpinned = key("p")
        t.ok(f"{where}: and p again unpins it", unpinned["pinned"] == [] and unpinned["tabCursor"] == pinned["tabCursor"], unpinned)
        went = sv.cmd({"do": "vimkey", "chars": "\r", "code": 36}); time.sleep(0.5)
        t.ok(f"{where}: Return picks it and leaves the list", went["active"] == pinned["tabCursor"] and went["tabCursor"] == "", went)
        key("g"); key("s"); gone = key(ESC)
        t.ok(f"{where}: Escape leaves the list", gone["taken"] and gone["tabCursor"] == "", gone)
    sv.sp("select", id=c); time.sleep(0.5)
    count = len(sv.sp("state")["tabs"])
    key("g"); key("s"); closed = key("x", settle=0.8)
    t.ok("x in the list closes the tab lit", len(sv.sp("state")["tabs"]) == count - 1
         and not any(o.lower().startswith(c.lower()) for o in closed["order"]) and closed["tabCursor"] != "", closed)
    key(ESC)
    sv.sp("select", id=a); time.sleep(0.5)

    # Find.
    t.ok("/ opens the find bar", key("/", mods=["shift"], ignoring="7")["finding"] is True)
    key(ESC)
    t.ok("Escape puts it away", sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["finding"] is False)

    # i: every key the page's until Escape.
    t.ok("i hands the keys to the page", key("i")["inserting"] is True)
    before = y(a)
    t.ok("then j is the page's", key("j")["taken"] is False and y(a) == before, y(a))
    left = key(ESC)
    t.ok("Escape gives them back", left["taken"] and left["inserting"] is False, left)

    # A box with the caret keeps every key; Escape lets it go.
    sv.ev(a, "document.body.insertAdjacentHTML('afterbegin', '<input id=f>'); document.getElementById('f').focus(); true")
    time.sleep(0.5)
    typed = key("j")
    t.ok("in a box, j is the box's", typed["taken"] is False, typed)
    t.ok("and types there", sv.ev(a, "document.getElementById('f').value") == "j", sv.ev(a, "document.getElementById('f').value"))
    left = key(ESC, settle=0.8)
    t.ok("Escape lets the box go", left["taken"] and sv.ev(a, "document.activeElement.id") != "f",
         (left, sv.ev(a, "document.activeElement.id")))
    t.ok("and j is Vim's again", key("j")["taken"] is True)

    # imap jj <esc> (docs/VIM.md 14): typed in a box, jj lets it go as
    # Escape would. The first j waits for the next key, or a second.
    sv.cmd({"do": "settings", "set": "vim.maps", "value": "imap jj <esc>"}); time.sleep(0.5)
    def value(): return sv.ev(a, "document.getElementById('f').value")
    def boxed(): return sv.ev(a, "document.activeElement.id")
    sv.ev(a, "var f = document.getElementById('f'); f.value = ''; f.focus(); true"); time.sleep(0.5)
    # Read at once: after a second the j goes in anyway.
    held = key("j", settle=0)
    t.ok("imap: in a box, a j that may be jj's is held", held["taken"] is True and value() == "", (held, value()))
    key("x")
    t.ok("imap: x after it, the j first, then x", value() == "jx", value())
    key("j", settle=0); key("j", settle=0.8)
    t.ok("imap: jj lets the box go, as Escape does, and types nothing", boxed() != "f" and value() == "jx", (boxed(), value()))
    t.ok("imap: and j is Vim's again", key("j")["taken"] is True)
    sv.ev(a, "document.getElementById('f').focus(); true"); time.sleep(0.5)
    key("j", settle=1.5)
    t.ok("imap: a j let be goes in after a second", value() == "jxj", value())
    key(ESC, settle=0.8)
    key("i"); key("j", settle=0); ended = key("j", settle=0.8)
    t.ok("imap: in i, jj ends it", ended["inserting"] is False, ended)
    key("o", settle=0.8)
    key("j", settle=0); shut = key("j", settle=0.8)
    t.ok("imap: in the address field, jj puts it away", shut["editing"] is False, shut)
    sv.cmd({"do": "settings", "set": "vim.maps", "value": ""}); time.sleep(0.5)

    # The list of keys.
    t.ok("? lists the keys", key("?", mods=["shift"], ignoring="+")["helping"] is True)
    t.ok("Escape puts the list away", key(ESC)["helping"] is False)

    # < has its own key on a Finnish keyboard: the page's, never the start
    # of <space>s.
    lt = sv.cmd({"do": "vimkey", "chars": "<", "code": 50}); time.sleep(0.3)
    t.ok("< is the page's, nothing pending", lt["taken"] is False and lt["pending"] == "", lt)

    # Hints: f clicks, F opens behind, Escape takes them away, gi types.
    links = (f"<a id=one href='{sv.BASE}/first'>one</a> <a id=two href='{sv.BASE}/second'>two</a> "
             "<button id=three onclick=\"document.title='clicked'\">three</button> <input id=field>")
    sv.ev(a, "document.body.innerHTML = " + repr(links) + "; scrollTo(0, 0); document.title = 'links'; true"); time.sleep(0.4)
    up = key("f")
    t.ok("f puts hints up", up["taken"] and up["hints"] == "shown", up)
    # Four things to click, the field too: a d f s, Vimium's home row sorted.
    picked = key("f", settle=0.8)
    t.ok("a hint's letter clicks it", picked["hints"] == "" and sv.ev(a, "document.title") == "clicked",
         (picked, sv.ev(a, "document.title")))
    key("f"); gone = key(ESC)
    t.ok("Escape takes the hints away", gone["taken"] and gone["hints"] == "", gone)
    # A box of the page's own scrolling beside them (a carousel, a ticker),
    # there before them or put in after, and a video's resize leave them up
    # (github.com's front page).
    sv.ev(a, "document.body.insertAdjacentHTML('beforeend', \"<div id=ticker style='overflow:auto;height:20px'>"
             "<div style='height:400px'></div></div>\"); true"); time.sleep(0.2)
    key("f")
    sv.ev(a, "document.body.insertAdjacentHTML('beforeend', \"<div id=later style='overflow:auto;height:20px'>"
             "<div style='height:400px'></div></div>\"); true"); time.sleep(0.2)
    sv.ev(a, "document.getElementById('ticker').scrollTop = 100; document.getElementById('later').scrollTop = 100; "
             "document.getElementById('ticker').dispatchEvent(new Event('resize')); "
             "dispatchEvent(new Event('resize')); true"); time.sleep(0.5)
    kept = key("z")
    t.ok("a box scrolling beside the hints leaves them up", kept["taken"] and kept["hints"] == "shown", kept)
    # The page taking the hints out of <html> (hydrating): they go back.
    sv.ev(a, "document.querySelector('search-vim-hints').remove(); true"); time.sleep(0.3)
    back = key("z")
    t.ok("hints taken out by the page go back in",
         back["hints"] == "shown" and sv.ev(a, "!!document.querySelector('search-vim-hints')") is True, back)
    key(ESC); sv.ev(a, "document.getElementById('ticker').remove(); document.getElementById('later').remove(); true")
    t.ok("Escape takes them out for good", sv.ev(a, "!!document.querySelector('search-vim-hints')") is False)
    # A box a hinted link is in, scrolled: the link has moved, the hints go.
    sv.ev(a, "document.body.insertAdjacentHTML('beforeend', \"<div id=pane style='overflow:auto;height:40px'>"
             "<a href='#in'>in</a><div style='height:400px'></div></div>\"); true"); time.sleep(0.2)
    key("f"); sv.ev(a, "document.getElementById('pane').scrollTop = 30; true"); time.sleep(0.5)
    moved = key("z")
    t.ok("the box a hinted link is in scrolled ends them", moved["hints"] == "" and moved["taken"] is False, moved)
    sv.ev(a, "document.getElementById('pane').remove(); true")
    # A box that only grows a scroll after f, its link moved by it.
    sv.ev(a, "document.body.insertAdjacentHTML('beforeend', \"<div id=grow style='overflow:auto;height:40px'>"
             "<a href='#g'>g</a></div>\"); true"); time.sleep(0.2)
    key("f")
    sv.ev(a, "const g = document.getElementById('grow'); "
             "g.insertAdjacentHTML('beforeend', \"<div style='height:400px'></div>\"); g.scrollTop = 30; true")
    time.sleep(0.5)
    grown = key("z")
    t.ok("a box scrolling only after f still ends them", grown["hints"] == "" and grown["taken"] is False, grown)
    sv.ev(a, "document.getElementById('grow').remove(); true")
    # A component that scrolls itself, its link in its shadow root.
    sv.ev(a, "const h = document.createElement('div'); h.id = 'comp'; "
             "h.style.cssText = 'display:block;overflow:auto;height:40px'; "
             "h.attachShadow({ mode: 'open' }).innerHTML = \"<a href='#s'>s</a><div style='height:400px'></div>\"; "
             "document.body.append(h); true"); time.sleep(0.2)
    key("f"); sv.ev(a, "document.getElementById('comp').scrollTop = 30; true"); time.sleep(0.5)
    hosted = key("z")
    t.ok("a component scrolling its shadow link ends them", hosted["hints"] == "" and hosted["taken"] is False, hosted)
    sv.ev(a, "document.getElementById('comp').remove(); true")
    # A frame of the same site in a box that scrolls: the frame's links move.
    framed = ("document.body.insertAdjacentHTML('beforeend', \"<div id=outer style='overflow:auto;height:60px'>"
              "<iframe id=fr srcdoc=\\\"<a href='#i'>i</a>\\\" style='display:block;height:40px'></iframe>"
              "<div style='height:400px'></div></div>\"); true")
    sv.ev(a, framed); time.sleep(0.6)
    key("f"); sv.ev(a, "document.getElementById('outer').scrollTop = 30; true"); time.sleep(0.5)
    outer = key("z")
    t.ok("the box a frame is in scrolled ends its hints", outer["hints"] == "" and outer["taken"] is False, outer)
    # The page taking the hints out along with the frame they are on: over,
    # not put back over a frame that is gone.
    sv.ev(a, "document.getElementById('outer').scrollTop = 0; true"); time.sleep(0.2)
    key("f")
    sv.ev(a, "document.querySelector('search-vim-hints').remove(); document.getElementById('outer').remove(); true")
    time.sleep(0.4)
    dropped = key("z")
    t.ok("hints on a frame taken away are over", dropped["hints"] == "" and dropped["taken"] is False
         and sv.ev(a, "!!document.querySelector('search-vim-hints')") is False, dropped)
    # The page itself scrolled: the keys are Vim's again, not swallowed by
    # hints no longer there.
    sv.ev(a, "document.body.insertAdjacentHTML('beforeend', \"<div id=tall style='height:3000px'></div>\"); true")
    key("f"); sv.ev(a, "scrollBy(0, 40); true"); time.sleep(0.5)
    after = key("z")
    t.ok("the page taking the hints away ends them", after["hints"] == "" and after["taken"] is False, after)
    sv.ev(a, "document.getElementById('tall').remove(); scrollTo(0, 0); true"); time.sleep(0.3)
    # A letter no hint goes on with is turned away; the right one still picks.
    sv.ev(a, "document.title = 'links'; true")
    key("f"); key("k"); key("k"); picked = key("f", settle=0.8)
    t.ok("letters no hint has are let go of", picked["hints"] == "" and sv.ev(a, "document.title") == "clicked",
         (picked, sv.ev(a, "document.title")))
    tabs = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["tabs"]
    key("F", ignoring="f"); behind = key("d", settle=1.2)
    t.ok("F opens the link in a tab behind", behind["tabs"] == tabs + 1 and behind["active"].lower().startswith(a.lower()),
         (behind, tabs))
    key("g"); key("i")
    t.ok("gi puts the caret in the first field", sv.ev(a, "document.activeElement.id") == "field", sv.ev(a, "document.activeElement.id"))
    key(ESC, settle=0.6)
    key("f"); followed = key("a", settle=1.5)
    t.ok("f on a link follows it", sv.url(sv.sp("state"), a).endswith("/first"), sv.url(sv.sp("state"), a))

    # Opening: o and ge raise the field over the page, T ⌘K's, b and B
    # one of bookmarks alone; ⌃J ⌃K ⌃N ⌃P walk a list from its field.
    key("o", settle=0.8)
    st = field(); c = sv.cmd({"do": "caret"})
    t.ok("o raises the field with the page's address", st["editing"] and st["typed"] == st["address"] != "", st)
    t.ok("selected whole, to type over", c.get("selected") == [0, len(c.get("text", ""))], c)
    key(ESC, settle=0.6)
    t.ok("Escape puts it away", field()["editing"] is False)
    key("g"); key("e", settle=0.8)
    st = field(); c = sv.cmd({"do": "caret"})
    t.ok("ge: the address, the caret after it", st["typed"] == st["address"] and c.get("selected") == [len(c.get("text", "")), 0],
         (st["typed"], c.get("selected")))
    key(ESC, settle=0.6)

    key("T", settle=0.8)
    st = field()
    t.ok("T raises ⌘K's list of open tabs", st["editing"] and placeholder() == "Switch to an open tab"
         and len(st["offers"]) >= 2 and st["picked"] == 0, (placeholder(), st))
    ctrl("j"); t.ok("⌃J goes down the list", field()["picked"] == 1, field()["picked"])
    ctrl("k"); t.ok("⌃K up", field()["picked"] == 0, field()["picked"])
    ctrl("n"); ctrl("p")
    t.ok("⌃N and ⌃P the same", field()["picked"] == 0, field()["picked"])
    key(ESC, settle=0.6)

    sv.sp("select", id=b); time.sleep(0.5); sv.cmd({"do": "keeppage"}); tall = sv.url(sv.sp("state"), b)
    sv.sp("select", id=a); time.sleep(0.5); sv.cmd({"do": "keeppage"})
    key("b", settle=0.8)
    st = field()
    t.ok("b offers bookmarks alone", st["editing"] and st["typed"] == "" and st["offers"]
         and all(o[1] == "bookmark" for o in st["offers"]) and st["picked"] == 0, st)
    t.ok("and says so", placeholder() == "Search bookmarks", placeholder())
    sv.cmd({"do": "suggest", "action": "go"}); time.sleep(1.2)
    t.ok("Return opens the first in this tab", sv.url(sv.sp("state"), a) == tall, (sv.url(sv.sp("state"), a), tall))

    # A new tab is a blank one (or the blank tab already there), whose
    # field is up as the tab itself.
    key("B", settle=1.0)
    st = field()
    t.ok("B offers them for a new tab", st["address"] == "" and st["offers"]
         and all(o[1] == "bookmark" for o in st["offers"]) and placeholder() == "Search bookmarks", (st, placeholder()))
    ctrl("j"); down = field()["picked"]; ctrl("k")
    t.ok("⌃J and ⌃K walk a blank tab's list too", len(st["offers"]) == 2 and down == 1 and field()["picked"] == 0,
         (len(st["offers"]), down, field()["picked"]))
    sv.cmd({"do": "suggest", "action": "go"}); time.sleep(1.2)
    t.ok("and Return opens it there", field()["address"] == tall and not front().startswith(a.lower()), (field()["address"], front()))
    opened = front()

    key("g"); key("E", settle=1.0)
    st = field(); c = sv.cmd({"do": "caret"})
    t.ok("gE: the address in a new tab's field, the caret after it",
         st["address"] == "" and st["typed"] == tall and c.get("selected") == [len(c.get("text", "")), 0],
         (st["address"], st["typed"], c.get("selected")))
    sv.cmd({"do": "suggest", "action": "go"}); time.sleep(1.2)
    t.ok("and Return goes there", field()["address"] == tall and front() != opened, (field()["address"], front()))

    sv.sp("select", id=a); time.sleep(0.5)
    key("O", settle=1.0)
    st = field()
    t.ok("O: a new tab, its field empty", st["address"] == "" and st["typed"] == "" and placeholder() == "Enter a web address", (st, placeholder()))
    sv.sp("select", id=a); time.sleep(0.6)

    # Hint letters of one's own.
    sv.cmd({"do": "settings", "set": "vim.hints", "value": "hje"}); time.sleep(0.4)
    links = "".join(f"<button onclick=\"document.title='b{n}'\">b{n}</button> " for n in range(4))
    sv.ev(a, "document.body.innerHTML = " + repr(links) + "; true"); time.sleep(0.4)
    # Four with h j e: e, hh, j, hj. j alone is the third.
    key("f"); done = key("j", settle=0.8)
    t.ok("hints made of one's own letters", done["hints"] == "" and sv.ev(a, "document.title") == "b2",
         (done, sv.ev(a, "document.title")))
    sv.cmd({"do": "settings", "set": "vim.hints", "value": "sadfjklewcmpgh"}); time.sleep(0.3)

    # Settings: its rows walked as a list, not its find field's keys.
    sv.cmd({"do": "ui", "settings": True}); time.sleep(1.0)
    here = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})
    rows = here["rows"]
    t.ok("Settings opens with the keys Vim's, not Find a setting's", here["caret"] is False and len(rows) > 3 and here["row"] == "",
         {k: here[k] for k in ("caret", "row")} | {"rows": len(rows)})
    t.ok("j picks the first row", key("j")["row"] == rows[0])
    t.ok("j again the next", key("j")["row"] == rows[1])
    t.ok("k back up", key("k")["row"] == rows[0])
    t.ok("G the last", key("G", ignoring="g")["row"] == rows[-1])
    key("g"); t.ok("gg the first", key("g")["row"] == rows[0])
    start = here["settingsPage"]
    moved = key("l", settle=0.8)
    t.ok("l the next section", moved["settingsPage"] != start and moved["row"] == "", moved["settingsPage"])
    back = key("h", settle=0.8)
    t.ok("h back", back["settingsPage"] == start, back["settingsPage"])
    for _ in range(14):
        if key("l", settle=0.6)["settingsPage"] == "keyboard": break
    # The switch is under the page's Advanced fold: Return on the fold opens it.
    for _ in range(40):
        if key("j", settle=0.25)["row"] == "vim.advanced": break
    folded = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["rows"]
    opened = sv.cmd({"do": "vimkey", "chars": "\r", "code": 36}); time.sleep(0.4)
    opened = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})
    t.ok("Return on Advanced opens it, its rows to walk", "keys.backspaceBack" not in folded
         and "keys.backspaceBack" in opened["rows"] and opened["row"] == "vim.advanced", (len(folded), len(opened["rows"])))
    for _ in range(40):
        if key("j", settle=0.25)["row"] == "keys.backspaceBack": break
    was = sv.cmd({"do": "settings", "find": "backspace"})["values"].get("keys.backspaceBack")
    pressed = sv.cmd({"do": "vimkey", "chars": "\r", "code": 36}); time.sleep(0.4)
    now = sv.cmd({"do": "settings", "find": "backspace"})["values"].get("keys.backspaceBack")
    t.ok("Return turns the picked switch", pressed["row"] == "keys.backspaceBack" and pressed["taken"] and now is (not was),
         (pressed["row"], was, now))
    spaced = sv.cmd({"do": "vimkey", "chars": " ", "code": 49}); time.sleep(0.4)
    t.ok("Space is the leader here too, the switch as it was", spaced["pending"] == "<space>"
         and sv.cmd({"do": "settings", "find": "backspace"})["values"].get("keys.backspaceBack") is now, spaced)
    key(ESC)
    sv.cmd({"do": "vimkey", "chars": "\r", "code": 36}); time.sleep(0.4)
    t.ok("Return turns it back", sv.cmd({"do": "settings", "find": "backspace"})["values"].get("keys.backspaceBack") is was)
    t.ok("Escape lets go of the row", key(ESC)["row"] == "")
    t.ok("/ puts the keys in Find a setting", key("/", mods=["shift"], ignoring="7")["caret"] is True)
    for ch, code in (("v", 9), ("i", 34), ("m", 46)):
        sv.cmd({"do": "vimkey", "chars": ch, "code": code}); time.sleep(0.1)
    time.sleep(0.4)
    found = sv.cmd({"do": "vimkey", "chars": "\r", "code": 36})
    t.ok("Return there gives the keys back, at the first row found", found["caret"] is False and found["row"] == found["rows"][0]
         and "vim.keys" in found["rows"], {k: found[k] for k in ("caret", "row", "rows")})
    sv.cmd({"do": "ui", "settings": False}); time.sleep(0.6)
    sv.sp("select", id=a); time.sleep(0.5)

    # History and Bookmarks: rows to walk, open, open in a new tab, remove.
    sv.cmd({"do": "ui", "history": True}); time.sleep(1.0)
    here = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})
    before = here["rows"]
    t.ok("History opens with the keys Vim's, its pages the rows", here["caret"] is False and len(before) >= 2,
         (here["caret"], len(before)))
    t.ok("j picks the newest", key("j")["row"] == before[0])
    key("d"); gone = key("d", settle=0.6)
    t.ok("dd forgets it, the next picked in its place", gone["rows"] == before[1:] and gone["row"] == before[1],
         (gone["row"], len(gone["rows"]), len(before)))
    count = gone["tabs"]
    opened = key("O", settle=1.2)
    t.ok("O opens the picked page in a new tab in front", opened["tabs"] == count + 1 and opened["rows"] == []
         and field()["address"].rstrip("/").endswith(before[1].rstrip("/").split("://")[-1]), (opened["tabs"], count, field()["address"], before[1]))
    sv.cmd({"do": "ui", "history": True}); time.sleep(0.8)
    key("j"); key("j"); picked = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["row"]
    went = sv.cmd({"do": "vimkey", "chars": "\r", "code": 36}); time.sleep(1.2)
    t.ok("Return opens it in the History tab itself", went["taken"] and field()["address"] != ""
         and sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["rows"] == [], (picked, field()["address"]))

    sv.cmd({"do": "ui", "bookmarks": True}); time.sleep(1.0)
    here = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})
    marks = here["rows"]
    t.ok("Bookmarks: the outline's rows", here["caret"] is False and len(marks) == 2, (here["caret"], marks))
    key("j"); key("d"); gone = key("d", settle=0.6)
    t.ok("dd removes a bookmark", gone["rows"] == marks[1:] and gone["row"] == marks[1], gone["rows"])
    went = sv.cmd({"do": "vimkey", "chars": "\r", "code": 36}); time.sleep(1.2)
    t.ok("Return opens it in the tab", went["taken"] and field()["address"] != ""
         and sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["rows"] == [], field()["address"])
    sv.sp("select", id=a); time.sleep(0.5)

    # Mappings, as Vimium's lines (Settings › Vim keys › Custom key mappings).
    found = sv.cmd({"do": "settings", "find": "unmap"})
    t.ok("mappings found by Settings' search", any("vim.maps" in i["keys"] for i in found["found"]), [i["id"] for i in found["found"]])
    sv.cmd({"do": "settings", "set": "vim.maps", "value": "\" mine\nunmap j\nmap w scrollDown"}); time.sleep(0.5)
    m = sv.page("long"); sv.sp("select", id=m); time.sleep(0.6)
    t.ok("j unmapped is the page's", key("j")["taken"] is False)
    t.ok("w mapped scrolls down", key("w", settle=0.8)["taken"] is True and y(m) > 0, y(m))
    sv.cmd({"do": "settings", "set": "vim.maps", "value": ""}); time.sleep(0.5)
    t.ok("cleared, j is Vim's again", key("j")["taken"] is True)
    sv.sp("select", id=a); time.sleep(0.5)

    # x closes the tab in front, as ⌘W.
    count = len(sv.sp("state")["tabs"])
    t.ok("x is Vim's", key("x", settle=0.8)["taken"] is True)
    t.ok("x closes the tab", len(sv.sp("state")["tabs"]) == count - 1, len(sv.sp("state")["tabs"]))

    # Off again: j is the page's.
    sv.cmd({"do": "settings", "set": "vim.keys", "value": False}); time.sleep(0.5)
    t.ok("off again: j is the page's", key("j")["taken"] is False)

    # ⌘T's field floating over the page (Settings › New tab in a floating
    # field, read at launch): B raises that one, and Escape leaves the page.
    sv.setup(**{"newtab.floating": True}); sv.launch()
    a = sv.page("long"); b = sv.page("tall")
    sv.sp("select", id=b); time.sleep(0.5); sv.cmd({"do": "keeppage"}); tall = sv.url(sv.sp("state"), b)
    sv.sp("select", id=a); time.sleep(0.5)
    sv.cmd({"do": "settings", "set": "vim.keys", "value": True}); time.sleep(0.5)
    key("B", settle=1.0)
    st = field()
    t.ok("floating, B raises the field over the page", st["editing"] and st["address"] != tall
         and placeholder() == "New tab: search bookmarks" and st["offers"] and st["picked"] == 0, (st, placeholder()))
    key(ESC, settle=0.5)
    t.ok("and Escape puts it away, the page as it was", not field()["editing"] and front().startswith(a.lower()), field())
    count = len(sv.sp("state")["tabs"])
    key("B", settle=1.0); sv.cmd({"do": "suggest", "action": "go"}); time.sleep(1.2)
    t.ok("Return opens the bookmark in a new tab", len(sv.sp("state")["tabs"]) == count + 1 and field()["address"] == tall
         and not front().startswith(a.lower()), (len(sv.sp("state")["tabs"]), count, field()["address"]))

    # Spaces: gn and gp go to the space after and before, stopping at the
    # ends; in the column's tab list h and l do, the list keeping the keys.
    sv.setup(spaces=True); sv.launch()
    a = sv.page("long"); sv.sp("select", id=a); time.sleep(0.5)
    first = sv.sp("state")["spaceID"]
    second = sv.sp("space", spaceAction="new", name="Two")["spaceID"]
    # A page there: a space of a new tab alone has the caret in its field.
    sv.page("tall"); time.sleep(0.5)
    sv.sp("space", spaceAction="go", spaceID=first); time.sleep(0.6)
    sv.cmd({"do": "settings", "set": "vim.keys", "value": True}); time.sleep(0.5)
    def space(): return sv.sp("state")["spaceID"]
    key("g"); key("n", settle=0.8)
    t.ok("gn goes to the next space", space() == second, space())
    key("g"); key("n", settle=0.8)
    t.ok("and stops at the last", space() == second, space())
    key("g"); key("p", settle=0.8)
    t.ok("gp comes back", space() == first, space())
    key("g"); key("n"); held = sv.cmd({"do": "vimkey", "chars": "n", "code": CODES["n"], "repeat": True}); time.sleep(0.6)
    t.ok("n of gn held is not the next match", held["taken"] and not held["finding"] and space() == second, held)
    key("g"); key("p", settle=0.8)
    sv.cmd({"do": "ui", "sidebar": True}); time.sleep(0.8)
    key("g"); key("s")
    went = key("l", settle=0.9)
    t.ok("column: l in the tab list goes to the next space", space() == second, space())
    t.ok("and the list keeps the keys, on its tab in front", went["tabCursor"] != "" and went["tabCursor"] == went["active"], went)
    back = key("h", settle=0.9)
    t.ok("h back, lit on that space's tab in front", space() == first and back["tabCursor"] == back["active"], back)
    t.ok("Escape leaves the list", key(ESC)["tabCursor"] == "")
    sv.cmd({"do": "ui", "sidebar": False}); time.sleep(0.8)
    sv.page("blank"); sv.sp("select", id=a); time.sleep(0.5)
    key("g"); on = key("s")
    across = key("l", settle=0.8)
    t.ok("across the top, l walks the row and the space stays", space() == first and across["tabCursor"] != on["tabCursor"], (on, across))
    key(ESC)

    # The leader (VimMenu.swift): ␣s the spaces behind letters, a letter
    # there at once and its tabs listed, a letter picking one.
    sv.sp("select", id=a); time.sleep(0.5)
    def menu(): return sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["menu"]
    # The state is told 0.4 s after the key, as what can follow comes.
    lead = key(" ", settle=1.2)
    t.ok("Space is the leader, waiting, what can follow shown", lead["taken"] and lead["pending"] == "<space>"
         and lead["showsNext"], lead)
    later = key("s", settle=0.3)
    t.ok("and it never ran out", later["pending"] == "", later["pending"])
    m = menu()
    t.ok("␣s lists the spaces behind j and f, this one lit", m.get("kind") == "spaces" and m["labels"] == ["j", "f"]
         and m["ids"] == [first, second] and m["current"] == first, m)
    key("f", settle=1.2)
    m = menu()
    t.ok("f goes to the second space at once", space() == second, space())
    t.ok("and lists its tabs", m.get("kind") == "tabs" and m["title"] == "Two" and not m["waiting"] and m["labels"][:1] == ["j"], m)
    # Its page, not the new tab beside it, whose field would take Space.
    there = m["current"]
    letter = m["labels"][m["ids"].index(there)]
    picked = key(letter, settle=0.6)
    t.ok("its letter picks a tab and the menu goes", picked["menu"] == {} and front() == there.lower(), (picked["menu"], front(), there))
    key(" "); key("t", settle=0.5)
    m = menu()
    t.ok("␣t lists this space's tabs", m.get("kind") == "tabs" and m["title"] == "Two" and m["current"] == there, m)
    t.ok("Escape puts it away", key(ESC)["menu"] == {})
    key(" "); key(" ", settle=1.5)
    t.ok("␣␣ goes back to the tab before, in the other space", space() == first and front().startswith(a.lower()), (space(), front()))
    sv.cmd({"do": "settings", "set": "vim.maps", "value": "let mapleader = \",\""}); time.sleep(0.5)
    t.ok("another leader: Space is the page's again", key(" ")["taken"] is False)
    key(","); key("s", settle=0.5)
    t.ok("and ,s lists the spaces", menu().get("kind") == "spaces")
    key(ESC)
    sv.cmd({"do": "settings", "set": "vim.maps", "value": ""}); time.sleep(0.5)
finally:
    sv.finish()
t.done()
sys.exit(1 if t.failed else 0)
