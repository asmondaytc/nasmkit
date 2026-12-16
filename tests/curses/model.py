# tests/curses/model.py SCREEN-FILE - checks rows 4-23 of tests/curses_test
# (80x24, then 40 columns after a resize) against a model of curses_addn,
# curses_addn_dots, curses_addn_tail, curses_addspan, curses_pad and
# curses_fill. The screens come from tests/tmux_screen.sh (snap, attr,
# resize: 40x24, snap).
import sys

COMB = "é"                        # e + combining acute: one column
# the test string, as (text, columns) per character
MIXED = [("a", 1), ("日", 2), ("本", 2), ("😀", 2), ("e", 1), ("́", 0), ("z", 1)]
DOTS = "…"

def span(chars, skip, cols):
    """curses_addspan: -> (text, columns used, skip left)"""
    out, used, shown = "", 0, False
    for t, w in chars:
        if w == 0:
            if shown:
                out += t
        elif skip > 0:
            shown = False
            if w <= skip:
                skip -= w
            else:
                k = min(w - skip, cols - used)
                skip = 0
                out += " " * k
                used += k
        elif used + w > cols:
            out += " " * (cols - used)
            used = cols
            break
        else:
            out += t
            used += w
            shown = True
    return out, used, skip

def width(chars):
    return sum(w for _, w in chars)

def addn(chars, cols):
    return span(chars, 0, cols)[:2]

def dots(chars, cols):
    if width(chars) <= cols:
        return addn(chars, cols)
    if cols <= 0:
        return "", 0
    fit, w = [], 0
    for t, cw in chars:                 # whole characters (and their marks)
        if w + cw > cols - 1:
            break
        fit.append((t, cw))
        w += cw
    text, used, _ = span(fit, 0, cols - 1)
    return text + DOTS + " " * (cols - 1 - used), cols

def tail(chars, cols):
    w = width(chars)
    if w <= cols:
        return addn(chars, cols)
    if cols <= 0:
        return "", 0
    text, used, _ = span(chars, w - (cols - 1), cols - 1)
    return DOTS + text, used + 1

def row(cells):
    """cells: [(column, text)] -> the row as tmux shows it (by columns)"""
    line, col = "", 0
    for c, t in cells:
        line += " " * (c - col) + t
        col = c + sum(2 if ord(ch) > 0x2E80 else 0 if ord(ch) == 0x301 else 1 for ch in t)
    return line.rstrip(" ")

def expect_wide():
    rows = {4: "  print at the cursor: 42 here|0"}
    for n in range(11):
        a, ua = addn(MIXED, n)
        d, ud = dots(MIXED, n)
        t, ut = tail(MIXED, n)
        s, us, left = span(MIXED, n, 4)
        rows[5 + n] = row([(0, f"{n:2d} {a}|{ua}"), (20, f"{d}|{ud}"), (40, f"{t}|{ut}"), (60, f"{s}|{us},{left}")])
    rows[16] = "t?ab?c?d??|10 a日?|4 …mkit/apps/view/src/screen.asm|30"
    return rows

def expect_common(cols):
    line22 = "the end of this line is cut with dots when the window is narrow: abcdefghijklmnop"
    d, _ = dots([(ch, 1) for ch in line22], cols)
    return {17: f"fill {cols - 10}, edge 0, status {cols - 7}, again 0",
            18: "x     y|5", 19: "  selected", 20: " " * (cols - 10) + "0123456789",
            21: "", 22: d.rstrip(" "), 23: " status"}

def check(screen, cols, wide):
    lines = screen.rstrip("\n").split("\n")
    lines += [""] * (24 - len(lines))
    want = expect_common(cols)
    if wide:
        want.update(expect_wide())
    else:
        want.update({r: "" for r in range(4 + 1, 17)})
        want[4] = "  print at the cursor: 42 here|0"
    bad = 0
    for r in sorted(want):
        if lines[r] != want[r]:
            print(f"{cols} columns, row {r}:\n  got  {lines[r]!r}\n  want {want[r]!r}")
            bad += 1
    if lines[1] != f"  screen 24 x {cols}":
        print("row 1:", repr(lines[1])); bad += 1
    return bad

parts = open(sys.argv[1], encoding="utf-8").read().split("----\n")
wide, colored, narrow = parts[0], parts[1], parts[2]
bad = check(wide, 80, True) + check(narrow, 40, False)
# colors: the bar and the status line in pair 2 (black on cyan), row 21
# (after text that ended at the right edge) without any
cl = colored.split("\n")
if "\x1b[30m\x1b[46mselected" not in cl[19]: print("bar not colored:", repr(cl[19])); bad += 1
if not cl[20].endswith("\x1b[30m\x1b[46m0123456789"): print("edge row:", repr(cl[20])); bad += 1
if cl[21] != "": print("row 21 changed:", repr(cl[21])); bad += 1
if "\x1b[30m\x1b[46m status" not in cl[23]: print("status not colored:", repr(cl[23])); bad += 1
sys.exit(1 if bad else 0)
