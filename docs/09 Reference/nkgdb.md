---
tags: [reference, debugging, tools]
aliases: [nk-regs, nk-why, nk-macro, nk-heap]
---
# nkgdb

`tools/nkgdb` starts gdb set up for nasmkit programs: Intel syntax, no paging, no debuginfod questions, and a set of `nk-*` commands that know about nasmkit: registers with change marks, strings, hex dumps, the stack explained, heap blocks, Vecs and Maps, what a macro line expanded to, stepping over a whole macro line, and an explanation of a crash. It is plain gdb underneath: every gdb command works as before. The commands are in `tools/nkgdb.py` (gdb's Python extension language); the walkthrough is in [[Debugging with edb and gdb#nkgdb: gdb with nasmkit commands]].

## Usage

```sh
nkgdb [OPTIONS] PROGRAM|FILE.asm|PROJECT-DIR [PROGRAM ARGUMENTS...]
```

`FILE.asm` and a project directory are built with [[Building with nkbuild|nkbuild]] first (its output goes to stderr; a failed build stops nkgdb). A program file is used as it is. Arguments after the program are the program's own (`nkgdb build/wc notes.txt`).

| Option | Meaning |
|---|---|
| `-b LOC` | breakpoint: `FILE:LINE`, a label (`show`, `_start`), or a bare `LINE`, which means a line of the `FILE.asm` you gave (not "the current file", which in gdb is often a library file, see [[Debugging with edb and gdb#Always name the file in a line breakpoint]]). Repeatable. With a `-b` the program is started and runs to the first breakpoint. |
| `-r` | start the program at once (`run`) |
| `-t` | TUI: the source window above the command line (`gdb -tui`, `layout src`) |
| `-T` | TUI with the register window (`layout regs`) |
| `-a` | after every stop print the instructions of the current line and the registers (`nk-auto on`) |
| `-ex CMD`, `-x FILE` | gdb commands, run after the start-up and after `run`; repeatable, kept in order |
| `--batch` | run the commands and exit (for scripts and tests) |
| `-h`, `--help` | the usage text |
| `--` | the end of the options: the next word is the program, even if it starts with `-` |

Your `~/.gdbinit` is still read, after nkgdb's settings, so yours win (`NKGDB_NO_GDBINIT=1` skips it; the tests do, so that they do not depend on your settings). To have the commands in a plain gdb session too, add to `~/.gdbinit`:

```text
source /path/to/nasmkit/tools/nkgdb.py
```

From Lite XL, Shift+F9 runs `nkgdb -t` with your F8 breakpoints ([[Lite XL Workflow#Debugging (F9, Shift+F9)]]), and Ctrl+Shift+F9 debugs inside the editor itself, with the same commands underneath ([[Lite XL - Debugging in the Editor]]).

### TUI or not

The TUI shows the source and the registers in windows, but the program's own output is written into the same terminal and scribbles over them (Ctrl+L redraws). Without the TUI nothing gets mixed up, and `-a` gives the useful part of a register window: after every `next`, `step` or `nk-next` you see the instructions of the new line and the registers, with the changed ones marked. That is why nkgdb starts plain unless you ask for `-t` or `-T`. A program that draws the screen itself (ncurses, `term_ansi.inc`) is best debugged plain, with its output redirected: `run > out.txt`.

## The commands

`ADDR` and `PTR` are gdb expressions: a label (`nums`: the commands take its address, since labels have no type in gdb), a register (`$rbx`), a number (`0x405008`) or any expression (`$rsp+16`, `*(long*)&head` for the value stored at the label `head`). `nk-help` lists the commands, `help nk-heap` describes one.

| Command | Shows |
|---|---|
| `nk-regs` | the 16 general registers in hex and signed decimal, `rip` with its source line, the flags ZF CF SF OF decoded; `*` (and colour) marks what changed since the previous stop |
| `nk-str ADDR [LEN]` | the string at ADDR up to its NUL, or exactly LEN bytes; `\n`, `\t`, `\x01` escapes |
| `nk-mem ADDR [N]` | N bytes (default 64) as hex and ASCII, 16 per line, like `xxd` |
| `nk-stack [N]` | N qwords (default 12) from `rsp`, each explained: return address with the line of the call, saved `rbp` of a [[proc]] frame, label, string, heap block, pointer into the stack |
| `nk-heap PTR` | a [[mem_alloc]] block: LIVE or FREED, size class or big block, capacity; for a freed small block whether it waits in the holding area or is on a free list, and whether its 0xDD fill is intact; for a freed big block that its pages have no access |
| `nk-heap-stats` | the allocator: mode, free blocks per size class, the holding area, the regions |
| `nk-vec ADDR [N]` | a [[vec.inc|Vec]]: len, cap, esize, data and the first N items (default 10) |
| `nk-map ADDR [N]` | a [[map.inc|Map]]: count, cap, deleted slots, the first N entries (default 20) as `"key" -> value` |
| `nk-macro [LOC]` | the machine instructions of the current source line, or of `FILE:LINE` / `LINE` / a label: what a macro call expanded to; `=>` marks the next instruction |
| `nk-next` | run until the program leaves the current line's addresses, stepping over calls; stops early at a breakpoint, a signal or the end |
| `nk-why` | after a crash: the faulting instruction, the memory address it used worked out from the registers, and the likely cause |
| `nk-auto on\|off` | `nk-macro` and `nk-regs` after every stop (what `-a` turns on) |

The transcripts below are real `nkgdb --batch` runs of this program (paths shortened to `/home/you/asm/`). It has a bug: `show` does not check whether the name was found.

```nasm
; people.asm - records on the heap, found by name through a Map
%include "io.inc"
%include "heap.inc"
%include "map.inc"
%include "proc.inc"

section .bss
people: resb Map_size

section .text
global _start

; add_person(rdi = name, rsi = age): a 16-byte record {age, visits}
proc add_person, name, age
    uses rbx
    mem_alloc_zero 16
    mov rbx, rax
    mov rax, [age]
    mov [rbx], rax                  ; record.age
    map_set people, [name], rbx
    return
endproc

; show(rdi = name): print the person's age
proc show, name
    uses rbx
    map_get people, [name]
    mov rbx, rax                    ; the record (0 if the name is unknown!)
    print_cstr [name]
    print_lit " is "
    print_udec qword [rbx]
    print_lit " years old", 10
    return
endproc

_start:
    map_init people
    lea rdi, [ada]
    mov esi, 36
    call add_person
    lea rdi, [alan]
    mov esi, 41
    call add_person
    lea rdi, [ada]
    call show
    lea rdi, [grace]
    call show                       ; grace was never added
    sys_exit 0

section .rodata
ada:   db "ada", 0
alan:  db "alan", 0
grace: db "grace", 0
```

```text
$ ./build/people
ada is 36 years old
grace is Segmentation fault         ./build/people
```

### nk-why

```text
$ nkgdb -r people.asm
...
Program received signal SIGSEGV, Segmentation fault.
0x0000000000401079 in show () at /home/you/asm/people.asm:31
31	    print_udec qword [rbx]
(gdb) nk-why
signal:      SIGSEGV, invalid memory access
where:       people.asm:31 in show+64   print_udec qword [rbx]
instruction: push   QWORD PTR [rbx]
memory:      reads [rbx] = 0x0 (8 bytes)
               rbx      = 0x0 (0)
cause:       address 0x0 is in the first page: a NULL pointer
             rbx = 0: the pointer was never set, or set from a failed call (0 = out of memory?)
(gdb) bt
#0  0x0000000000401079 in show () at /home/you/asm/people.asm:31
#1  0x00000000004010df in _start () at /home/you/asm/people.asm:47
```

`rbx` came from `map_get`, which returns 0 for a name that is not there. The causes nk-why recognises:

| Cause | How it is recognised |
|---|---|
| NULL pointer (+ offset: a field of a null struct) | address below 4096 |
| pointer read from a freed small block | the address is made of 0xDD bytes, the fill of freed blocks |
| garbage used as a pointer | the address is not canonical (not a possible address) |
| use of a freed big block | the address is in a heap region but in no live block |
| past the end of a big block (and how far) | the address is in the guard page after a live block |
| stack overflow | the address is just below the stack |
| write to `.rodata` or code | the address is mapped read-only |
| misaligned SSE access (C function, unaligned stack) | `movaps`/`movdqa` with an address that is not a multiple of 16 |
| division by zero, or a quotient that does not fit | SIGFPE: the divisor is shown |
| jump to a bad address (unbalanced stack before `ret`) | `rip` itself is not readable |
| a register clobbered by a macro | the null base register is one of rax, rcx, rdx, rsi, rdi, r8-r11 |

With `NK_HEAP_DEBUG=1` ([[heap.inc#Debug mode: NK_HEAP_DEBUG=1]]) every block is a big block, so a use after free or a write past the end of any block crashes at once, and nk-why names it. A real run on a read past the end of a 5000-byte block:

```text
instruction: mov    rax,QWORD PTR [rbx+rcx*8]
memory:      reads [rbx+rcx*8] = 0x7efff7e02040 (8 bytes)
               rbx      = 0x7efff7e00010 (139637840412688)
               rcx*8    = 0x406 (1030)
cause:       address 0x7efff7e02040 is 64 byte(s) past the END of the heap block 0x7efff7e00010 (capacity 8176): it runs into the guard page. An index or length is too big (off by one?)
```

### nk-macro and nk-next

```text
$ nkgdb -b 20 people.asm
Breakpoint 1, add_person () at /home/you/asm/people.asm:20
20	    map_set people, [name], rbx
(gdb) nk-macro
people.asm:20:  map_set people, [name], rbx
=> 0x401023 <add_person+35>  push   0x405008
   0x401028 <add_person+40>  push   QWORD PTR [rbp-0x8]
   0x40102b <add_person+43>  push   rbx
   0x40102c <add_person+44>  pop    rdx
   0x40102d <add_person+45>  pop    rsi
   0x40102e <add_person+46>  pop    rdi
   0x40102f <add_person+47>  call   0x401e40 <nk_map_set>
   7 instruction(s), 17 byte(s), 1 call(s)
(gdb) nk-next
21	    return
```

The macro's arguments are pushed and popped into `rdi`, `rsi`, `rdx` ([[How Macro Arguments Are Passed]]); `[name]` is `[rbp-0x8]`, the proc's argument slot. `nk-macro show` or `nk-macro people.asm:31` shows another line without going there.

`next` usually steps over a macro line too. `nk-next` only compares addresses (it runs instruction by instruction, stepping over calls, until `rip` leaves the line's address range), so labels or backward jumps inside a macro's expansion cannot mislead it; a line that loops for a very long time is stopped after 200000 instructions with a message.

### nk-regs

After the `nk-next` above:

```text
(gdb) nk-regs
rax* 0x00007ffff7fe71a8      140737354035624   rbx  0x00007ffff7fe7010      140737354035216
rcx* 0x00007ffff7fe7010      140737354035216   rdx* 0x0000000000000001                    1
rsi* 0x0000000000403012              4206610   rdi* 0x00007ffff7fe7243      140737354035779
rbp  0x00007fffffffddc0      140737488346560   rsp  0x00007fffffffdda8      140737488346536
r8*  0x0000000000403012              4206610   r9*  0x00007ffff7fe7250      140737354035792
r10  0x0000000000000022                   34   r11  0x0000000000000246                  582
r12  0x0000000000000000                    0   r13  0x0000000000000000                    0
r14  0x0000000000000000                    0   r15  0x0000000000000000                    0
rip  0x0000000000401034  <add_person+52>  people.asm:21
flags* 0x202  CF=0 ZF=0 SF=0 OF=0
```

One `map_set` changed `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`, `r9` and the flags: the [[Clobbered Registers]] rule at work. `rbx` survived (the proc saved it with `uses rbx`).

### nk-heap, nk-mem, nk-map

```text
(gdb) nk-heap $rbx
block 0x7ffff7fe7010
  state:    LIVE
  kind:     small block, size class 0 (mem_alloc of 1..16 bytes)
  capacity: 16 bytes  (0x7ffff7fe7010 .. 0x7ffff7fe701f)
  header [p-16] = 16 (capacity), [p-8] = 0x4e4b4c4956450000 = "NKLIVE" | class 0
(gdb) nk-mem $rbx 16
0x7ffff7fe7010: 2400 0000 0000 0000 0000 0000 0000 0000  $...............
(gdb) continue
Breakpoint 1, add_person () at /home/you/asm/people.asm:20
20	    map_set people, [name], rbx
(gdb) nk-map people
Map at 0x405008: count 1, cap 16, used 1 (0 deleted), slots 0x7ffff7fe7030
  "ada" -> 140737354035216 (0x7ffff7fe7010)  -> heap block, live, capacity 16
```

The record holds 36 (0x24) in its first qword. Freed blocks, from the nkgdb tests (`tests/nkgdb/inspect.asm`):

```text
(gdb) nk-heap *(long*)&dirty
block 0x7ffff7eef9e0
  state:    FREED
  kind:     small block, size class 1, capacity 32 bytes
  where:    in the holding area (513 of 513, oldest first): not handed out again until about 1048544 more bytes of small blocks are freed
  fill:     WRITTEN AFTER FREE: 1 byte(s) of the 32 bytes differ from 0xDD, the first at offset 5
  header [p-16] = 32 (capacity), [p-8] = 0x4e4b465245454400 = "NKFREED"
(gdb) nk-heap *(long*)&early
block 0x7ffff7fe7010
  state:    FREED
  kind:     small block, size class 4, capacity 256 bytes
  where:    on the free list of class 4: the next mem_alloc of that size may hand it out again
  fill:     bytes 8..255 (0..7 are the free-list link) are all 0xDD: no write after the free
  header [p-16] = 256 (capacity), [p-8] = 0x4e4b465245454400 = "NKFREED"
```

The heap itself finds that write only when the block leaves the holding area, much later; `nk-heap` sees it as soon as you look. See [[heap.inc]] for the block layout.

`nk-heap-stats`, `nk-heap` and `nk-why` read the allocator's variables (`free_lists`, `hold_count`, the region tables). They are local labels of `lib/heap.asm`; nkbuild keeps them (it strips only `..@` and dotted labels, see [[Debugging with edb and gdb#Function names in backtraces]]), and nkgdb.py reads them from the program's ELF symbol table. In a program without the heap, or a stripped one, `nk-heap` still decodes the block header but cannot say whether a freed block is held or on a free list.

### nk-stack

Stopped in `show` (the crash above):

```text
(gdb) nk-stack 6
rsp = 0x7fffffffdda0   rbp = 0x7fffffffddc0   rsp mod 16 = 0
rsp+0x00  0x0000000000000001
rsp+0x08  0x0000000000000000
rsp+0x10  0x0000000000000029
rsp+0x18  0x0000000000403018  -> <grace> "grace"
rsp+0x20  0x0000000000000000  saved rbp (proc frame)
rsp+0x28  0x00000000004010df  return address <_start+69> (after the call at people.asm:47)
```

`rsp+0x18` is the proc's argument `name` (stored at `rbp-8`), `rsp+0x20` the caller's `rbp` (0 in `_start`) and `rsp+0x28` the return address.

### nk-str

From `tests/nkgdb/inspect.asm`, where `greeting` is `cstr greeting, "Hi", 9, "there", 10`:

```text
(gdb) nk-str greeting
0x403000: "Hi\tthere\n"  (9 bytes, then NUL)
(gdb) nk-str greeting 4
0x403000: "Hi\tt"  (4 bytes)
```

Use the length form for pointer + length strings ([[Strings - Length vs NUL-terminated]]), which have no NUL.

### nkgdb -a

```text
$ nkgdb -a -b 30 people.asm
Breakpoint 1, show () at /home/you/asm/people.asm:30
30	    print_lit " is "
people.asm:30:  print_lit " is "
=> 0x401064 <show+43>        push   0x1
   0x401066 <show+45>        push   0x403000
   0x40106b <show+50>        push   0x4
   0x40106d <show+52>        pop    rdx
   0x40106e <show+53>        pop    rsi
   0x40106f <show+54>        pop    rdi
   0x401070 <show+55>        mov    eax,0x1
   0x401075 <show+60>        syscall
rax  0x0000000000000003                    3   rbx  0x00007ffff7fe7010      140737354035216
...
rip  0x0000000000401064  <show+43>  people.asm:30
flags  0x216  CF=0 ZF=0 SF=0 OF=0  (also PF AF)
```

## Without Python

nkgdb checks whether gdb can run Python (Debian's gdb can). If not, it loads `tools/nkgdb.gdb` instead: simple versions of the same commands made of plain gdb commands (`nk-regs` is `info registers`, `nk-heap` prints the two header words, `nk-macro` is `x/12i $pc`), without the explanations.

## Tests

`tests/checks/nkgdb.sh` runs nkgdb in batch mode on `tests/nkgdb/inspect.asm` and `tests/nkgdb/crash.asm` and checks the key output lines of every command, including every nk-why cause above except the clobbered-register hint ([[Running the Tests]]).

## See also
- [[Debugging with edb and gdb]]
- [[Debug Info and .nolist Macros]]
- [[heap.inc]]
- [[crash_report]]
- [[Troubleshooting]]
