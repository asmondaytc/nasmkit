#!/usr/bin/env python3
"""buf_model.py - checks buf.inc against a Python model (run by tests/checks/buf.sh)

  buf_model.py ops PROGRAM SEED COUNT
      random operation scripts for `buf_test ops`; the bytes it writes must
      be exactly what the model says
  buf_model.py big PROGRAM MIB
      `buf_test big MIB` through a pipe that is read slowly while a timer
      interrupts the write: every byte must arrive, in order
  buf_model.py fmt OUTDIR SEED
      writes OUTDIR/bfmt.asm: many formats, each through sprint and
      buf_print, compared inside the program (prints "N cases, 0 differ")
"""
import random, struct, subprocess, sys, time

M64 = 2**64


def signed(u):
    return u - M64 if u >= 2**63 else u


def rand64(r):
    return r.choice([0, 1, 255, 2**63 - 1, 2**63, M64 - 1, r.randrange(1000),
                     r.randrange(M64), M64 - r.randrange(1, 1000)])


def rtext(r, maxlen=40):
    n = r.choice([0, 1, 3, r.randrange(maxlen + 1)])
    return "".join(chr(r.randrange(32, 127)) for _ in range(n))


def fmt_model(k, n, t):
    s, u, tb = signed(n), n, t.encode()
    if k == 0:
        return b"%d|%5d|%-6x|%08X;" % (s, u, u, u)
    if k == 1:
        return b"[%s][%12s][%-5.3s];" % (tb, tb, tb)
    if k == 2:
        return bytes([n & 255, n & 255]) + b"%%%o;" % u
    if k == 3:
        return tb + b"|" + format(u, "b").encode() + b";"
    if k == 4:
        return b"%300d;" % s
    return b"0x%x %+d % d;" % (u, s, s)


def ops(prog, seed, count):
    r = random.Random(seed)
    script, out = [], bytearray()
    buf = bytearray()
    for _ in range(count):
        op = r.choice("aaassbbuudhhppppprrzocfiwl" if len(buf) < 300000 else "cfw")
        if op == "a":
            t = rtext(r, r.choice([40, 400, 5000]))
            script.append("a " + t); buf += t.encode()
        elif op == "s":
            t = rtext(r)
            script.append("s " + t); buf += t.encode()
        elif op == "b":
            v = r.randrange(M64) if r.random() < .3 else r.randrange(256)
            script.append("b %x" % v); buf.append(v & 255)
        elif op == "u":
            v = rand64(r); script.append("u %x" % v); buf += b"%d" % v
        elif op == "d":
            v = rand64(r); script.append("d %x" % v); buf += b"%d" % signed(v)
        elif op == "h":
            v, w = rand64(r), r.randrange(21)
            script.append("h %x %x" % (v, w))
            buf += b"0x" + format(v, "x").rjust(min(w, 16) or 1, "0").encode()
        elif op == "p":
            k, v, t = r.randrange(6), rand64(r), rtext(r)
            script.append("p %x %x %s" % (k, v, t)); buf += fmt_model(k, v, t)
        elif op == "r":
            n = r.choice([0, 1, 64, r.randrange(5000)])
            k, c = r.randrange(n + 1), r.randrange(256)
            script.append("r %x %x %x" % (n, k, c)); buf += bytes([c]) * k
        elif op == "z":
            script.append("z")
        elif op == "o":
            script.append("o"); buf += bytes(buf)
        elif op == "c":
            script.append("c"); buf.clear()
        elif op == "f":
            script.append("f"); buf.clear()
        elif op == "i":
            n = r.choice([0, 1, 63, 64, 65, r.randrange(3000)])
            script.append("i %x" % n); buf.clear()
        elif op == "w":
            script.append("w"); out += buf; buf.clear()
        elif op == "l":
            script.append("l"); out += b"#%d\n" % len(buf)
    out += buf
    p = subprocess.run([prog, "ops"], input=("\n".join(script) + "\n").encode(),
                       capture_output=True)
    if p.returncode != 0 or p.stdout != bytes(out):
        got = p.stdout
        i = next((i for i in range(min(len(got), len(out))) if got[i] != out[i]),
                 min(len(got), len(out)))
        print("seed %d: rc=%d %s; %d bytes, expected %d; first difference at %d: "
              "got %r want %r" % (seed, p.returncode, p.stderr.decode()[:200],
                                  len(got), len(out), i, got[i:i + 40],
                                  bytes(out[i:i + 40])))
        return 1
    print("seed %d: %d operations, %d bytes: same" % (seed, count, len(out)))
    return 0


