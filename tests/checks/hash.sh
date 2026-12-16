# hash.sh - hash.inc (xxHash64, SHA-256) and examples/sha256sum (sourced by run.sh)
echo "== hash: xxh64, sha256, the file routines, sha256sum"

H=tests/build/hash_test
mkdir -p "$TMP/hash"
check "xxh64_ref.py matches the published XXH64 values (11)" python3 -I tests/xxh64_ref.py
if [[ -x $H ]]; then
  check "sha256 (plain, SHA-NI, NK_NO_SHANI) and xxh64 vs Python, one shot = streamed" \
    python3 -I tests/hash_model.py "$ROOT/$H" "$TMP/hash" 1 batch
  check "xxh64_file / sha256_file vs Python: sizes 0..10 MiB, limits, ENOENT, EISDIR" \
    python3 -I tests/hash_model.py "$ROOT/$H" "$TMP/hash" 2 files
  out=$($H abi < /dev/null 2>&1)
  [[ "$out" == "abi: 43 calls, 0 failures" ]] && ok "hash routines keep rbx, rbp, r12-r15, rsp, DF (both SHA paths)" || bad "hash ABI" "$out"
  # speed (informational; MB = 10^6 bytes)
  out=$($H bench 16 8 2>&1)
  x=$(sed -n 's/^xxh64 \([0-9]*\) MB.s$/\1/p' <<< "$out")
  s=$(sed -n 's/^sha256 impl \([12]\) \([0-9]*\) MB.s$/\2 (impl \1)/p' <<< "$out")
  [[ -n "$x" && -n "$s" ]] && ok "speed: xxh64 $x MB/s, sha256 $s MB/s" || bad "hash bench" "$out"
else
  bad "hash_test was built"
fi

# examples/sha256sum against coreutils sha256sum: files, stdin, '-',
# names that need escaping, errors (stderr and exit status)
E="$ROOT/examples/build/sha256sum"
if [[ -x $E ]] && command -v sha256sum >/dev/null; then
  d="$TMP/hash/sum"; mkdir -p "$d/dir"
  : > "$d/empty"; printf abc > "$d/abc"; head -c 3000000 /dev/urandom > "$d/big"
  printf x > "$d/back\\slash"; printf y > "$d/new"$'\n'"line"
  args=(empty abc big "back\\slash" "new"$'\n'"line" missing dir -)
  want=$(cd "$d" && sha256sum "${args[@]}" < big 2>&1; echo "rc=$?")
  got=$(cd "$d" && "$E" "${args[@]}" < big 2>&1; echo "rc=$?")
  [[ "$got" == "$want" ]] && ok "sha256sum example = coreutils (files, -, escapes, errors)" || bad "sha256sum example" "$(diff <(echo "$want") <(echo "$got"))"
  got=$(NK_NO_SHANI=1 "$E" < "$d/big")
  [[ "$got" == "$(sha256sum < "$d/big")" ]] && ok "sha256sum example from stdin, NK_NO_SHANI=1" || bad "sha256sum stdin plain" "$got"
else
  skp "sha256sum example vs coreutils" "no sha256sum"
fi
