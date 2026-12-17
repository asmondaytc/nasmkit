---
tags: [getting-started, editor]
---
# Lite XL - Tests and Output

Two things the plugin does without a terminal: it runs your [[test.inc]] tests and marks every failed check at its line, and it runs a program with its output in a panel at the bottom of the editor, optionally after every save (like `nk watch`). The code is `editor/lite-xl/nasmkit/run.lua`, loaded by the plugin ([[Lite XL Workflow]]).

## Keys and commands

| Key | Command | What it does |
|---|---|---|
| F6 | `nasmkit:run-tests` | run the tests of the current file or project (`nk test`), output in the panel "nasmkit tests", failed checks marked |
| Shift+F6 | `nasmkit:run-test-at-caret` | the same, but only the `testcase` the caret is in |
| Shift+F5 | `nasmkit:run-in-panel` | build, then run the program with its output in the panel "nasmkit output" |
| Ctrl+Shift+F5 | `nasmkit:toggle-run-on-save` | run the program into the panel after each successful build on save |
| | `nasmkit:set-run-arguments` | the command-line arguments for Shift+F5 and run on save |
| | `nasmkit:stop-program` | stop the program running in the panel |

All are in the command palette (Ctrl+Shift+P, type `nasmkit`). F5 still runs the program in a terminal, which is what you want for programs that read the keyboard or draw the screen. (The keys avoid Ctrl+F1 to Ctrl+F12, which Xfce uses to switch workspaces. During a debugging session in the editor Shift+F5 stops the session instead, see [[Lite XL - Debugging in the Editor]].)

## Tests (F6, Shift+F6)

F6 saves every modified file, then runs [[nk|nktest]] in the background, the way `nk test` picks what to test:

- the file is in a project (a folder with `nkproject` above it): the project's tests, `tests/*_test.asm`, each built with the project's sources;
- otherwise `NAME_test.asm` itself, or for `NAME.asm` its `NAME_test.asm` next to it.

The output goes into the panel **nasmkit tests** as it comes. When it ends:

