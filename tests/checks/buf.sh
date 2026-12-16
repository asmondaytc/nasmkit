# buf.sh - buf.inc, the growable byte buffer (sourced by run.sh)
echo "== buf: growable buffer, buf_print, buf_write"

T=tests/build/buf_test
if [[ -x $T ]]; then
  check "buf: 12 random scripts of 3000 operations = Python model (add, numbers, print, reserve/commit, self-append, clear, free, flush)" \
    python3 -I tests/buf_model.py ops "$ROOT/$T" 1 12
  check "buf: 40 MiB built and written in one buf_write through a slow pipe, a timer interrupting the write" \
    python3 -I tests/buf_model.py big "$ROOT/$T" 40
  out=$($T abi 2>&1)
  [[ "$out" == "abi: 19 calls, 0 failures" ]] && ok "buf routines keep rbx, rbp, r12-r15, rsp, DF" || bad "buf ABI" "$out"
  out=$($T commit 2>&1); rc=$?
  [[ $rc == 1 && "$out" == *"committed 64"*"buf_commit: more bytes than buf_reserve made room for"* && "$out" != *"not reached"* ]] \
    && ok "buf_commit past the reserved room stops the program" || bad "buf_commit misuse" "rc=$rc $out"
  out=$($T oom 2>&1); rc=$?
  [[ $rc == 1 && "$out" == "nasmkit: out of memory (buf)" ]] && ok "buf: out of memory stops with a message" || bad "buf oom" "rc=$rc $out"
else
  bad "buf_test was built"
fi
mkdir -p "$TMP/buf"
for seed in 1 2; do
  if python3 -I tests/buf_model.py fmt "$TMP/buf" $seed && tools/nkbuild "$TMP/buf/bfmt.asm" >/dev/null 2>&1; then
    out=$("$TMP/buf/build/bfmt" 2>&1)
    [[ "$out" == "300 cases, 0 differ" ]] && ok "buf_print = sprint on 300 random formats (seed $seed; growing inside a call, from an empty buffer)" || bad "buf_print vs sprint (seed $seed)" "$(head -5 <<< "$out")"
  else
    bad "buf_print vs sprint program builds (seed $seed)"
  fi
done
