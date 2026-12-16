#!/usr/bin/env bash
# tests/tmux_screen.sh KEYS-FILE COMMAND [ARGS...]
#   Runs COMMAND in a private, detached tmux (its own socket: no effect on
#   any tmux you use) on an 80x24 xterm-256color terminal, sends the keys,
#   and prints the screen afterwards (trailing spaces removed), then
#   "[exit N]" if the program ended, or "[running]".
# KEYS-FILE lines:   keys: tmux send-keys arguments (Down, q, "C-c", ...)
#                    text: literal text, sent as typed
#                    wait: seconds to wait (default between lines: 0.3)
#                    snap: print the screen at this point too
#                    resize: COLSxROWS  (the program gets SIGWINCH)
#                    attr: the same, with color/attribute escapes (capture -e)
#   empty lines and # comments are ignored. "-" = no keys.
set -u
keys=$1; shift
sock="nk-test-$$-$RANDOM"
t() { tmux -u -L "$sock" -f /dev/null "$@"; }   # -u: UTF-8 whatever the locale
dir=$(mktemp -d); trap 't kill-server 2>/dev/null; rm -rf "$dir"' EXIT
printf '%q ' "$@" > "$dir/cmd"
t new-session -d -x 80 -y 24 -e TERM=xterm-256color -e LANG=C.UTF-8 -e LC_ALL=C.UTF-8 \
  "bash -c '$(cat "$dir/cmd") ; echo \$? > $dir/rc; sleep 30'"
t set-option -g remain-on-exit off >/dev/null
snap() { t capture-pane -p | sed -e 's/[[:space:]]*$//' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'; }
sleep 0.5
if [[ "$keys" != "-" ]]; then
  while IFS= read -r line; do
    case "$line" in
      ''|'#'*) continue ;;
      keys:*) read -r -a k <<< "${line#keys:}"; t send-keys "${k[@]}" ;;
      text:*) t send-keys -l "${line#text: }" ;;
      wait:*) sleep "${line#wait:}"; continue ;;
      snap*)  snap; echo "----" ;;
      attr*)  t capture-pane -p -e; echo "----" ;;
      resize:*) r=${line#resize:}; r=${r// /}; t resize-window -x "${r%x*}" -y "${r#*x}" ;;
    esac
    sleep 0.3
  done < "$keys"
fi
sleep 0.3
snap
if [[ -f "$dir/rc" ]]; then echo "[exit $(cat "$dir/rc")]"; else echo "[running]"; fi
