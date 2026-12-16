# =============================================================================
#  tools/nkgdb.py - nasmkit commands for gdb                         (nasmkit)
# =============================================================================
#  Loaded by tools/nkgdb, or by hand:   (gdb) source /path/to/nkgdb.py
#  or for every gdb session, in ~/.gdbinit:   source /path/to/nkgdb.py
#
#    nk-regs              the 16 general registers, rip and the flags; a *
#                         marks registers changed since the previous stop
#    nk-str ADDR [LEN]    a string: up to the NUL, or LEN bytes; escapes shown
#    nk-mem ADDR [N]      N bytes (default 64) as hex + ASCII, like xxd
#    nk-stack [N]         N qwords (default 12) from rsp, each explained:
#                         return address, saved rbp, label, string, heap block
#    nk-heap PTR          decode a mem_alloc block: live / freed, capacity,
#                         size class, holding area, free list, big block
#    nk-heap-stats        the allocator's state: free lists, holding area,
#                         regions, mode (NK_HEAP_DEBUG)
#    nk-vec ADDR [N]      a Vec (vec.inc): len, cap, esize, the first N items
#    nk-map ADDR [N]      a Map (map.inc): count, cap, the first N entries
#    nk-macro [LOC]       the instructions of one source line (the current
#                         one, or FILE:LINE): what a macro call expanded to
#    nk-next              step over the current source line, however many
#                         instructions, jumps and calls the macro has
#    nk-why               after a crash: the faulting instruction, its memory
#                         address worked out from the registers, and a guess
#                         at the cause (null pointer, freed block, ...)
#    nk-auto on|off       after every stop show nk-macro and nk-regs
#    nk-help              this list
#
#  ADDR / PTR are gdb expressions: a label (v, counts: its address is
#  meant), a register ($rbx), a number (0x405008), or any expression
#  ($rsp+16, *(long*)&head). Labels have no type in gdb; the commands take
#  their address for you.
# =============================================================================

import os
import re
import struct

import gdb

# ---------------------------------------------------------------- helpers ---

GPRS = ["rax", "rbx", "rcx", "rdx", "rsi", "rdi", "rbp", "rsp",
        "r8", "r9", "r10", "r11", "r12", "r13", "r14", "r15"]
FLAGS = [("CF", 0), ("PF", 2), ("AF", 4), ("ZF", 6), ("SF", 7),
         ("TF", 8), ("IF", 9), ("DF", 10), ("OF", 11)]

HEAP_LIVE = 0x4E4B4C4956450000
HEAP_FREED = 0x4E4B465245454400
TAG_MASK = 0xFFFFFFFFFFFF0000
CLASS_BIG = 0xFF
CLASS_MMAP = 0xFE
NCLASSES = 8
REGION = 1 << 40
HOLD_BYTES = 1 << 20
HOLD_MAX = HOLD_BYTES // 16
FREE_FILL = 0xDD


class NkError(Exception):
    pass


def style_on():
    try:
        return bool(gdb.parameter("style enabled"))
    except Exception:
        return False


def hl(text, code="1;33"):
    """Highlight text (bold yellow) when gdb uses colours."""
    return "\033[%sm%s\033[0m" % (code, text) if style_on() else text


def need_process():
    if gdb.selected_inferior().pid == 0 or gdb.selected_thread() is None:
        raise NkError("the program is not running (start it with run, or "
                      "use break FILE:LINE then run)")


def u64(x):
    return int(x) & 0xFFFFFFFFFFFFFFFF


def s64(x):
    x = u64(x)
    return x - (1 << 64) if x >> 63 else x


def reg(name):
    return u64(gdb.parse_and_eval("$" + name))


def read(addr, n):
    """Bytes at addr, or None if not readable."""
    try:
        return bytes(gdb.selected_inferior().read_memory(addr, n))
    except (gdb.MemoryError, gdb.error, OverflowError, ValueError):
        return None


def q(addr):
    b = read(addr, 8)
    return None if b is None else struct.unpack("<Q", b)[0]


def readable(addr):
    return read(addr, 1) is not None


IDENT = re.compile(r"^[A-Za-z_.?][\w.$?@#~]*$")


def address_of(expr):
    """Value of an address expression; a bare label means its address."""
    expr = expr.strip()
    if not expr:
        raise NkError("an address is needed")
    if IDENT.match(expr) and not expr.startswith("$"):
        try:
            return u64(gdb.parse_and_eval("(long)&(%s)" % expr))
        except gdb.error:
            pass
    try:
        return u64(gdb.parse_and_eval("(long)(%s)" % expr))
    except gdb.error as e:
        raise NkError("cannot evaluate %s: %s" % (expr, e))


def split_args(arg):
    try:
        return gdb.string_to_argv(arg)
    except Exception:
        return arg.split()


def cli(command):
    """gdb.execute(command, to_string=True) as plain text. Under GDB/MI (gdb
--interpreter=mi, as the Lite XL debugger runs it) some commands return
their text as MI console records (~"text\\n"): those are decoded."""
    out = gdb.execute(command, to_string=True)
    if not out.startswith('~"'):
        return out
    parts = []
    for rec in re.findall(r'~"((?:[^"\\]|\\.)*)"', out):
        parts.append(re.sub(r'\\(\d{3}|.)', lambda m: chr(int(m.group(1), 8))
                            if len(m.group(1)) == 3 else
                            {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), rec))
    return "".join(parts)


def symbol_at(addr):
    """'label+off' for an address that has a symbol, else None."""
    try:
        out = cli("info symbol 0x%x" % addr).strip()
    except gdb.error:
        return None
    if out.startswith("No symbol"):
        return None
    m = re.match(r"^(\S+)(?: \+ (\d+))? in section (\S+)", out)
    if not m:
        return None
    name = m.group(1)
    if m.group(2):
        name += "+%s" % m.group(2)
    return name, m.group(3)


def code_location(addr):
    """'file.asm:LINE' for a code address with line info, else None."""
    sal = gdb.find_pc_line(addr)
    if sal.symtab is None or sal.line == 0:
        return None
    return "%s:%d" % (os.path.basename(sal.symtab.filename), sal.line)


def source_text(symtab, line):
    try:
        with open(symtab.fullname(), encoding="utf-8", errors="replace") as f:
            for i, text in enumerate(f, 1):
                if i == line:
                    return text.rstrip("\n")
    except OSError:
        pass
    return None


def escape(data):
    out = []
    for b in data:
        c = chr(b)
        if c == "\\":
            out.append("\\\\")
        elif c == '"':
            out.append('\\"')
        elif c == "\n":
            out.append("\\n")
        elif c == "\t":
            out.append("\\t")
        elif c == "\r":
            out.append("\\r")
        elif c == "\0":
            out.append("\\0")
        elif c == "\x1b":
            out.append("\\e")
        elif 32 <= b < 127:
            out.append(c)
        else:
            out.append("\\x%02x" % b)
    return "".join(out)