- every failed check becomes an error mark (red underline, gutter bar) at the check's line, with the values in the message: `expect_eq rax, 5: left 4, right 5`, `expect_true 0: value 0`, `expect_str rax, rbx: left "abc", right "abd"`, `expect_mem rdi, rsi, 4: first difference at byte 2: left 0x41, right 0x42`;
- a test that crashed or timed out gets a mark at its `testcase "NAME"` line: `test "crashes" crashed: SIGSEGV (invalid memory access) at address 0x0; in calc_test.asm:17`, or `test "loops" timed out (it ran longer than NK_TEST_TIMEOUT seconds, default 10)`;
- a test file that does not build gets the build's marks, as F7 gives them, and the cursor goes to the first error;
- the status bar says `nasmkit: tests: 1 passed, 3 failed  (F4 goes to them)` (or `nasmkit: tests: 0 passed, 0 failed, 1 test program did not build (F4 goes to the errors)`; when nothing ran, `nasmkit: tests: none ran` with nktest's reason in brackets).

F4 and Shift+F4 then walk through the marks. With the caret on a marked line the status bar shows its message. The marks replace those of the last build, like every build.

In the panel, double-click (or press Enter on) a `FAIL` line to go to that test's `testcase` line, or a `FILE:LINE: failed:` line to go to that check.

Shift+F6 finds the `testcase "NAME"` above the caret (stopping at an `endtest`) and runs only it: `nktest FILE -- 'NAME'`. Outside a testcase the status bar says `nasmkit: the caret is not in a testcase`. The test runner picks tests whose name *contains* the text, so `"add"` also runs `"add twice"`.

The panel after F6 on a file with one passing, two failing and one crashing test (the build lines at the top are left out):

```text
$ nktest calc_test.asm      (in /home/you/asm)
built: /home/you/asm/build/calc_test
== calc_test.asm
  PASS  adds two numbers
/home/you/asm/calc_test.asm:11: failed: expect_eq rax, 5
    left:  4 (0x4)
    right: 5 (0x5)
/home/you/asm/calc_test.asm:12: failed: expect_true 0
    value: 0 (0x0)
  FAIL  adds wrong

*** crash: SIGSEGV (invalid memory access) at address 0x0
  at calc_test.asm:17 in nk_program_start
      17 |     mov rax, [rax]
  called from test.asm:376 in run_one
registers:
  ...
  FAIL  crashes (crashed: see the report above)
/home/you/asm/calc_test.asm:23: failed: expect_str rax, rbx
    left:  "abc"
    right: "abd"
  FAIL  strings
4 tests: 1 passed, 3 failed
```

## Output panel (Shift+F5)

Shift+F5 builds the current `.asm` file like F7 (errors are marked and the build stops there), then runs the program in its folder. Its output, stdout and stderr together, streams into the panel **nasmkit output**; the last line gives the exit status and the run time:

```text
$ ./build/hello a 'b c'      (stdin is /dev/null; stopped after 10 s)
out line
err line
[exit status 3, 0.010 s]
```

- **stdin** is `/dev/null`: a program that reads gets end of file at once (a `sys_read` returns 0), as the first line says. Use F5 (a terminal) for programs that read the keyboard.
- **Arguments** come from `config.plugins.nasmkit.run_args`, set with `nasmkit:set-run-arguments` (a prompt) or in `init.lua`. They are shell syntax: `a 'b c'` gives two arguments, `*.txt` is expanded in the program's folder.
- **A crash** is shown as the signal: `[killed by signal 11 (SIGSEGV), 0.004 s]`. (A program that exits with a status above 128 looks the same, as in a shell.)
- **A program that keeps running** is stopped after `config.plugins.nasmkit.panel_timeout` seconds (default 10; 0 = never): `[stopped: still running after 10 s (panel_timeout)]`. `nasmkit:stop-program` stops it earlier (`[stopped after 2.315 s]`), and Shift+F5 again stops the old run before starting the new one. Only the program itself is stopped, not processes it started.
- ANSI colour codes are removed; after 512 KB of output the panel shows `[... output cut: more than 512 KB]` and the rest is read and thrown away.

## Run on save (Ctrl+Shift+F5)

Ctrl+Shift+F5 switches run on save on or off (off when Lite XL starts; `config.plugins.nasmkit.run_on_save = true` in `init.lua` to start with it on). The status bar says `nasmkit: run on save: on` or `off`.

While it is on, every save of a `.asm` or `.inc` file is built in the background by the plugin's build on save ([[Lite XL Workflow#Build on save]]); when that build succeeds, the program it built (the file's, or its project's) runs into the output panel, as with Shift+F5. A failed build runs nothing (the marks show why). If build on save was off, switching run on save on turns it on too (`nasmkit: run on save: on (build on save is on too)`), and switching run on save off turns it off again. The saves F6 does before the tests do not start the program.

## Settings

| Setting | Default | Meaning |
|---|---|---|
| `config.plugins.nasmkit.run_args` | `""` | arguments for Shift+F5 and run on save (shell syntax) |
| `config.plugins.nasmkit.panel_timeout` | `10` | seconds before the program in the panel is stopped; 0 = no limit |
| `config.plugins.nasmkit.run_on_save` | `false` | run the program after each successful build on save |

The test runner has its own time limit for one test, `NK_TEST_TIMEOUT` (default 10 seconds), see [[test.inc]].

## Limits

- Tests: only one F6 run at a time (`nasmkit: the tests are already running`).
- The panel is output only: a program cannot be typed to. Run it with F5 for that.
- Run on save waits for the end of the build that the save started; the plugin tells its feature files about every finished build (whether it worked and the program it built), so the run does not depend on the wording of any message. If a build was already running when you saved, its end may start the program it built before your save's own build runs it again.

## See also
- [[Lite XL Workflow]], [[test.inc]], [[Recipe - Test Your Code]], [[nk]]
