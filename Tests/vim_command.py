#!/usr/bin/env python3
"""Vim keys' command line (VimCommandLine.swift, docs/VIM.md section 12).

Build first (`./build.sh`), then `python3 Tests/vim_command.py`. Uses the
split suite's harness: started hidden, no window made or shown, everything
removed afterwards. : goes through the window's key handling (bench
`vimkey`); what is typed in the field after it goes through the app's event
queue (bench `press`), as a real key does.

Off (as it ships), : is the page's, and a : typed in ⌘T's field is a
letter of it. On: : raises the field over the page as the command line,
Tab completes the name and the next Tab goes round the rows, the command's
form stands above the list, Return runs the line (b and a tab's name goes
to it), a line that can't run stays with the field shivering, Escape puts
it away whatever was typed. A : typed first in ⌘T's field, or over the
address ⌘L and o raise, makes it the command line, and ⌫ on it empty makes
it an address field again. A row clicked goes into the line, the caret
after it. An empty
line offers the lines run before. :set completes a setting's id and its =,
changes it as Settings' control does, and set name? answers in the field.
:map writes its line into the mappings and the key does it; :unmap takes it
out again.
"""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_view as sv  # noqa: E402

sv.use("vim-command")
t = sv.T()

# Key codes on a US layout; the field reads the characters, not the code.
CODES = {"a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12,
         "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38,
         "k": 40, "n": 45, "m": 46, " ": 49, ":": 41, ".": 47, "=": 24, "?": 44, ",": 43, "<": 43, ">": 47}
TAB, RETURN, ESC, DELETE = (48, "\t"), (36, "\r"), (53, "\x1b"), (51, "\x7f")


def field(): return sv.cmd({"do": "suggest"})
def placeholder(): return sv.cmd({"do": "probe"})["placeholder"]


def colon(settle=0.8):
    """: with the page's keys: through the window's key handling."""
    answer = sv.cmd({"do": "vimkey", "chars": ":", "code": 41, "mods": ["shift"], "ignoring": ";"})
    time.sleep(settle)
    return answer


def press(code, chars, mods=None, settle=0.25):
    sv.cmd({"do": "press", "code": code, "chars": chars, "mods": mods or []}); time.sleep(settle)


def type_(text, settle=0.4):
    for ch in text:
        press(CODES[ch.lower()], ch, ["shift"] if ch.isupper() or ch in ":?<>" else [], settle=0.08)
    time.sleep(settle)


def key(pair, settle=0.4): press(pair[0], pair[1], settle=settle)


# The tab in front: a key nothing is mapped to answers with it.
def front(): return sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["active"].lower()