def cstring(addr, limit=4096):
    """(bytes up to the NUL, found_nul) - reads page by page."""
    data = b""
    while len(data) < limit:
        chunk = 256 - ((addr + len(data)) % 256)
        b = read(addr + len(data), chunk)
        if b is None:
            # read byte by byte up to the unreadable one
            for i in range(chunk):
                c = read(addr + len(data), 1)
                if c is None:
                    return data, False
                if c == b"\0":
                    return data, True
                data += c
            continue
        i = b.find(b"\0")
        if i >= 0:
            return (data + b[:i])[:limit], i + len(data) < limit
        data += b
    return data[:limit], False


def text_preview(addr, minimum=3, limit=40):
    """'"text"' if addr points to printable text (NUL-terminated or not)."""
    b = read(addr, limit)
    if b is None:
        b, _ = cstring(addr, limit)
    n = 0
    while n < len(b) and (32 <= b[n] < 127 or b[n] in (9, 10, 13)):
        n += 1
    if n < minimum:
        return None
    more = "..." if n == limit else ""
    return '"%s"%s' % (escape(b[:n]), more)


def mappings():
    """[(start, end, perms, name)] of the running program (/proc/PID/maps)."""
    pid = gdb.selected_inferior().pid
    res = []
    try:
        with open("/proc/%d/maps" % pid) as f:
            for line in f:
                parts = line.split(None, 5)
                a, b = parts[0].split("-")
                res.append((int(a, 16), int(b, 16), parts[1],
                            parts[5].strip() if len(parts) > 5 else ""))
    except (OSError, ValueError):
        pass
    return res


def mapping_of(addr):
    for m in mappings():
        if m[0] <= addr < m[1]:
            return m
    return None


# ------------------------------------------------------- ELF local symbols ---
# The allocator's variables (free_lists, hold_count ...) are local labels of
# lib/heap.asm. nkbuild keeps them (it strips only ..@ and dotted labels),
# but gdb cannot be asked for a local symbol of one object file by name if
# a program happens to use the same name, so they are read from the ELF
# symbol table and picked by their fixed distances from free_lists.

_elf_cache = {}


