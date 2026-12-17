# test.inc, nktest and nk test: unit tests for programs written with the kit.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== unit tests (test.inc, nk test)"
D=tests/testinc
if out=$(tools/nkbuild $D/calc_test.asm 2>&1) && [[ "$out" != *warning* ]]; then ok "a test file builds (with the program it tests %included; test rax, rax still the instruction, no warnings)"; else bad "test file builds" "$out"; fi
out=$(cd $D && NK_TEST_TIMEOUT=1 ./build/calc_test 2>"$TMP/ti.err"); rc=$?
out=$(sed "s|$ROOT/||" <<< "$out")
if [[ $rc -eq 1 ]] && diff <(echo "$out") $D/calc_test.expected > "$TMP/d"; then ok "the runner: PASS/FAIL lines, each failed check with its line, text and both values, summary, exit 1"; else bad "test runner output" "rc=$rc $(head -8 "$TMP/d")"; fi
[[ "$(cat "$TMP/ti.err")" == *"*** crash: SIGSEGV"*"at calc.asm:11 in crash"* ]] && ok "a crash in a test: the crash report shows the line, the other tests still run" || bad "test crash report" "$(head -3 "$TMP/ti.err")"
out=$(cd $D && ./build/calc_test adds instr 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *"PASS  adds two numbers"*"PASS  the instruction test still works"*"2 tests: 2 passed, 0 failed" ]] && ok "arguments pick tests by part of their name; all passed: exit 0" || bad "test filter" "rc=$rc $out"
out=$(cd $D && ./build/calc_test zzz 2>&1); rc=$?
[[ $rc -eq 1 && "$out" == "no tests to run" ]] && ok "no test matches: says so, exit 1" || bad "test filter none" "rc=$rc $out"
out=$(cd $D && NK_TEST_NOFORK=1 ./build/calc_test adds every 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *"2 tests: 2 passed"* ]] && ok "NK_TEST_NOFORK=1 runs the tests in one process (for a debugger)" || bad "NK_TEST_NOFORK" "rc=$rc $out"
tools/nkbuild $D/regs_test.asm >/dev/null 2>&1
out=$($D/build/regs_test 2>&1)
[[ "$out" == *"PASS  a passing check keeps everything"*"failed: expect_eq rcx, 1"*"FAIL  a failing check keeps everything"*"1 passed, 1 failed" && "$out" != *"expect_mem"* ]] && ok "checks keep all 16 general registers, the flags and xmm0-15, passing or failing" || bad "checks keep registers" "$out"
out=$(cd $D && "$ROOT/tools/nk" test calc.asm -- adds 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *"== calc_test.asm"*"PASS  adds two numbers"* ]] && ok "nk test FILE.asm runs FILE_test.asm" || bad "nk test file" "rc=$rc $out"
# a project from the template comes with a test; nk test builds it without src/main.asm
out=$(cd "$TMP" && "$ROOT/tools/nk" new project tproj >/dev/null && cd tproj && "$ROOT/tools/nk" test 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *"== tests/greet_test.asm"*"2 tests: 2 passed, 0 failed"* ]] && ok "nk test in a new project: tests/*_test.asm with the project's sources minus the entry point" || bad "nk test project" "rc=$rc $out"
cat >> "$TMP/tproj/tests/greet_test.asm" <<'T'
testcase "a wrong expectation"
    invoke count_chars, "aaa", 'a'
    expect_eq rax, 2
endtest
T
out=$(cd "$TMP/tproj" && make test 2>&1 NKTEST="$ROOT/tools/nktest" NKBUILD="$ROOT/tools/nkbuild"); rc=$?
[[ $rc -ne 0 && "$out" == *"FAIL  a wrong expectation"* ]] && ok "make test in the project: a failing test fails the make" || bad "make test" "rc=$rc $out"
# a folder with several programs and their tests: nk test runs every *_test.asm
mkdir -p "$TMP/tdir" && cp $D/calc.asm $D/calc_test.asm "$TMP/tdir/" && cp "$TMP/tdir/calc.asm" "$TMP/tdir/other.asm"
out=$(cd "$TMP/tdir" && "$ROOT/tools/nk" test -- adds 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *"== calc_test.asm"*"PASS  adds two numbers"* ]] && ok "nk test in a folder with several programs runs its *_test.asm files" || bad "nk test folder" "rc=$rc $out"
# a program that uses the C library (main): the runner comes in through main
out=$("$ROOT/tools/nk" test $D/money.asm 2>&1 | cat); rc=${PIPESTATUS[0]}
[[ "$out" == *"PASS  dollars with cents"*"PASS  dollars below one"*$'hello from printf\n  PASS  printf output comes before the PASS line'*"3 tests: 3 passed, 0 failed"* ]] && ok "a C-library program (main, printf, snprintf) is tested the same way; printf output is flushed before its PASS line, also into a pipe" || bad "test a libc program" "$out"
tools/nkbuild $D/money.asm >/dev/null 2>&1
[[ "$("$D/build/money" 98765)" == '$987.65' ]] && ok "the C-library program itself still runs normally" || bad "money program"
# a project's source patterns are the project's, wherever nk test is run from
rm -rf "$TMP/nkt_far"; mkdir -p "$TMP/nkt_far/other/src"
tools/nknew project "$TMP/nkt_far/demo" >/dev/null 2>&1; touch "$TMP/nkt_far/other/src/zzz.asm"
out=$(cd "$TMP/nkt_far/other" && "$ROOT/tools/nk" test "$TMP/nkt_far/demo" 2>&1)
[[ "$out" == *"passed, 0 failed"* ]] && ok "nk test PROJECT from another folder: the project's own sources (not the folder's)" || bad "nk test from elsewhere" "$out"
