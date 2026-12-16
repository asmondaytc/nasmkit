# str.inc's SIMD searches: mem_find, mem_find_nocase, mem_chr, mem_rchr,
# mem_count against byte loops, buffers ending at a PROT_NONE page.
echo "== memory search (mem_find, mem_chr, mem_count ...)"
M=tests/build/memfind_test
out=$(timeout 60 $M 2>&1)
[[ "$out" =~ ^100000\ cases\ \((AVX2|SSE2)\),\ [0-9]{4,}\ found:\ wrong\ find\ 0,\ nocase\ 0,\ chr\ 0,\ rchr\ 0,\ count\ 0$ ]] \
  && ok "mem_find/_nocase/chr/rchr/count = byte loops, 100000 random cases, no read past the end (${BASH_REMATCH[1]})" || bad "memory search" "$out"
out=$(timeout 60 $M sse2 2>&1)
[[ "$out" =~ ^100000\ cases\ \(SSE2\),\ [0-9]{4,}\ found:\ wrong\ find\ 0,\ nocase\ 0,\ chr\ 0,\ rchr\ 0,\ count\ 0$ ]] \
  && ok "the same with the SSE2 code (CPUs without AVX2)" || bad "memory search, SSE2" "$out"
