# nklint's size checks: memory accesses that do not fit the struct field or
# data label they address (tools/nklint_sizes.py).
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== nklint sizes (struct fields, data labels)"
out=$(python3 -I tests/nklint_sizes_cases.py 2>&1)
[[ "$out" == *" cases, 0 wrong" ]] && ok "nklint sizes: $(tail -1 <<< "$out" | cut -d' ' -f1) cases: writes past a field, partial writes and reads, macro arguments, data labels, kit structs from includes, nested structs, arrays, SIMD, buffers left alone" || bad "nklint size cases" "$out"
