# tests/checks/nkgdb.sh - tools/nkgdb and its gdb commands (tools/nkgdb.py)
# Sourced by tests/run.sh. Drives nkgdb in batch mode on tests/nkgdb/*.asm
# and checks the key lines of each command's output.
echo "== nkgdb (gdb commands)"

if ! command -v gdb >/dev/null; then
  skp "nkgdb" "gdb not installed"
elif ! gdb -nx -batch -ex 'python print(1)' >/dev/null 2>&1; then
  skp "nkgdb Python commands" "this gdb has no Python"
else
  export NKGDB_NO_GDBINIT=1       # independent of the user's ~/.gdbinit
  G=tests/nkgdb
  stop() { grep -n "STOP: $1" "$G/inspect.asm" | cut -d: -f1; }
  # has NAME OUTPUT PATTERN...  - each PATTERN (a bash glob: * any text,
  # \* \[ \] literal) matches a whole line of OUTPUT
  has() {
    local name=$1 out=$2 pat line found missing=""; shift 2
    for pat in "$@"; do
      found=0
      while IFS= read -r line; do
        # shellcheck disable=SC2053
        [[ "$line" == $pat ]] && { found=1; break; }
      done <<< "$out"
      (( found )) || missing+="missing: $pat"$'\n'
    done
    if [[ -z "$missing" ]]; then ok "$name"; else bad "$name" "$missing$(head -60 <<< "$out")"; fi
  }

  # ---- one session on inspect.asm -------------------------------------------
  out=$(tools/nkgdb --batch -b "$(stop regs)" -b "$(stop after)" \
        -ex nk-regs -ex nk-next -ex nk-next -ex nk-regs \
        -ex 'nk-str greeting' -ex 'nk-str greeting 4' -ex 'nk-mem greeting 16' \
        -ex continue \
        -ex 'nk-heap *(long*)&live' -ex 'nk-heap *(long*)&held' \
        -ex 'nk-heap *(long*)&dirty' -ex 'nk-heap *(long*)&early' -ex nk-heap-stats \
        -ex 'nk-vec nums' -ex 'nk-map ages' \
        -ex nk-macro -ex "nk-macro inspect.asm:$(stop macro)" -ex nk-next \
        "$G/inspect.asm" 2>&1)
  has "nkgdb: builds FILE.asm, -b LINE means a line of that file, runs to it" "$out" \
    "Breakpoint 1, _start () at *inspect.asm:$(stop regs)"
  has "nk-regs: registers, flags, no change marks at the first stop" "$out" \
    "rax  0x0000000000000000                    0   rbx  0x0000000000000000                    0" \
    "flags  0x202  CF=0 ZF=0 SF=0 OF=0" \
    "(\* marks registers changed since the previous stop: none recorded yet)"
  has "nk-next steps one line; nk-regs marks the changed register" "$out" \
    "$(( $(stop regs) + 1 ))	    mov r12, -1" \
    "r12\* 0xffffffffffffffff                   -1   r13  0x0000000000000000                    0" \
    "rax  0x0000000000000000                    0   rbx  0x000000000000002a                   42"
  has "nk-str: NUL-terminated and with a length, escapes" "$out" \
    '0x403000: "Hi\\tthere\\n"  (9 bytes, then NUL)' \
    '0x403000: "Hi\\tt"  (4 bytes)'
  has "nk-mem: hex + ASCII lines like xxd" "$out" \
    "0x000000403000: 4869 0974 6865 7265 0a00 * Hi.there..*"
  has "nk-heap: a live small block" "$out" \
    "  state:    LIVE" \
    "  kind:     small block, size class 3 (mem_alloc of 65..128 bytes)" \
    '  header \[p-16\] = 128 (capacity), \[p-8\] = 0x4e4b4c4956450003 = "NKLIVE" | class 3'
  has "nk-heap: freed blocks - held, written after free, on a free list" "$out" \
    "  where:    in the holding area (512 of 513, oldest first): *" \
    "  fill:     the 32 bytes are all 0xDD: no write after the free" \
    "  fill:     WRITTEN AFTER FREE: 1 byte(s) of the 32 bytes differ from 0xDD, the first at offset 5" \
    "  where:    on the free list of class 4: *" \
    "  fill:     bytes 8..255 (0..7 are the free-list link) are all 0xDD: no write after the free" \
    '  header \[p-16\] = 32 (capacity), \[p-8\] = 0x4e4b465245454400 = "NKFREED"'
  has "nk-heap-stats: free lists and holding area" "$out" \
    "mode:          normal" \
    "  class 4   256 bytes: 1" \
    "  class 7  2048 bytes: 2" \
    "holding area:  513 block(s), 1046592 bytes *"
  has "nk-vec: fields and items" "$out" \
    "Vec at 0x405008: len 3, cap 8, esize 8, data 0x*" \
    "  \[0\] 10 (0xa)" "  \[1\] -20 (0xffffffffffffffec)" "  \[2\] 30 (0x1e)"
  has "nk-map: count and \"key\" -> value" "$out" \
    "Map at 0x405028: count 2, cap 16, used 2 (0 deleted), slots 0x*" \
    '  "alice" -> 31 (0x1f)' '  "bob" -> 27 (0x1b)'
  has "nk-macro: the instructions of a macro line, => at pc" "$out" \
    "inspect.asm:$(stop after):  print_lit \"done\", 10                ; STOP: after" \
    "=> 0x* <_start+*>     push   0x1" \
    "   0x* <_start+*>     syscall" \
    "   8 instruction(s), 19 byte(s)" \
    "   1 instruction(s), 5 byte(s), 1 call(s)"
  has "nk-next over a whole macro line" "$out" \
    "$(( $(stop after) + 1 ))	    sys_exit 0"

  # ---- procs: nk-stack, nk-auto -----------------------------------------------
  out=$(tools/nkgdb --batch -a -b add_ages -ex 'nk-stack 2' -ex nk-next "$G/inspect.asm" 2>&1)
  has "nk-stack: return address with the line of the call" "$out" \
    "rsp+0x00  0x* return address <_start+*> (after the call at inspect.asm:$(stop macro))"
  has "nkgdb -a: line instructions and registers after each stop" "$out" \
    "inspect.asm:25:  map_set ages, \"alice\", 31" \
    "=> 0x* <add_ages+8>     push   0x405028" \
    "rbp\* 0x* rsp\* 0x*"

  # ---- nk-why on each kind of crash ---------------------------------------------
  why() {   # why N -> nk-why output for crash case N (N = number of arguments)
    local args=() i
    for ((i = 0; i < $1; i++)); do args+=(x); done
    tools/nkgdb --batch -r -ex nk-why -ex 'nk-heap $rbx' "$G/crash.asm" "${args[@]}" 2>&1
  }
  out=$(why 0)
  has "nk-why: null pointer + offset, the register that held it" "$out" \
    "signal:      SIGSEGV, invalid memory access" \
    "instruction: mov    rax,QWORD PTR \[rbx+0x8\]" \
    "memory:      reads \[rbx+0x8\] = 0x8 (8 bytes)" \
    "               rbx      = 0x0 (0)" \
    "cause:       address 0x8 is in the first page: a NULL pointer plus offset 8 *"
  out=$(why 1)
  has "nk-why + nk-heap: a write to a freed big block" "$out" \
    "memory:      writes \[rbx\] = 0x* (8 bytes)" \
    "cause:       address 0x* is in heap region 0 but in no live block: a FREED block (use after free)*" \
    "  state:    FREED big block (heap region 0, page *)"
  out=$(why 2)
  has "nk-why: past the end of a big block (base + index*8)" "$out" \
    "               rcx\*8    = 0x406 (1030)" \
    "cause:       address 0x* is 64 byte(s) past the END of the heap block 0x* (capacity 8176): *"
  out=$(why 3)
  has "nk-why: write to .rodata" "$out" \
    "cause:       address 0x* is READ-ONLY (msg (section .rodata), r--p): *"
  out=$(why 4)
  has "nk-why: division by zero" "$out" \
    "signal:      SIGFPE, *" "divisor:     rcx = 0" "cause:       DIVISION BY ZERO"
  out=$(why 5)
  has "nk-why: stack overflow" "$out" \
    "cause:       address 0x* is just below the stack: STACK OVERFLOW *"
  out=$(why 6)
  has "nk-why: a pointer read from a freed small block (0xDD fill)" "$out" \
    "               rax      = 0xdddddddddddddddd (-2459565876494606883)" \
    "cause:       address 0xdddddddddddddddd is made of 0xDD bytes: *"
  out=$(why 7)
  has "nk-why: a non-canonical address (text used as a pointer)" "$out" \
    "cause:       address 0x6f6c6c656800000 is not canonical *"
  out=$(why 8)
  has "nk-why: misaligned movaps" "$out" \
    "cause:       movaps needs a 16-byte aligned address and 0x*8 is not: *"
  out=$(why 9)
  has "nk-why: ret to a bad address" "$out" \
    "instruction: none: rip = 0x4d2 is not readable memory" \
    "cause:       the program JUMPED to a bad address. *"

  # NK_HEAP_DEBUG=1: a freed block of any size is in a region
  out=$(NK_HEAP_DEBUG=1 tools/nkgdb --batch -r -ex 'nk-heap $rbx' -ex nk-heap-stats "$G/crash.asm" x 2>&1)
  has "nk-heap / nk-heap-stats with NK_HEAP_DEBUG=1" "$out" \
    "  state:    FREED big block (heap region 0, page 0)" \
    "mode:          NK_HEAP_DEBUG=1 (every block on its own pages)"

  # errors are one line, not a Python trace
  out=$(tools/nkgdb --batch -ex nk-regs -ex 'nk-vec nums' "$G/inspect.asm" 2>&1)
  has "nk-* commands before run: a clear message" "$out" \
    "nk-regs: the program is not running (start it with run, or use break FILE:LINE then run)"
  [[ "$out" != *Traceback* ]] && ok "no Python tracebacks" || bad "no Python tracebacks" "$out"
fi

# the fallback for a gdb without Python must at least load
if command -v gdb >/dev/null; then
  out=$(gdb -nx -batch -x tools/nkgdb.gdb -ex 'help nk-heap' 2>&1)
  [[ "$out" == "nk-heap PTR: the header of a mem_alloc block." ]] && ok "nkgdb.gdb (no-Python fallback) loads" || bad "nkgdb.gdb loads" "$out"
fi
out=$(tools/nkgdb 2>&1); [[ $? -eq 2 && "$out" == usage:* ]] && ok "nkgdb usage error" || bad "nkgdb usage error" "$out"
