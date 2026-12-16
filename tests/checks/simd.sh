# simd.sh - cpu_has (simd.inc) and the SSE2 string routines (sourced by run.sh)
echo "== simd: cpu_has and the SSE2 string routines"

if out=$(tools/nkbuild tests/simd/cpu_has_test.asm 2>&1); then
  got=$(tests/simd/build/cpu_has_test)
  flags=" $(grep -m1 '^flags' /proc/cpuinfo | cut -d: -f2) "
  wrong=""
  while read -r name val _; do
    [[ "$name" == unknown || "$name" == require ]] && continue
    if [[ "$flags" == *" $name "* ]]; then want=1; else want=0; fi
    # (Linux calls 0x80000001 ECX bit 5 "abm"; it is the LZCNT bit)
    [[ "$val" == "$want" ]] || wrong+="$name: cpu_has $val, /proc/cpuinfo $want"$'\n'
  done <<< "$got"
  n=$(grep -vc -e '^unknown' -e '^require' <<< "$got")
  [[ -z "$wrong" && $n -eq 30 ]] && ok "cpu_has agrees with /proc/cpuinfo on $n features" || bad "cpu_has vs /proc/cpuinfo" "$wrong"
  grep -qx "unknown 0 ?" <<< "$got" && grep -qx "require sse2 returned" <<< "$got" && grep -qx "avx2 [01] AVX2" <<< "$got" \
    && ok "cpu_name, unknown features, cpu_require of a present feature" || bad "cpu_name / cpu_require" "$got"
else
  bad "cpu_has_test builds" "$out"
fi

# cpu_require of a missing feature: message on stderr, status 1
mkdir -p "$TMP/simd"
cat > "$TMP/simd/need.asm" <<'ASM'
%include "simd.inc"
%include "io.inc"
section .text
global _start
_start:
    cpu_require 7*32 + 3            ; no such feature word: never present
    print_lit "not reached", 10
    sys_exit 0
ASM
if tools/nkbuild "$TMP/simd/need.asm" >/dev/null 2>&1; then
  out=$("$TMP/simd/build/need" 2>&1); st=$?
  [[ $st -eq 1 && "$out" == "error: this program needs a CPU with ?" ]] \
    && ok "cpu_require of a missing feature: error message, status 1" || bad "cpu_require missing" "status $st: $out"
else
  bad "cpu_require test builds"
fi

# nk_strlen, nk_str_chr, nk_mem_eq against Python: random cases and strings
# that end right before a PROT_NONE page; also that no register is changed
if out=$(tools/nkbuild tests/simd/str_simd_test.asm 2>&1); then
  for seed in 1 2; do
    check "SSE2 strlen/str_chr/mem_eq vs Python, page edges (seed $seed)" \
      python3 -I tests/simd/str_simd_model.py tests/simd/build/str_simd_test "$TMP/simd" "$seed"
  done
else
  bad "str_simd_test builds" "$out"
fi