def big(prog, mib):
    want = bytearray()
    for i in range(mib):
        want += bytes([65 + i % 26]) * 1048576
    last = bytes([65 + (mib - 1) % 26]) if mib else b"\0"
    want += b"%1000000d|" % mib + b"text".ljust(1000000) + b"|" + last * 4096
    p = subprocess.Popen([prog, "big", str(mib)], stdout=subprocess.PIPE,
                         stderr=subprocess.PIPE)
    got = bytearray()
    while True:                         # a slow reader: the writer blocks a lot
        d = p.stdout.read1(65536)
        if not d:
            break
        got += d
        if len(got) % (1 << 20) < 65536:
            time.sleep(0.002)
    err = p.stderr.read().decode()
    p.wait()
    if p.returncode != 0 or got != want or not err.startswith("rc=0 len=%d " % len(want)):
        print("big: rc=%d stderr=%r got %d bytes, want %d, equal=%s"
              % (p.returncode, err, len(got), len(want), got == want))
        return 1
    sig = int(err.split("signals=")[1])
    if sig == 0:
        print("big: no timer signal arrived during the write"); return 1
    print("big: %d bytes arrived intact through a pipe, %d signals during the write"
          % (len(got), sig))
    return 0


def fmt(outdir, seed):
    r = random.Random(seed)
    ispecs = ["%d", "%u", "%x", "%X", "%o", "%b", "%12d", "%-12d|", "%012d", "%+d",
              "% d", "%.5d", "%08x", "%p", "%c", "%%", "%5%", "%-3c|", "%200d"]
    sspecs = ["%s", "%10s", "%-10s|", "%.2s", "%8.3s", "%-1s", "%300s"]
    dspecs = ["%f", "%.0f", "%.3f", "%e", "%.2e", "%12.4f", "%-12.3f|", "%+.2f",
              "%010.3f"]
    strs = ["", "a", "hello", "with spaces  ", "x" * 50]
    cases = []
    for _ in range(300):
        parts, args = [], []
        for _ in range(r.randrange(1, 6)):
            kind = r.randrange(4)
            if kind == 0:
                parts.append(r.choice(ispecs))
                if "%%" not in parts[-1] and "%5%" not in parts[-1]:
                    args.append(str(signed(rand64(r))))
            elif kind == 1:
                parts.append(r.choice(sspecs)); args.append("s%d" % r.randrange(len(strs)))
            elif kind == 2:
                v = r.choice([0.0, -0.5, 2.5, 1e15, r.uniform(-1e6, 1e6),
                              10 ** r.uniform(-8, 12)])
                parts.append(r.choice(dspecs))
                args.append(str(struct.unpack("<q", struct.pack("<d", v))[0]))
            else:
                parts.append(r.choice(["abc", " ", "\\t", "\\n", "--", "x" * 70]))
            parts.append(r.choice(["", " ", ":"]))
        if r.random() < 0.1:
            parts.append("%d")          # a missing argument
        f = "".join(parts)
        cases.append((f, list(args[:10])))
    L = ['%include "buf.inc"', '%include "str.inc"', "section .bss",
         "b: resb NkBuf_size", "tmp: resb 8192", "bad: resq 1", "section .rodata"]
    for i, s in enumerate(strs):
        L.append('s%d: db "%s", 0' % (i, s))
    nv = 0
    for c, (f, args) in enumerate(cases):     # numbers live in memory
        for j, x in enumerate(args):
            if not x.startswith("s"):
                L.append("v%d: dq %s" % (nv, x)); args[j] = "qword [v%d]" % nv; nv += 1
    L += ["section .text", "global _start", "_start:"]
    for n, (f, args) in enumerate(cases):
        a = "".join(", " + x for x in args)
        if n % 37 == 0:
            L.append("    buf_free b")   # sometimes start from nothing
        L += ['    mov rax, [b + NkBuf.len]', '    mov [tmp + 8000], rax',
              '    sprint tmp, 8000, "%s"%s' % (f, a), "    mov r12, rax",
              '    buf_print b, "%s"%s' % (f, a), "    mov r13, [tmp + 8000]",
              "    cmp rax, r12", "    jne .bad%d" % n,
              "    mov rdi, [b + NkBuf.data]", "    add rdi, r13",
              "    mem_eq rdi, tmp, r12", "    test rax, rax", "    jnz .ok%d" % n,
              ".bad%d:" % n, "    inc qword [bad]",
              '    eprint "case %d differs\\n", %d' % (n, n), ".ok%d:" % n]
    L += ['    print "%d cases, %d differ\\n", ' + str(len(cases)) + ", [bad]",
          "    quit 0", ""]
    open(outdir + "/bfmt.asm", "w").write("\n".join(L))
    return 0


if __name__ == "__main__":
    a = sys.argv
    if a[1] == "ops":
        rc = 0
        for s in range(int(a[3]), int(a[3]) + int(a[4])):
            rc |= ops(a[2], s, 3000)
        sys.exit(rc)
    if a[1] == "big":
        sys.exit(big(a[2], int(a[3])))
    sys.exit(fmt(a[2], int(a[3])))