def elf_symbols(path):
    try:
        st = os.stat(path)
    except OSError:
        return {}
    key = (path, st.st_mtime, st.st_size)
    if key in _elf_cache:
        return _elf_cache[key]
    syms = {}
    try:
        with open(path, "rb") as f:
            data = f.read()
        if data[:4] != b"\x7fELF" or data[4] != 2:
            return {}
        shoff, = struct.unpack_from("<Q", data, 0x28)
        shentsize, shnum = struct.unpack_from("<HH", data, 0x3A)
        sections = []
        for i in range(shnum):
            sections.append(struct.unpack_from("<IIQQQQIIQQ", data,
                                               shoff + i * shentsize))
        for sh in sections:
            if sh[1] != 2:          # SHT_SYMTAB
                continue
            stroff = sections[sh[6]][4]
            off, size, entsize = sh[4], sh[5], sh[9]
            for j in range(size // entsize):
                name_i, info, other, shndx, value, ssize = struct.unpack_from(
                    "<IBBHQQ", data, off + j * entsize)
                if not name_i:
                    continue
                end = data.index(b"\0", stroff + name_i)
                name = data[stroff + name_i:end].decode("latin-1")
                syms.setdefault(name, []).append(value)
    except (OSError, ValueError, struct.error, IndexError):
        syms = {}
    _elf_cache.clear()
    _elf_cache[key] = syms
    return syms


HEAP_VARS = ["free_lists", "chunk_next", "chunk_end", "reg_start", "reg_bits",
             "reg_count", "reg_next", "reg_end", "no_regions", "heap_mode",
             "hold_ring", "hold_first", "hold_count", "hold_bytes"]


def heap_vars():
    """{name: address} of the allocator's variables, or None if the program
    does not contain lib/heap.asm."""
    path = gdb.current_progspace().filename
    if not path:
        return None
    syms = elf_symbols(path)
    if "nk_mem_alloc" not in syms or "free_lists" not in syms:
        return None
    bias = 0
    try:
        bias = u64(gdb.parse_and_eval("(long)&nk_mem_alloc")) - syms["nk_mem_alloc"][0]
    except gdb.error:
        pass
    base = None
    for cand in syms["free_lists"]:
        if cand + NCLASSES * 8 in syms.get("chunk_next", []):
            base = cand
    if base is None:
        return None
    res = {}
    for name in HEAP_VARS:
        cands = syms.get(name, [])
        if not cands:
            return None
        res[name] = min(cands, key=lambda a: abs(a - base)) + bias
    return res


class Heap:
    """A snapshot of the allocator's globals."""

    def __init__(self):
        v = heap_vars()
        if v is None:
            raise NkError("this program does not contain the nasmkit heap "
                          "(no mem_alloc / vec / map in it), or its symbols "
                          "were stripped")
        self.v = v
        mode = read(v["heap_mode"], 1)
        if mode is None:
            raise NkError("cannot read the heap's variables (is the program running?)")
        self.mode = mode[0]                  # 0 unused, 1 normal, 2 debug
        self.no_regions = read(v["no_regions"], 1)[0]
        self.reg_count = q(v["reg_count"])
        self.regions = [(q(v["reg_start"] + 8 * i), q(v["reg_bits"] + 8 * i))
                        for i in range(min(self.reg_count, 64))]
        self.reg_next = q(v["reg_next"])
        self.reg_end = q(v["reg_end"])
        self.hold_first = q(v["hold_first"])
        self.hold_count = q(v["hold_count"])
        self.hold_bytes = q(v["hold_bytes"])

    def held(self):
        """The holding area, oldest first."""
        res = []
        for i in range(min(self.hold_count, HOLD_MAX)):
            res.append(q(self.v["hold_ring"] + 8 * ((self.hold_first + i) & (HOLD_MAX - 1))))
        return res

    def free_list(self, cls, limit=100000):
        res = []
        p = q(self.v["free_lists"] + 8 * cls)
        while p and len(res) < limit:
            res.append(p)
            p = q(p)
            if p is None:
                res.append(None)    # broken link
                break
        return res

    def region_of(self, addr):
        for i, (start, bits) in enumerate(self.regions):
            if start <= addr < start + REGION:
                return i
        return None

    def page_live(self, region, page):
        start, bits = self.regions[region]
        b = read(bits + page // 8, 1)
        return b is not None and (b[0] >> (page % 8)) & 1 == 1

    def block_before(self, addr, max_pages=1 << 16):
        """For an address in a region: the nearest live block starting at or
        before it -> (user pointer, capacity) or None."""
        r = self.region_of(addr)
        if r is None:
            return None
        start = self.regions[r][0]
        page = (addr - start) >> 12
        for p in range(page, max(page - max_pages, -1), -1):
            if self.page_live(r, p):
                head = start + (p << 12)
                # normal mode: header at the page start; debug mode: block
                # at the end of its pages - the header is on this page too
                cap = q(head)
                if cap is not None and q(head + 8) == HEAP_LIVE | CLASS_BIG:
                    return head + 16, cap
                for off in range(16, 4096, 16):
                    cap = q(head + off)
                    if cap is not None and q(head + off + 8) == HEAP_LIVE | CLASS_BIG:
                        return head + off + 16, cap
                return None
        return None


def class_capacity(cls):
    return 16 << cls


def describe_block(p, heap=None):
    """Lines describing heap block p. heap may be None (no allocator symbols)."""
    lines = []
    if p & 15:
        lines.append("not 16-byte aligned: mem_alloc never returns such a "
                     "pointer (a pointer into the middle of a block?)")
    if p < 4096:
        lines.append("a NULL pointer (0x%x): not a block" % p)
        return lines
    r = heap.region_of(p) if heap else None
    if r is not None:
        # region memory can always be read by gdb (a freed block reads as
        # zeros): ask the live-block bitmap, as mem_free does
        start = heap.regions[r][0]
        page = (((p - 16) & ~4095) - start) >> 12
        if not heap.page_live(r, page):
            blk = heap.block_before(p)
            if blk and blk[0] <= p < blk[0] + blk[1]:
                lines.append("inside the LIVE big block 0x%x (capacity %d), at offset "
                             "%d: not the start of a block" % (blk[0], blk[1], p - blk[0]))
            elif blk and blk[0] + blk[1] <= p < blk[0] + blk[1] + 4096 + 16:
                lines.append("%d byte(s) past the END of the live block 0x%x "
                             "(capacity %d): in its guard page"
                             % (p - blk[0] - blk[1], blk[0], blk[1]))
            else:
                lines.append("state:    " + hl("FREED", "1;31") + " big block (heap "
                             "region %d, page %d)" % (r, page))
                lines.append("its pages were given back and have no access: any "
                             "use crashes at once. Addresses in a region are never "
                             "handed out twice, so this pointer is stale.")
            return lines
    capacity = q(p - 16)
    tag = q(p - 8)
    if capacity is None or tag is None:
        lines.append("not readable: the header at 0x%x is not mapped - not a heap "
                     "block (a wild pointer), or a freed big block of its own "
                     "mapping" % (p - 16))
        return lines
    hdr = "header [p-16] = %d (capacity), [p-8] = 0x%016x" % (capacity, tag)
    if tag & TAG_MASK == HEAP_LIVE:
        cls = tag & 0xFF
        lines.append("state:    " + hl("LIVE", "1;32"))
        if cls < NCLASSES:
            lo = 1 if cls == 0 else class_capacity(cls - 1) + 1
            lines.append("kind:     small block, size class %d (mem_alloc of %d..%d bytes)"
                         % (cls, lo, class_capacity(cls)))
            if capacity != class_capacity(cls):
                lines.append("WARNING:  capacity %d does not match class %d (%d): "
                             "the header was overwritten" % (capacity, cls, class_capacity(cls)))
        elif cls == CLASS_BIG:
            mode = " (NK_HEAP_DEBUG=1: every block is one)" if heap and heap.mode == 2 else ""
            where = ""
            if heap:
                r = heap.region_of(p)
                if r is not None:
                    where = ", heap region %d" % r
            lines.append("kind:     big block%s%s, followed by an inaccessible guard page"
                         % (where, mode))
        elif cls == CLASS_MMAP:
            lines.append("kind:     big block with a mapping of its own (fallback when "
                         "regions cannot be used)")
        else:
            lines.append("WARNING:  unknown class 0x%x: the header was overwritten" % cls)
        lines.append("capacity: %d bytes  (0x%x .. 0x%x)" % (capacity, p, p + capacity - 1))
        lines.append(hdr + ' = "NKLIVE" | class %d' % cls if cls < NCLASSES
                     else hdr + ' = "NKLIVE" | 0x%02x' % cls)
        return lines
    if tag == HEAP_FREED:
        lines.append("state:    " + hl("FREED", "1;31"))
        cls = None
        for c in range(NCLASSES):
            if class_capacity(c) == capacity:
                cls = c
        lines.append("kind:     small block, size class %s, capacity %d bytes"
                     % (cls if cls is not None else "?", capacity))
        skip = 0
        if heap:
            held = heap.held()
            if p in held:
                i = held.index(p)
                lines.append("where:    in the holding area (%d of %d, oldest first): "
                             "not handed out again until about %d more bytes of small "
                             "blocks are freed"
                             % (i + 1, len(held),
                                HOLD_BYTES - heap.hold_bytes + sum(q(b - 16) or 0 for b in held[:i])))
            elif cls is not None and p in heap.free_list(cls):
                lines.append("where:    on the free list of class %d: the next mem_alloc "
                             "of that size may hand it out again" % cls)
                skip = 8
            else:
                lines.append("where:    neither held nor on a free list (?)")
        data = read(p, capacity) if capacity <= 1 << 16 else None
        if data is not None:
            bad = [i for i in range(skip, len(data)) if data[i] != FREE_FILL]
            what = "the %d bytes" % capacity if not skip else \
                "bytes 8..%d (0..7 are the free-list link)" % (capacity - 1)
            if not bad:
                lines.append("fill:     %s are all 0xDD: no write after the free" % what)
            else:
                lines.append("fill:     " + hl("WRITTEN AFTER FREE", "1;31") +
                             ": %d byte(s) of %s differ from 0xDD, the first at "
                             "offset %d" % (len(bad), what, bad[0]))
        lines.append(hdr + ' = "NKFREED"')
        return lines
    blk = heap.block_before(p) if r is not None else None
    if blk and blk[0] < p < blk[0] + blk[1]:
        lines.append("inside the LIVE big block 0x%x (capacity %d), at offset %d: "
                     "not the start of a block" % (blk[0], blk[1], p - blk[0]))
        return lines
    lines.append("not a nasmkit heap block: the tag at [p-8] is 0x%016x, not "
                 '"NKLIVE"/"NKFREED"' % tag)
    if capacity is not None:
        lines.append("([p-16] = 0x%x)" % capacity)
    return lines


def heap_or_none():
    try:
        return Heap()
    except NkError:
        return None


def is_heap_block(p, heap):
    if p & 15 or p < 4096:
        return None
    tag = q(p - 8)
    if tag is None:
        return None
    if tag & TAG_MASK == HEAP_LIVE:
        return "heap block, live, capacity %d" % q(p - 16)
    if tag == HEAP_FREED:
        return "heap block, FREED"
    return None


class intel:
    """with intel(): disassemble in Intel syntax (as NASM writes it)."""

    def __enter__(self):
        self.old = gdb.parameter("disassembly-flavor")
        gdb.execute("set disassembly-flavor intel", to_string=True)

    def __exit__(self, *exc):
        gdb.execute("set disassembly-flavor %s" % self.old, to_string=True)
        return False


# --------------------------------------------------------- stop tracking ---

class State:
    last = None          # registers at the latest stop
    before = None        # registers at the stop before it
    signal = None        # name of the signal of the latest stop, if any
    bp_hit = False
    exited = False
    quiet = False        # inside nk-next: no auto display
    auto = False


def snapshot():
    try:
        return {r: reg(r) for r in GPRS + ["rip", "eflags"]}
    except gdb.error:
        return None


def on_stop(event):
    State.before = State.last
    State.last = snapshot()
    State.signal = getattr(event, "stop_signal", None)
    State.bp_hit = isinstance(event, gdb.BreakpointEvent)
    if State.auto and not State.quiet:
        try:
            with intel():
                print_macro(None, brief=True)
            print_regs()
        except (NkError, gdb.error) as e:
            print("nk-auto: %s" % e)


def on_exit(event):
    State.exited = True
    State.last = State.before = None


gdb.events.stop.connect(on_stop)
gdb.events.exited.connect(on_exit)


# -------------------------------------------------------------- commands ---

class NkCommand(gdb.Command):
    """Base: turns NkError into a one-line message."""
    name = None

    def __init__(self):
        super().__init__(self.name, gdb.COMMAND_USER)

    def invoke(self, arg, from_tty):
        try:
            with intel():
                self.run(arg)
        except NkError as e:
            raise gdb.GdbError("%s: %s" % (self.name, e))

    def run(self, arg):
        raise NotImplementedError


def print_regs():
    need_process()
    cur = snapshot()
    prev = State.before if State.last == cur else State.last
    rows = []
    for i in range(0, 16, 2):
        cells = []
        for r in GPRS[i:i + 2]:
            v = cur[r]
            changed = prev is not None and prev[r] != v
            name = (r + ("*" if changed else "")).ljust(4)
            dec = "%d" % s64(v)
            cell = "%s 0x%016x %20s" % (name, v, dec)
            cells.append(hl(cell) if changed else cell)
        rows.append("   ".join(cells))
    for row in rows:
        print(row)
    rip = cur["rip"]
    sym = symbol_at(rip)
    loc = code_location(rip)
    print("rip  0x%016x  %s%s" % (rip, "<%s>" % sym[0] if sym else "",
                                  "  " + loc if loc else ""))
    fl = cur["eflags"]
    bits = " ".join("%s=%d" % (n, (fl >> b) & 1) for n, b in FLAGS
                    if n in ("ZF", "CF", "SF", "OF"))
    extra = [n for n, b in FLAGS if n in ("PF", "AF", "DF", "TF") and (fl >> b) & 1]
    changed = prev is not None and prev["eflags"] != fl
    line = "flags%s 0x%03x  %s%s" % ("*" if changed else " ", fl, bits,
                                    ("  (also " + " ".join(extra) + ")") if extra else "")
    print(hl(line) if changed else line)
    if prev is None:
        print("(* marks registers changed since the previous stop: none recorded yet)")


class NkRegs(NkCommand):
    """nk-regs: the 16 general registers (hex and signed decimal), rip with its
source line, and the flags ZF CF SF OF decoded. A * (and colour, if gdb uses
colours) marks registers that changed since the previous stop."""
    name = "nk-regs"

    def run(self, arg):
        print_regs()


def access_note(addr):
    """A warning if the program itself may not touch addr."""
    m = mapping_of(addr)
    if m and "r" not in m[2]:
        print("(note: this memory has no access for the program (%s): gdb can "
              "read it, the program would crash - a guard page or a freed big "
              "block)" % m[2])


class NkStr(NkCommand):
    """nk-str ADDR [LEN]: the string at ADDR, with escapes (\\n, \\t, \\x01).
Without LEN it ends at the NUL byte (at most 4096 bytes are shown);
with LEN exactly LEN bytes are shown, NULs included (strings made with
str/lit are pointer + length and have no NUL)."""
    name = "nk-str"

    def run(self, arg):
        argv = split_args(arg)
        if not argv or len(argv) > 2:
            raise NkError("usage: nk-str ADDR [LEN]")
        addr = address_of(argv[0])
        access_note(addr)
        if len(argv) == 2:
            n = address_of(argv[1])
            if n > 1 << 20:
                raise NkError("length %d is too big" % n)
            data = read(addr, n)
            if data is None:
                raise NkError("cannot read %d bytes at 0x%x" % (n, addr))
            print('0x%x: "%s"  (%d bytes)' % (addr, escape(data), n))
            return
        if not readable(addr):
            raise NkError("cannot read memory at 0x%x" % addr)
        data, nul = cstring(addr)
        if nul:
            print('0x%x: "%s"  (%d bytes, then NUL)' % (addr, escape(data), len(data)))
        else:
            print('0x%x: "%s"...  (%d bytes, no NUL found%s)'
                  % (addr, escape(data), len(data),
                     ": unreadable memory follows" if len(data) < 4096 else ""))


class NkMem(NkCommand):
    """nk-mem ADDR [N]: N bytes (default 64) from ADDR as hex and ASCII, 16 per
line, like xxd."""
    name = "nk-mem"

    def run(self, arg):
        argv = split_args(arg)
        if not argv or len(argv) > 2:
            raise NkError("usage: nk-mem ADDR [N]")
        addr = address_of(argv[0])
        n = address_of(argv[1]) if len(argv) == 2 else 64
        access_note(addr)
        if n > 1 << 20:
            raise NkError("%d bytes is too many" % n)
        for off in range(0, n, 16):
            k = min(16, n - off)
            data = read(addr + off, k)
            if data is None:
                print("0x%x:  (not readable)" % (addr + off))
                break
            hexes = " ".join("%02x%02x" % tuple(data[i:i + 2]) if i + 1 < k
                             else "%02x  " % data[i] for i in range(0, k, 2))
            text = "".join(chr(b) if 32 <= b < 127 else "." for b in data)
            print("0x%012x: %-40s %s" % (addr + off, hexes, text))


def return_address_call(v):
    """If v follows a call instruction, the text of that call, else None."""
    arch = gdb.selected_frame().architecture()
    for k in (5, 2, 3, 6, 7):
        try:
            ins = arch.disassemble(v - k, count=1)[0]
        except (gdb.MemoryError, gdb.error):
            continue
        if ins["length"] == k and ins["asm"].startswith("call"):
            return ins["asm"]
    return None


def explain_value(v, heap, rsp):
    """A short note on what a qword probably is."""
    if v == 0:
        return ""
    sym = symbol_at(v)
    m = mapping_of(v)
    if sym and sym[1] == ".text" or (m and "x" in m[2]):
        call = return_address_call(v)
        loc = code_location(v)
        name = "<%s>" % sym[0] if sym else ""
        if call:
            where = code_location(v - 1)
            return "return address %s (after the call at %s)" % (name, where or "?")
        return "code %s%s" % (name, " " + loc if loc else "")
    if m and m[3] == "[stack]":
        txt = text_preview(v)
        return "-> stack (rsp%+d)%s" % (v - rsp, " " + txt if txt else "")
    if heap or m:
        blk = is_heap_block(v, heap) if m else None
        if blk:
            return "-> " + blk
    if sym:
        txt = text_preview(v)
        return "-> <%s>%s" % (sym[0], " " + txt if txt else "")
    if m:
        txt = text_preview(v)
        if txt:
            return "-> " + txt
    return ""


class NkStack(NkCommand):
    """nk-stack [N]: N qwords (default 12) from rsp up. Each one is explained if
it looks like something: a return address (with the line of the call), the
saved rbp of a proc frame, a pointer into the stack, a label, a string or a
nasmkit heap block."""
    name = "nk-stack"

    def run(self, arg):
        need_process()
        argv = split_args(arg)
        n = address_of(argv[0]) if argv else 12
        rsp, rbp = reg("rsp"), reg("rbp")
        heap = heap_or_none()
        print("rsp = 0x%x   rbp = 0x%x   rsp mod 16 = %d" % (rsp, rbp, rsp & 15))
        frame = rbp
        for i in range(n):
            a = rsp + 8 * i
            v = q(a)
            if v is None:
                print("rsp+0x%02x  (not readable: top of the stack)" % (8 * i))
                break
            mark = ""
            if a == frame:
                mark = "saved rbp (proc frame)"
                frame = v if v > a else None
            elif frame and a == frame + 8:
                mark = ""
            note = explain_value(v, heap, rsp)
            if mark:
                note = mark + ("; " + note if note and not note.startswith("-> stack") else "")
            print("rsp+0x%02x  0x%016x  %s" % (8 * i, v, note))


class NkHeap(NkCommand):
    """nk-heap PTR: decode the nasmkit heap block PTR (a pointer mem_alloc
returned: its header is at PTR-16). Shows LIVE or FREED, the size class or
big block, the capacity; for a freed small block whether it waits in the
holding area or is on a free list and whether its 0xDD fill is intact (a
write after free); for a freed big block that its pages have no access."""
    name = "nk-heap"

    def run(self, arg):
        need_process()
        if not arg.strip():
            raise NkError("usage: nk-heap PTR")
        p = address_of(arg)
        heap = heap_or_none()
        print("block 0x%x" % p)
        for line in describe_block(p, heap):
            print("  " + line)
        if heap is None:
            print("  (allocator variables not found: holding area and free lists not checked)")


class NkHeapStats(NkCommand):
    """nk-heap-stats: the allocator's state: mode, free blocks per size class,
the holding area (freed small blocks not yet reused), the big-block regions."""
    name = "nk-heap-stats"

    def run(self, arg):
        need_process()
        h = Heap()
        if h.mode == 0:
            print("heap not used yet (no mem_alloc so far)")
            return
        print("mode:          %s" % ("NK_HEAP_DEBUG=1 (every block on its own pages)"
                                     if h.mode == 2 else "normal"))
        cn, ce = q(h.v["chunk_next"]), q(h.v["chunk_end"])
        if cn:
            print("small chunk:   %d bytes left to carve in the current 64 KiB chunk" % (ce - cn))
        print("free lists:    (blocks ready to be handed out again)")
        for c in range(NCLASSES):
            fl = h.free_list(c)
            broken = fl and fl[-1] is None
            print("  class %d %5d bytes: %d%s" % (c, class_capacity(c),
                  len(fl) - (1 if broken else 0), "  BROKEN LINK" if broken else ""))
        print("holding area:  %d block(s), %d bytes (released from %d bytes or %d blocks on)"
              % (h.hold_count, h.hold_bytes, HOLD_BYTES, HOLD_MAX))
        print("regions:       %d%s" % (h.reg_count, "  (no regions: big blocks use plain mmap)"
                                       if h.no_regions else ""))
        for i, (start, bits) in enumerate(h.regions):
            used = ""
            if i == len(h.regions) - 1:
                used = ", %d KiB of addresses used" % ((h.reg_next - start) // 1024)
            print("  region %d at 0x%x%s" % (i, start, used))


class NkVec(NkCommand):
    """nk-vec ADDR [N]: the Vec at ADDR (a label or a pointer): len, cap, esize
and the first N items (default 10). Items of 1, 2, 4 or 8 bytes are shown as
numbers, larger ones as bytes."""
    name = "nk-vec"

    def run(self, arg):
        need_process()
        argv = split_args(arg)
        if not argv or len(argv) > 2:
            raise NkError("usage: nk-vec ADDR [N]")
        a = address_of(argv[0])
        limit = address_of(argv[1]) if len(argv) == 2 else 10
        f = read(a, 32)
        if f is None:
            raise NkError("cannot read a Vec at 0x%x" % a)
        data, n, cap, esize = struct.unpack("<QQQQ", f)
        print("Vec at 0x%x: len %d, cap %d, esize %d, data 0x%x" % (a, n, cap, esize, data))
        if n > cap or esize == 0 or esize > 1 << 20:
            print("  (does not look like an initialised Vec: vec_init not called, or overwritten)")
            return
        for i in range(min(n, limit)):
            item = read(data + i * esize, esize)
            if item is None:
                print("  [%d] (not readable at 0x%x)" % (i, data + i * esize))
                break
            if esize in (1, 2, 4, 8):
                fmt = {1: "<B", 2: "<H", 4: "<I", 8: "<Q"}[esize]
                v = struct.unpack(fmt, item)[0]
                sv = v - (1 << (8 * esize)) if v >> (8 * esize - 1) else v
                extra = ""
                if esize == 8 and v > 4096:
                    note = explain_value(v, None, reg("rsp"))
                    extra = "  " + note if note else ""
                print("  [%d] %d (0x%x)%s" % (i, sv, v, extra))
            else:
                print("  [%d] %s" % (i, " ".join("%02x" % b for b in item[:32])
                                     + (" ..." if esize > 32 else "")))
        if n > limit:
            print("  ... %d more (nk-vec ADDR N shows N)" % (n - limit))


class NkMap(NkCommand):
    """nk-map ADDR [N]: the Map at ADDR: count, capacity, and the first N
entries (default 20) as "key" -> value, in slot order (the order map_next
walks them)."""
    name = "nk-map"

    def run(self, arg):
        need_process()
        argv = split_args(arg)
        if not argv or len(argv) > 2:
            raise NkError("usage: nk-map ADDR [N]")
        a = address_of(argv[0])
        limit = address_of(argv[1]) if len(argv) == 2 else 20
        f = read(a, 32)
        if f is None:
            raise NkError("cannot read a Map at 0x%x" % a)
        slots, cap, count, used = struct.unpack("<QQQQ", f)
        print("Map at 0x%x: count %d, cap %d, used %d (%d deleted), slots 0x%x"
              % (a, count, cap, used, used - count, slots))
        if slots == 0:
            print("  (empty: no slots yet)")
            return
        if cap > 1 << 28 or count > cap:
            print("  (does not look like an initialised Map)")
            return
        shown = 0
        for i in range(cap):
            s = read(slots + 32 * i, 32)
            if s is None:
                print("  (slot %d not readable)" % i)
                break
            key, klen, h, value = struct.unpack("<QQQQ", s)
            if key in (0, 1):
                continue
            if shown == limit:
                print("  ... %d more (nk-map ADDR N shows N)" % (count - shown))
                break
            kb = read(key, min(klen, 200)) if klen else b""
            ktext = '"%s"%s' % (escape(kb), "..." if klen > 200 else "") \
                if kb is not None else "(key not readable at 0x%x)" % key
            note = explain_value(value, None, reg("rsp")) if value > 4096 else ""
            print("  %s -> %d (0x%x)%s" % (ktext, s64(value), value,
                                          "  " + note if note else ""))
            shown += 1


# ---------------------------------------------------------- source lines ---

def line_ranges(symtab, line):
    """[(start, end)] address ranges whose code comes from symtab:line."""
    lt = symtab.linetable()
    entries = sorted(((e.pc, e.line) for e in lt), key=lambda e: e[0])
    res = []
    for i, (pc, ln) in enumerate(entries):
        if ln != line:
            continue
        end = None
        for pc2, _ in entries[i + 1:]:
            if pc2 > pc:
                end = pc2
                break
        if end is None:
            sal = gdb.find_pc_line(pc)
            end = (sal.last + 1) if getattr(sal, "last", None) else pc + 1
        if res and res[-1][1] == pc:
            res[-1] = (res[-1][0], end)
        elif not res or res[-1] != (pc, end):
            res.append((pc, end))
    return res


def resolve_line(arg):
    """(symtab, line) for LOC, or for the current pc when arg is empty."""
    if not arg or not arg.strip():
        need_process()
        sal = gdb.find_pc_line(gdb.selected_frame().pc())
        if sal.symtab is None:
            raise NkError("no source line for the current instruction (inside a "
                          "C library?): use x/10i $pc")
        return sal.symtab, sal.line
    try:
        _, sals = gdb.decode_line(arg.strip())
    except gdb.error as e:
        raise NkError(str(e))
    if not sals or sals[0].symtab is None:
        raise NkError("no such source line: %s" % arg)
    return sals[0].symtab, sals[0].line


def print_macro(arg, brief=False):
    symtab, line = resolve_line(arg)
    ranges = line_ranges(symtab, line)
    text = source_text(symtab, line)
    print("%s:%d:%s" % (os.path.basename(symtab.filename), line,
                        ("  " + text.strip()) if text else ""))
    if not ranges:
        print("  (no code for this line)")
        return
    try:
        pc = gdb.selected_frame().pc()
    except gdb.error:
        pc = None
    arch = gdb.selected_inferior().architecture() if pc is None \
        else gdb.selected_frame().architecture()
    count = 0
    calls = 0
    total = 0
    for start, end in ranges:
        for ins in arch.disassemble(start, end - 1):
            if ins["addr"] >= end:
                break
            count += 1
            asm = ins["asm"]
            if asm.startswith("call"):
                calls += 1
            sym = symbol_at(ins["addr"])
            label = "<%s>" % sym[0] if sym else ""
            print("%s0x%x %-16s %s" % ("=> " if ins["addr"] == pc else "   ",
                                      ins["addr"], label, asm))
        total += end - start
    if not brief:
        print("   %d instruction(s), %d byte(s)%s%s" % (
            count, total, ", %d call(s)" % calls if calls else "",
            ", in %d pieces" % len(ranges) if len(ranges) > 1 else ""))


class NkMacro(NkCommand):
    """nk-macro [LOC]: the machine instructions of one source line: the current
line, or LOC (FILE:LINE, LINE, a label). A macro call such as print_udec rbx
is one line for gdb; this shows what it expanded to. => marks the next
instruction to run."""
    name = "nk-macro"

    def run(self, arg):
        print_macro(arg)


class NkNext(NkCommand):
    """nk-next: run until the program leaves the address range of the current
source line, stepping over calls. Like next, but it only looks at addresses,
so it is not misled by labels or jumps inside a macro's expansion. It stops
early at a breakpoint, a signal (crash) or the end of the program."""
    name = "nk-next"
    LIMIT = 200000

    def run(self, arg):
        need_process()
        frame = gdb.selected_frame()
        pc = frame.pc()
        sal = gdb.find_pc_line(pc)
        if sal.symtab is None:
            raise NkError("no source line here (inside a C library?): use finish")
        ranges = line_ranges(sal.symtab, sal.line)
        if not any(s <= pc < e for s, e in ranges):
            ranges.append((sal.pc, (sal.last + 1) if sal.last else sal.pc + 1))
        func = frame.function()
        sp0 = reg("rsp")
        start_regs = State.last
        steps = 0
        State.quiet = True
        State.exited = False
        # no "0x401023 in _start () ..." after every single instruction
        gdb.execute("set suppress-cli-notifications on", to_string=True)
        try:
            while steps < self.LIMIT:
                State.signal = None
                State.bp_hit = False
                gdb.execute("nexti", to_string=True)
                steps += 1
                if State.exited or gdb.selected_thread() is None:
                    print("nk-next: the program ended after %d instruction(s)" % steps)
                    return
                if State.signal or State.bp_hit:
                    break
                pc = gdb.selected_frame().pc()
                # still on the line (and in the same call: not a recursion)
                if any(s <= pc < e for s, e in ranges) and reg("rsp") >= sp0 - 4096:
                    continue
                break
            else:
                print("nk-next: still on the line after %d instructions (a loop "
                      "in the macro?); stopped" % steps)
        finally:
            gdb.execute("set suppress-cli-notifications off", to_string=True)
            State.quiet = False
            State.before = start_regs     # nk-regs: changed over the whole line
        out = cli("frame").splitlines()
        new = gdb.selected_frame()
        if State.signal:
            print("\nProgram received signal %s." % State.signal)
        elif State.bp_hit:
            print("nk-next: stopped at a breakpoint")
        if new.function() == func and not State.signal and len(out) > 1:
            out = out[1:]
        for line in out:
            print(line)
        if State.auto:
            print_macro(None, brief=True)
            print_regs()


# ---------------------------------------------------------------- nk-why ---

SIG_TEXT = {
    "SIGSEGV": "invalid memory access",
    "SIGBUS": "bus error (bad alignment or a mapped file that shrank)",
    "SIGFPE": "arithmetic error (division by zero, or the quotient does not fit)",
    "SIGILL": "illegal instruction (jumped into data?)",
    "SIGABRT": "abort: the program stopped itself",
    "SIGTRAP": "trap (int3)",
}

MEM_OP = re.compile(r"(?:(BYTE|WORD|DWORD|QWORD|TBYTE|XMMWORD|YMMWORD|ZMMWORD|FWORD)"
                    r" PTR )?(?:(\w+):)?\[([^\]]+)\]")
SIZES = {"BYTE": 1, "WORD": 2, "DWORD": 4, "QWORD": 8, "TBYTE": 10, "FWORD": 6,
         "XMMWORD": 16, "YMMWORD": 32, "ZMMWORD": 64}
REGS32 = {"eax": "rax", "ebx": "rbx", "ecx": "rcx", "edx": "rdx", "esi": "rsi",
          "edi": "rdi", "ebp": "rbp", "esp": "rsp"}


def signal_name():
    try:
        out = cli("info program")
    except gdb.error:
        return None
    m = re.search(r"signal (SIG\w+)", out)
    return m.group(1) if m else None


def eval_operand(expr, next_pc):
    """[(term text, value, register or None)], effective address."""
    terms = re.findall(r"([+-]?)\s*([^+-]+)", expr.replace(" ", ""))
    parts = []
    ea = 0
    for sign, t in terms:
        k = -1 if sign == "-" else 1
        m = re.match(r"^([a-z0-9]+)\*(\d)$", t)
        if m:
            r, scale = m.group(1), int(m.group(2))
            v = reg(r) if r != "rip" else next_pc
            parts.append(("%s*%d" % (r, scale), v, r))
            ea += k * v * scale
        elif re.match(r"^0x[0-9a-f]+$|^\d+$", t):
            v = int(t, 0)
            parts.append(("%s0x%x" % ("-" if k < 0 else "", v), v, None))
            ea += k * v
        else:
            v = next_pc if t == "rip" else reg(t)
            parts.append((t, v, t))
            ea += k * v
    return parts, ea & 0xFFFFFFFFFFFFFFFF


def classify_address(ea, size, heap, writing):
    """Why an access to ea probably failed."""
    rsp = reg("rsp")
    if ea < 4096:
        return ("address 0x%x is in the first page: a NULL pointer%s" %
                (ea, " plus offset %d (a field of a null struct, or item %d of a "
                 "null array?)" % (ea, ea // 8) if ea else ""))
    if ea >> 47 not in (0, 0x1FFFF):
        if ea == 0xDDDDDDDDDDDDDDDD or (ea >> 32) == 0xDDDDDDDD:
            return ("address 0x%x is made of 0xDD bytes: the fill of a FREED small "
                    "heap block. A pointer was read from memory that was freed "
                    "(use after free)" % ea)
        return ("address 0x%x is not canonical (not a possible address at all): "
                "a number, text or garbage was used as a pointer" % ea)
    if heap:
        r = heap.region_of(ea)
        if r is not None:
            blk = heap.block_before(ea)
            if blk and blk[0] + blk[1] <= ea < blk[0] + blk[1] + 4096 + 4096:
                return ("address 0x%x is %d byte(s) past the END of the heap block "
                        "0x%x (capacity %d): it runs into the guard page. An index "
                        "or length is too big (off by one?)"
                        % (ea, ea - blk[0] - blk[1], blk[0], blk[1]))
            return ("address 0x%x is in heap region %d but in no live block: a "
                    "FREED block (use after free)%s"
                    % (ea, r, "" if heap.mode == 2 else
                       " - a big one: small blocks are not in regions"))
    m = mapping_of(ea)
    if m is None:
        stack = [x for x in mappings() if x[3] == "[stack]"]
        if stack and stack[0][0] - (1 << 24) <= ea < stack[0][0]:
            return ("address 0x%x is just below the stack: STACK OVERFLOW (endless "
                    "recursion, or a huge local buffer)" % ea)
        if size and abs(ea - rsp) < 1 << 16:
            return "address 0x%x is near rsp but not mapped" % ea
        return ("address 0x%x is not mapped: a wild or stale pointer (freed, "
                "uninitialised, or a value that is not a pointer)" % ea)
    start, end, perms, name = m
    if writing and "w" not in perms:
        what = name or "anonymous memory"
        sym = symbol_at(ea)
        if sym:
            what = "%s (section %s)" % (sym[0], sym[1])
        return ("address 0x%x is READ-ONLY (%s, %s): writing to code or to "
                "section .rodata (a constant string?)" % (ea, what, perms))
    if "r" not in perms:
        return ("address 0x%x is mapped without access (%s): a guard page or "
                "freed memory" % (ea, perms))
    return "address 0x%x is mapped (%s %s) - the access itself looks allowed" % (ea, perms, name)


class NkWhy(NkCommand):
    """nk-why: explain why the program stopped with a signal (SIGSEGV ...):
the faulting instruction, its memory operand worked out from the registers
(which register held what), and the likely cause: a null pointer, a freed
heap block, running past the end of a block, a stack overflow, a write to
read-only data, a misaligned SSE access, a division by zero."""
    name = "nk-why"

    def run(self, arg):
        need_process()
        frame = gdb.selected_frame()
        pc = frame.pc()
        sig = signal_name()
        print("signal:      %s" % (("%s, %s" % (sig, SIG_TEXT.get(sig, ""))) if sig
                                   else "none (the program did not stop on a signal)"))
        loc = code_location(pc)
        sym = symbol_at(pc)
        sal = gdb.find_pc_line(pc)
        text = source_text(sal.symtab, sal.line) if sal.symtab else None
        print("where:       %s%s%s" % (loc or "0x%x" % pc,
                                       " in %s" % sym[0] if sym else "",
                                       ("   " + text.strip()) if text else ""))
        arch = frame.architecture()
        try:
            ins = arch.disassemble(pc, count=1)[0]
        except (gdb.MemoryError, gdb.error):
            print("instruction: none: rip = 0x%x is not readable memory" % pc)
            print("cause:       the program JUMPED to a bad address. After a ret this "
                  "means the stack was unbalanced (a push without pop, or a local "
                  "buffer overran the return address); after call [x] / jmp reg the "
                  "pointer was bad.")
            frm = self.caller_hint()
            if frm:
                print(frm)
            return
        asm = ins["asm"]
        print("instruction: %s" % asm)
        next_pc = pc + ins["length"]
        mnem = asm.split()[0] if asm.split() else ""
        if mnem in ("rep", "repz", "repnz", "lock", "repe", "repne") and len(asm.split()) > 1:
            mnem = asm.split()[1]
        if sig == "SIGFPE" or mnem in ("div", "idiv"):
            self.explain_div(asm, mnem)
            return
        if sig == "SIGABRT":
            print("cause:       the program stopped itself (abort). nasmkit's heap does "
                  "this after printing a message (double free, a bad pointer to "
                  "mem_free, a write after free): read the message above, and bt "
                  "for the call that led here.")
            return
        heap = heap_or_none()
        m = MEM_OP.search(asm)
        if m:
            seg = m.group(2)
            size = SIZES.get(m.group(1) or "", 0)
            parts, ea = eval_operand(m.group(3), next_pc)
            if seg == "fs":
                ea = (ea + reg("fs_base")) & 0xFFFFFFFFFFFFFFFF
            ops = asm[len(asm.split()[0]):]
            writing = (ops.strip().startswith(m.group(0)) and
                       mnem not in ("cmp", "test", "bt", "push", "ucomisd", "comisd")) \
                or mnem.startswith("stos") or mnem.startswith("movs")
            print("memory:      %s [%s] = 0x%x%s" % (
                "writes" if writing else "reads", m.group(3), ea,
                " (%d bytes)" % size if size else ""))
            for t, v, r in parts:
                if r:
                    print("               %-8s = 0x%x (%d)" % (t, v, s64(v)))
            if mnem in ("movaps", "movapd", "movdqa", "vmovaps", "vmovdqa") and ea % 16:
                print("cause:       %s needs a 16-byte aligned address and 0x%x is not: "
                      "inside a C function this means the stack was not 16-byte "
                      "aligned at the call (see Stack Alignment)" % (mnem, ea))
                return
            print("cause:       " + classify_address(ea, size, heap, writing))
            regs = [(t, v) for t, v, r in parts if r and "*" not in t]
            if regs:
                t, v = regs[0]
                if v < 4096:
                    print("             %s = %d. If %s was set before a macro call, "
                          "the macro may have clobbered it (macros clobber rax, rcx, "
                          "rdx, rsi, rdi, r8-r11)" % (t, v, t)
                          if t in ("rax", "rcx", "rdx", "rsi", "rdi", "r8", "r9",
                                   "r10", "r11") else
                          "             %s = %d: the pointer was never set, or set "
                          "from a failed call (0 = out of memory?)" % (t, v))
            return
        if mnem in ("push", "call", "ret", "pop", "enter", "leave"):
            rsp = reg("rsp")
            print("memory:      the stack, at rsp = 0x%x" % rsp)
            print("cause:       " + classify_address(rsp - 8 if mnem in ("push", "call")
                                                     else rsp, 8, heap, mnem != "ret"))
            return
        print("cause:       this instruction has no memory operand: the signal did "
              "not come from a bad address here%s" %
              ("" if sig else " (use nk-why after the program crashed)"))

    def explain_div(self, asm, mnem):
        ops = asm[len(asm.split()[0]):].strip()
        m = MEM_OP.search(ops)
        if m:
            parts, ea = eval_operand(m.group(3), 0)
            size = SIZES.get(m.group(1) or "QWORD", 8)
            data = read(ea, size)
            val = int.from_bytes(data, "little") if data else None
            print("divisor:     [%s] = %s" % (m.group(3), val))
        else:
            r = ops.split(",")[-1].strip()
            v = reg(REGS32.get(r, r)) if r else None
            val = v
            print("divisor:     %s = %s" % (r, v))
        if val == 0:
            print("cause:       DIVISION BY ZERO")
        else:
            print("cause:       the quotient does not fit (for div: rdx must be 0 "
                  "before a 64-bit div - xor edx, edx; for idiv: cqo to sign-extend "
                  "rax into rdx)")

    def caller_hint(self):
        rsp = reg("rsp")
        prev = q(rsp - 8)
        if prev is not None:
            call = return_address_call(prev) if readable(prev) else None
            if call:
                return ("             (the last ret probably came from %s)" %
                        code_location(prev - 1))
        return None


class NkAuto(gdb.Command):
    """nk-auto on|off: after every stop (breakpoint, next, step, nk-next) also
show the instructions of the current line (nk-macro) and the registers
(nk-regs)."""

    def __init__(self):
        super().__init__("nk-auto", gdb.COMMAND_USER)

    def invoke(self, arg, from_tty):
        a = arg.strip()
        if a in ("on", "1", "yes"):
            State.auto = True
        elif a in ("off", "0", "no"):
            State.auto = False
        elif a:
            raise gdb.GdbError("usage: nk-auto on|off")
        print("nk-auto is %s" % ("on" if State.auto else "off"))


class NkHelp(gdb.Command):
    """nk-help: the nasmkit commands."""

    def __init__(self):
        super().__init__("nk-help", gdb.COMMAND_USER)

    def invoke(self, arg, from_tty):
        print(HELP)


HELP = """nasmkit commands (help nk-NAME for details):
  nk-regs              registers + decoded flags; * = changed since the last stop
  nk-str ADDR [LEN]    string at ADDR (to the NUL, or LEN bytes), with escapes
  nk-mem ADDR [N]      hex + ASCII dump, N bytes (default 64)
  nk-stack [N]         N qwords from rsp, explained (return addresses, frames ...)
  nk-heap PTR          decode a mem_alloc block (live/freed, class, capacity)
  nk-heap-stats        free lists, holding area, regions
  nk-vec ADDR [N]      a Vec: len, cap, esize, items
  nk-map ADDR [N]      a Map: count, cap, "key" -> value
  nk-macro [LOC]       the instructions of the current (or given) source line
  nk-next              step over the current source line (whole macro)
  nk-why               explain a crash: faulting address, register, cause
  nk-auto on|off       show nk-macro + nk-regs after every stop
ADDR: a label (its address), $reg, a number or an expression."""


for cls in (NkRegs, NkStr, NkMem, NkStack, NkHeap, NkHeapStats, NkVec, NkMap,
            NkMacro, NkNext, NkWhy):
    cls()
NkAuto()
NkHelp()
