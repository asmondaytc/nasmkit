# spawn.inc: running other programs (sourced by tests/run.sh)
echo "== running programs (spawn.inc)"
SP="$TMP/spawn"; mkdir -p "$SP/bin" "$SP/noexec" "$SP/cwd"
printf '#!/bin/sh\necho "hello from PATH: $1 / $2"\n' > "$SP/bin/nkspawn-hello"
printf '#!/bin/sh\necho executable one\n' > "$SP/bin/nkspawn-both"
printf 'echo "no shebang $1"\n' > "$SP/bin/nkspawn-noshebang"
printf '#!/bin/sh\necho in the current directory\n' > "$SP/cwd/nkspawn-cwd"
chmod 755 "$SP/bin/"* "$SP/cwd/"*
printf '#!/bin/sh\necho wrong one\n' > "$SP/noexec/nkspawn-both"
printf '#!/bin/sh\necho x\n' > "$SP/noexec/nkspawn-noexec"
chmod 644 "$SP/noexec/"*
out=$(cd "$SP/cwd" && PATH="$SP/noexec:$SP/bin:/usr/bin:/bin" NKSPAWN_X=hello timeout 60 "$ROOT/tests/build/spawn_test" 2>&1)
if diff <(echo "$out") tests/spawn_test.expected >"$TMP/d"; then
  ok "run/capture/spawn/wait/pipe_run: statuses, signals, PATH, sizes, 1 MiB both ways, timeouts, no fd leaks or zombies"
else bad "spawn.inc main checks" "$(head -20 "$TMP/d")"; fi
out=$(NKSPAWN_X=hello tests/build/spawn_test noenv 2>&1)
[[ "$out" == $'from /proc/self/environ: 0 [hello\n]\nagain (cached): 0 [hello\n]' ]] && ok "environment without args_init (/proc/self/environ)" || bad "spawn noenv" "$out"
want=$'0 [lift ok]\n0 [0\n1\n2\n3\n]'
out=$(tests/build/spawn_test lift 2>&1); [[ "$out" == "$want" ]] && ok "run_capture with stdin and stdout closed (pipes land on fds 0 and 1)" || bad "spawn lift" "$out"
out=$(tests/build/spawn_test lift0 2>&1); [[ "$out" == "$want" ]] && ok "run_capture with stdin closed" || bad "spawn lift0" "$out"
out=$(NKSPAWN_X=hi tests/build/spawn_main_test 2>&1; NKSPAWN_X=hi tests/build/spawn_main_test x 2>&1)
[[ "$out" == $'main: 0 [hi\n]false: 1\nmain: 0 [hi\n]false: 1' ]] && ok "spawn.inc in a libc main program (with and without args_init_main)" || bad "spawn in main" "$out"

# cmd_split (run_cmd) against Python's shlex.split, hand-picked and random lines
n=$(python3 -I - "$SP" <<'PY'
import random, shlex, sys
d = sys.argv[1]
cases = ["", " ", "a", "a b", "  a   b  ", "a\tb\nc\rd", "'a b'", '"a b"', "a'b c'd", 'a"b c"d',
         "''", '""', "a '' b", 'a "" b', "'", '"', "a'", "\\", "a\\", "a\\ b", "\\'", '\\"',
         '"\\""', '"\\\\"', '"\\x"', "'\\'", "'\\\\'", '"a\\', "'it''s'", "x\\\ny", '"$HOME" *.c',
         "echo 'hello world' \"and $X\" \\$y", "é 'ü ß'", "a\vb\fc", "#comment x", "a#b", "a;b|c>d"]
random.seed(7)
alpha = ["a", "b", " ", "\t", "\n", "'", '"', "\\", "é", "x", "#", "$"]
for _ in range(3000):
    cases.append("".join(random.choice(alpha) for _ in range(random.randint(0, 14))))
exp = []
for c in cases:
    try:
        exp.append("".join(w + "\x01" for w in shlex.split(c)) + "\x02")
    except ValueError:
        exp.append("ERR 22\x02")
open(d + "/split.in", "wb").write(b"".join(c.encode() + b"\0" for c in cases))
open(d + "/split.expected", "wb").write("".join(exp).encode())
print(len(cases))
PY
)
tests/build/spawn_test split < "$SP/split.in" > "$SP/split.out" 2>&1
if cmp -s "$SP/split.out" "$SP/split.expected"; then ok "cmd_split matches Python shlex.split on $n lines"
else bad "cmd_split vs shlex" "$(cmp "$SP/split.out" "$SP/split.expected")"; fi
out=$(cd "$SP/cwd" && PATH="$SP/noexec:$SP/bin:/usr/bin:/bin" "$ROOT/tests/build/spawn_test" abi 2>&1 | grep -v "^hello from PATH")
[[ "$out" == "24 routines called, 0 ABI failures" ]] && ok "spawn routines keep rbx rbp r12-r15 rsp and DF (also across the shared-memory child)" || bad "spawn ABI" "$out"

# examples/par: a parallel job runner built on spawn_io / wait_any / kill_pid
P=examples/build/par
out=$(seq 1 50 | sed 's/^/echo job /' | $P -j 4 | sort -n -k2 | awk '{print $2}' | tr '\n' ' ')
[[ "$out" == "$(seq 1 50 | tr '\n' ' ')" ]] && ok "par: 50 jobs, every output there" || bad "par: 50 jobs" "$out"
: > "$SP/conc"
yes "sh -c 'echo + >> $SP/conc; sleep 0.2; echo - >> $SP/conc'" | head -9 | $P -j 3
max=$(awk '/\+/{n++} /-/{n--} n>m{m=n} END{print m}' "$SP/conc")
[[ "$max" == 3 && $(wc -l < "$SP/conc") == 18 ]] && ok "par -j 3: never more than 3 jobs at once" || bad "par -j 3" "max $max, $(wc -l < "$SP/conc") lines"
out=$(printf 'sh -c "echo a1; sleep 0.2; echo a2"\nsh -c "sleep 0.1; echo b1; sleep 0.2; echo b2"\n' | $P -j 2 | tr '\n' ' ')
[[ "$out" == "a1 a2 b1 b2 " || "$out" == "b1 b2 a1 a2 " ]] && ok "par: output of each job in one piece" || bad "par grouping" "$out"
out=$(printf 'cat\necho after\n' | $P -j 1); [[ "$out" == "after" ]] && ok "par: jobs read /dev/null, not the command list" || bad "par stdin" "$out"
start=$(date +%s%N)
err=$(printf 'true\nsh -c "exit 3"\nnkspawn-no-such-command\necho "bad\nsleep 5\nsh -c "echo e >&2; kill -TERM $$"\n' | $P -j 6 -t 1 2>&1 >/dev/null); rc=$?
ms=$(( ($(date +%s%N) - start) / 1000000 ))
want='par: [cannot run: No such file or directory] nkspawn-no-such-command
par: [cannot run: Invalid argument] echo "bad
par: [exit 3] sh -c "exit 3"
e
par: [signal 15] sh -c "echo e >&2; kill -TERM $$"
par: [timed out] sleep 5
par: 5 of 6 jobs failed'
[[ "$(sort <<< "$err")" == "$(sort <<< "$want")" && $rc -eq 1 && $ms -lt 3000 ]] && ok "par: failures, signals, -t timeout reported; exit status 1" || bad "par failures" "rc=$rc ${ms}ms
$err"
