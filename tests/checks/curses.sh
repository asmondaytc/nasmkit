echo "== ncurses.inc: text cut to columns, fill"
if [[ -n "$(missing_lib tests/curses_test.asm)" ]]; then
  skp "curses_addn, curses_addn_dots, curses_addn_tail, curses_addspan, curses_pad, curses_fill" "no ncursesw"
elif ! command -v tmux >/dev/null; then
  skp "curses_addn and the other cutting helpers" "no tmux"
else
  mkdir -p "$TMP/curses"
  printf 'snap\nattr\nresize: 40x24\nwait: 0.4\nsnap\nkeys: x\n' > "$TMP/curses/keys"
  tests/tmux_screen.sh "$TMP/curses/keys" tests/build/curses_test > "$TMP/curses/screen.txt"
  out=$(python3 -I tests/curses/model.py "$TMP/curses/screen.txt" 2>&1) \
    && ok "ncurses.inc: curses_addn/_dots/_tail and curses_addspan cut text with CJK, an emoji and a combining accent at 0..10 columns as a model says (a wide character cut by an edge leaves a space, …), curses_print, curses_pad, curses_fill (colored, nothing after text at the right edge, the bottom right corner), again after a resize" \
    || bad "ncurses.inc cutting helpers" "$out"
  # the model must notice a wrong cut: a wide character half drawn
  sed '10s/^ 4 a日 |4/ 4 a日|3 /' "$TMP/curses/screen.txt" > "$TMP/curses/bad.txt"
  ! python3 -I tests/curses/model.py "$TMP/curses/bad.txt" >/dev/null 2>&1 \
    && ok "ncurses.inc model: a wrong cut on the screen is reported" || bad "curses model accepts a wrong screen"
fi
