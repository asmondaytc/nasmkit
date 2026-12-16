# Lesson 15 (the everyday loop): what the lesson shows from nklint and nk test
# is what they really print for course/15-everyday/first_try.asm.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== course lesson 15 (tests, nklint, the bugs of first_try.asm)"
D=course/15-everyday
out=$(cd $D && python3 -I "$ROOT/tools/nklint" first_try.asm 2>&1); rc=$?
want='first_try.asm:78: warning: rax is read here, but `print` on line 77 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
first_try.asm:58: warning: writes 8 bytes at Reading.unit, which has 1: overwrites Reading.ok [nklint]'
[[ $rc -eq 1 && "$out" == "$want" ]] && ok "lesson 15: nklint finds first_try.asm's clobbered rax and its 8-byte write into a 1-byte field, as the lesson shows" || bad "lesson 15 nklint" "$(diff <(echo "$out") <(echo "$want") | head -6)"
out=$(cd $D && "$ROOT/tools/nk" test first_try.asm 2>/dev/null); rc=$?
out=$(sed "s|$ROOT/$D/||" <<< "$out")
want='== first_try_test.asm
first_try_test.asm:12: failed: expect_eq rax, 7
    left:  70 (0x46)
    right: 7 (0x7)
  FAIL  parse_num reads one digit
first_try_test.asm:17: failed: expect_eq rax, 451
    left:  4510 (0x119e)
    right: 451 (0x1c3)
  FAIL  parse_num reads several digits and stops at a letter
first_try_test.asm:23: failed: expect_eq rax, 1
    left:  0 (0x0)
    right: 1 (0x1)
  FAIL  a reading in Fahrenheit
  PASS  a word is not a reading
4 tests: 1 passed, 3 failed'
[[ $rc -eq 1 && "$out" == "$want" ]] && ok "lesson 15: nk test on first_try.asm fails the three tests the lesson shows, exit 1" || bad "lesson 15 nk test first_try" "rc=$rc $(diff <(echo "$out") <(echo "$want") | head -8)"
out=$(cd $D && "$ROOT/tools/nk" test reading.asm 2>/dev/null); rc=$?
[[ $rc -eq 0 && "$out" == *"== reading_test.asm"*"5 tests: 5 passed, 0 failed" ]] && ok "lesson 15: nk test on the fixed reading.asm passes" || bad "lesson 15 nk test reading" "rc=$rc $out"
