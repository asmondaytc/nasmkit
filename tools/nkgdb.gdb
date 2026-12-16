# tools/nkgdb.gdb - simple nk-* commands for a gdb WITHOUT Python  (nasmkit)
# nkgdb loads this only when gdb cannot run tools/nkgdb.py. The commands
# take addresses (use &label for a label).

define nk-regs
  info registers rax rbx rcx rdx rsi rdi rbp rsp r8 r9 r10 r11 r12 r13 r14 r15 rip eflags
end
document nk-regs
nk-regs: the general registers, rip and the flags (no change marks without Python).
end

define nk-str
  x/s $arg0
end
document nk-str
nk-str ADDR: the NUL-terminated string at ADDR.
end

define nk-mem
  if $argc == 2
    eval "x/%dxb $arg0", $arg1
  else
    x/64xb $arg0
  end
end
document nk-mem
nk-mem ADDR [N]: N bytes (default 64) in hex.
end

define nk-stack
  if $argc == 1
    eval "x/%dgx $rsp", $arg0
  else
    x/12gx $rsp
  end
end
document nk-stack
nk-stack [N]: N qwords from rsp (default 12).
end

define nk-heap
  printf "capacity [p-16] = %ld\n", *(long *)((long)$arg0 - 16)
  printf "tag      [p-8]  = 0x%lx  (0x4e4b4c49564500CC = LIVE class CC, 0x4e4b465245454400 = FREED)\n", *(long *)((long)$arg0 - 8)
end
document nk-heap
nk-heap PTR: the header of a mem_alloc block.
end

define nk-vec
  printf "data 0x%lx  len %ld  cap %ld  esize %ld\n", *(long *)($arg0), *(long *)((long)$arg0 + 8), *(long *)((long)$arg0 + 16), *(long *)((long)$arg0 + 24)
end
document nk-vec
nk-vec ADDR: the fields of the Vec at ADDR.
end

define nk-map
  printf "slots 0x%lx  cap %ld  count %ld  used %ld\n", *(long *)($arg0), *(long *)((long)$arg0 + 8), *(long *)((long)$arg0 + 16), *(long *)((long)$arg0 + 24)
end
document nk-map
nk-map ADDR: the fields of the Map at ADDR.
end

define nk-macro
  x/12i $pc
end
document nk-macro
nk-macro: the next instructions (without Python the line's exact range is not known).
end

define nk-why
  x/i $pc
  info registers
end
document nk-why
nk-why: the faulting instruction and the registers.
end

define nk-help
  echo nk-regs nk-str nk-mem nk-stack nk-heap nk-vec nk-map nk-macro nk-why (simple versions: gdb has no Python)\n
end
