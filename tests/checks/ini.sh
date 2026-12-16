# ini.sh - ini.inc, reading INI-style configuration files (sourced by run.sh)
echo "== ini: configuration files"

T=tests/build/ini_test
if [[ -x $T ]]; then
  mkdir -p "$TMP/ini"
  check "ini: 1500 random files = Python model (load and parse; whitespace, comments, quotes, CRLF, BOM, no final newline, duplicates, error lines; get, get_num, get_bool)" \
    python3 -I tests/ini_model.py "$ROOT/$T" "$TMP/ini" 1 1500
  printf '[s]\nk = v\n' > "$TMP/ini/abi.ini"
  out=$($T abi "$TMP/ini/abi.ini" 2>&1)
  [[ "$out" == "abi: 16 calls, 0 failures" ]] && ok "ini routines keep rbx, rbp, r12-r15, rsp, DF" || bad "ini ABI" "$out"
  # a whole file of tricky lines, checked by hand
  printf '\xef\xbb\xbf# settings\r\nname = top level \r\n[ server ] ; web\r\nhost=localhost\r\nport = 8080 ; the port\r\nurl = http://x/#top\r\nmotd = "  hello ; world  "  # kept\r\nport = 8081\r\n[log]\r\nverbose = On\r\n[server]\r\nempty =\r\nlast = no newline' > "$TMP/ini/t.ini"
  printf 'g\t\tname\ng\tserver\tport\nn\tserver\tport\t0\ng\tserver\turl\ng\tserver\tmotd\nb\tlog\tverbose\t0\ng\tServer\thost\ng\tserver\tempty\ng\tserver\tlast\n' > "$TMP/ini/t.q"
  want=$(printf 'count 8\n\x1fname\x1ftop level\x1f2\nserver\x1fhost\x1flocalhost\x1f4\nserver\x1fport\x1f8081\x1f8\nserver\x1furl\x1fhttp://x/#top\x1f6\nserver\x1fmotd\x1f  hello ; world  \x1f7\nlog\x1fverbose\x1fOn\x1f10\nserver\x1fempty\x1f\x1f12\nserver\x1flast\x1fno newline\x1f13\ng =top level\ng =8081\nn 8081 1\ng =http://x/#top\ng =  hello ; world  \nb 1 1\ng none\ng =\ng =no newline')
  got=$($T load "$TMP/ini/t.ini" "$TMP/ini/t.q" 2>&1)
  [[ "$got" == "$want" ]] && ok "ini: a CRLF file with a BOM, comments, quotes, a repeated key and section" || bad "ini hand-made file" "$(diff <(echo "$want") <(echo "$got"))"
else
  bad "ini_test was built"
fi