try:
    sv.setup()
    sv.launch()
    a = sv.page("long"); b = sv.page("tall"); sv.sp("select", id=a); time.sleep(0.6)

    t.ok("off: : is the page's", colon()["taken"] is False)
    press(17, "t", ["cmd"], settle=0.8)
    type_(":")
    st = field()
    t.ok("off: a : typed in ⌘T's field is a letter of it", st["typed"] == ":" and not st["commanding"], st)
    # Escape clears the new tab's field, the next one takes the tab away.
    key(ESC, settle=0.4); key(ESC, settle=0.6)
    sv.sp("select", id=a); time.sleep(0.6)

    sv.cmd({"do": "settings", "set": "vim.keys", "value": True}); time.sleep(0.5)

    t.ok(": is Vim's", colon()["taken"] is True)
    st = field()
    t.ok("the field comes up over the page as the command line", st["editing"] and st["commanding"] and st["typed"] == "", st)
    t.ok("and says so", placeholder() == "Command", placeholder())

    type_("tabo")
    st = field()
    t.ok("the commands it begins", [o[0] for o in st["offers"]] == ["tabnew "], st["offers"])
    key(TAB)
    st = field()
    t.ok("Tab takes the only one, a space after it", st["typed"] == "tabnew ", st["typed"])
    t.ok("the form above the list, what it takes lit", st["hint"] == "tabnew [address]" and st["hintLit"] == 0, st)
    key(ESC, settle=0.6)
    st = field()
    t.ok("Escape puts it away, whatever was typed", not st["commanding"] and not st["editing"], st)

    colon(); type_("tab")
    rows = [o[0] for o in field()["offers"]]
    key(TAB); first = field()
    key(TAB); second = field()
    t.ok("Tab writes the first row, the next Tab the next", len(rows) > 2 and first["typed"] == rows[0]
         and second["typed"] == rows[1] and second["picked"] == 1, (rows, first["typed"], second["typed"]))
    t.ok("the list stays while it goes round", [o[0] for o in second["offers"]] == rows)
    press(48, "\t", ["shift"]); press(48, "\t", ["shift"])
    t.ok("⇧Tab goes back, round to the end", field()["picked"] == len(rows) - 1, field()["picked"])
    key(ESC, settle=0.6)

    colon(); type_("b ")
    st = field()
    tabs = [o[0] for o in st["offers"]]
    t.ok("b lists the open tabs", len(tabs) >= 1 and all(r.startswith("b ") for r in tabs), st["offers"])
    key(TAB); key(RETURN, settle=1.0)
    st = field()
    t.ok("Return goes to the tab and puts the field away", not st["commanding"] and not st["editing"]
         and front().startswith(b.lower()), (st, front()))
    sv.sp("select", id=a); time.sleep(0.6)

    colon(); type_("nope"); key(RETURN, settle=0.6)
    st = field()
    t.ok("a line that can't run stays, said why", st["commanding"] and st["typed"] == "nope"
         and st["commandNote"].startswith("Not a command"), st)
    key(ESC, settle=0.6)

    press(17, "t", ["cmd"], settle=0.8)
    type_(":")
    st = field()
    t.ok("a : first in ⌘T's field makes it the command line", st["commanding"] and st["typed"] == "", st)
    key(DELETE)
    st = field()
    t.ok("⌫ on it empty: an address field again", not st["commanding"] and st["typed"] == ""
         and placeholder() != "Command", (st, placeholder()))
    key(ESC, settle=0.6)
    sv.sp("select", id=a); time.sleep(0.6)

    # ⌘L and o raise the page's address selected whole: a : typed over it
    # is the command line's, not the start of an address.
    press(37, "l", ["cmd"], settle=0.8)
    t.ok("⌘L raises the page's address", field()["typed"] != "", field())
    type_(":")
    st = field()
    t.ok("a : over ⌘L's address makes it the command line", st["commanding"] and st["typed"] == "", st)
    key(ESC, settle=0.6)
    sv.cmd({"do": "vimkey", "chars": "o", "code": 31}); time.sleep(0.8)
    type_(":")
    st = field()
    t.ok("and over o's", st["commanding"] and st["typed"] == "", st)
    key(ESC, settle=0.6)

    # A row clicked goes into the line with the caret after it: the next
    # key carries on, never types over it.
    colon(); type_("tabo")
    st = sv.cmd({"do": "suggest", "action": "take", "index": 0})
    t.ok("a row clicked is written into the line", st["typed"] == "tabnew " and st["commanding"], st)
    type_("x")
    t.ok("and the next key carries it on", field()["typed"] == "tabnew x", field()["typed"])
    key(ESC, settle=0.6)

    # :set (VimSet.swift).
    colon(); type_("set vim.h"); key(TAB)
    st = field()
    t.ok("set completes a setting's id and its =", st["typed"] == "set vim.hints=", st["typed"])
    t.ok("the form says what it is now", st["hint"] == "set {setting}[=value]…"
         and "sadfjklewcmpgh, takes some letters" in st["hintDetail"], (st["hint"], st["hintDetail"]))
    type_("asdf"); key(RETURN, settle=0.6)
    values = sv.cmd({"do": "settings"})["values"]
    t.ok("Return changes it", values.get("vim.hints") == "asdf" and not field()["commanding"], values.get("vim.hints"))
    colon(); type_("set vim.hints?"); key(RETURN, settle=0.6)
    st = field()
    t.ok("set name? answers in the field", st["commanding"] and st["commandNote"] == "vim.hints=asdf", st["commandNote"])
    key(ESC, settle=0.6)
    sv.cmd({"do": "settings", "set": "vim.hints", "value": "sadfjklewcmpgh"}); time.sleep(0.3)

    # :map and :unmap (VimMapLine.swift).
    colon(); type_("map zz reload"); key(RETURN, settle=0.6)
    values = sv.cmd({"do": "settings"})["values"]
    t.ok("map writes its line into the mappings", values.get("vim.maps") == "map zz reload", values.get("vim.maps"))
    zz = sv.cmd({"do": "vimkey", "chars": "z", "code": 6}); time.sleep(0.2)
    zz = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})
    t.ok("and the keys have it", zz["taken"] is True, zz)
    time.sleep(1.0)
    colon(); type_("unmap zz"); key(RETURN, settle=0.6)
    values = sv.cmd({"do": "settings"})["values"]
    t.ok("unmap takes it out", values.get("vim.maps") == "", values.get("vim.maps"))

    # Keys mapped to the command line's own and the menus' (docs/VIM.md 13).
    colon(); type_("map <leader>, sett")
    st = field()
    t.ok("map completes the command line's own after the keys", st["offers"] and st["offers"][0][0] == "map <leader>, settings", st["offers"])
    key(TAB); key(RETURN, settle=0.6)
    values = sv.cmd({"do": "settings"})["values"]
    t.ok("and writes it", values.get("vim.maps") == "map <leader>, settings", values.get("vim.maps"))
    sv.cmd({"do": "vimkey", "chars": " ", "code": 49}); time.sleep(0.1)
    sv.cmd({"do": "vimkey", "chars": ",", "code": 43}); time.sleep(0.6)
    t.ok("␣, opens Settings", sv.cmd({"do": "probe"})["settings"] is True)
    sv.sp("select", id=a); time.sleep(0.6)
    sv.cmd({"do": "settings", "set": "vim.maps", "value": "map zo :open<space>\nmap zt :tabnew<cr>"}); time.sleep(0.5)
    sv.cmd({"do": "vimkey", "chars": "z", "code": 6}); time.sleep(0.1)
    sv.cmd({"do": "vimkey", "chars": "o", "code": 31}); time.sleep(0.6)
    st = field()
    t.ok("a line with no <cr> waits in the command line", st["commanding"] and st["typed"] == "open ", st)
    key(ESC, settle=0.6)
    before = sv.cmd({"do": "vimkey", "chars": "z", "code": 6})["tabs"]; time.sleep(0.1)
    after = sv.cmd({"do": "vimkey", "chars": "t", "code": 17})["tabs"]
    t.ok("a line with its <cr> runs", after == before + 1, (before, after))
    key(ESC, settle=0.6)
    sv.sp("select", id=a); time.sleep(0.6)
    sv.cmd({"do": "settings", "set": "vim.maps", "value": ""}); time.sleep(0.5)

    # ?'s list of every command: typed to, Return runs the one lit.
    st = sv.cmd({"do": "vimkey", "chars": "?", "code": 44, "mods": ["shift"], "ignoring": "/"})
    t.ok("? lists the keys", st["helping"] and not st["helpCommands"], st)
    for ch, code in [("r", 15), ("e", 14), ("a", 0), ("d", 2)]:
        st = sv.cmd({"do": "vimkey", "chars": ch, "code": code})
    t.ok("what is typed finds commands", st["helpCommands"] and st["helpQuery"] == "read" and st["helpRow"] == "reader", st)
    st = sv.cmd({"do": "vimkey", "chars": "\x1b", "code": 53})
    t.ok("Escape puts it away", not st["helping"], st)

    colon()
    st = field()
    t.ok("an empty line offers the lines run before", any(o[1] == "line" and o[0].startswith("b ") for o in st["offers"]), st["offers"])
    key(ESC, settle=0.6)
finally:
    sv.finish()
t.done()
sys.exit(1 if t.failed else 0)
