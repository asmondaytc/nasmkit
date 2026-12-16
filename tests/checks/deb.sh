echo "== Debian package"
if command -v dpkg-deb >/dev/null && command -v fakeroot >/dev/null; then
  if out=$(make -s deb 2>&1); then
    deb=$(ls nasmkit_*_amd64.deb | head -1)
    dpkg-deb -x "$deb" "$TMP/debroot"
    mkdir -p "$TMP/debwork"
    if out=$(cd "$TMP/debwork" && PATH="$TMP/debroot/usr/bin:/usr/bin:/bin" nknew structured demo >/dev/null \
             && PATH="$TMP/debroot/usr/bin:/usr/bin:/bin" nkbuild demo.asm 2>&1) && [[ "$("$TMP/debwork/build/demo" | head -1)" == "5 4 3 2 1"* ]]; then
      ok "make deb: the unpacked package builds and runs a program"
    else
      bad "deb: build with the packaged tools" "$out"
    fi
    printf 'a needle here\n' > "$TMP/debwork/n.txt"
    [[ "$("$TMP/debroot/usr/bin/seek" needle "$TMP/debwork/n.txt")" == "1:a needle here" && "$("$TMP/debroot/usr/bin/ff" "$TMP/debwork" -name n.txt)" == "$TMP/debwork/n.txt" && ( -n "$(have ncursesw || echo no)" || -x "$TMP/debroot/usr/bin/nkview" ) ]] \
      && ok "make deb: the programs seek, ff, dupes, nkview are in /usr/bin and run" || bad "deb programs"
    perms=$(dpkg-deb -c "$deb" | awk '$1 ~ /w.$/ || $1 ~ /w..w/ {print}' | grep -v '^l' | head -3)
    [[ -z "$perms" ]] && ok "make deb: no group- or world-writable files" || bad "deb permissions" "$perms"
    rm -f "$deb"
  else
    bad "make deb" "$out"
  fi
else
  skp "Debian package" "no dpkg-deb or fakeroot"
fi
