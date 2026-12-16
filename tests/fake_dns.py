#!/usr/bin/env python3
"""fake_dns.py PORTFILE - a tiny DNS server on 127.0.0.1 for the net tests.

Binds a UDP port chosen by the kernel, writes it to PORTFILE, and answers
A queries by name (case does not matter):
  a.test        10.1.2.3
  alias.test    CNAME real.test, then A 10.9.8.7 (name compression used)
  two.test      two A records: 10.0.0.1 and 10.0.0.2 (first one wins)
  nx.test       NXDOMAIN
  nodata.test   NOERROR but no answer
  fail.test     SERVFAIL
  silent.test   never answers (the client times out)
  wrongid.test  first a reply with a wrong id (to be ignored), then 10.4.4.4
  retry.test    ignores the first query, answers the retry with 10.5.5.5
  broken.test   a reply cut off in the middle of the answer
  anything else NXDOMAIN
Every query is logged to stderr. Runs until killed.
"""
import socket, struct, sys

def qname(data):
    labels, pos = [], 12
    while data[pos]:
        n = data[pos]
        labels.append(data[pos + 1:pos + 1 + n].decode("ascii", "replace"))
        pos += n + 1
    return ".".join(labels).lower(), pos + 5   # end of the question

def name_bytes(name):
    return b"".join(bytes([len(p)]) + p.encode() for p in name.split(".")) + b"\0"

def reply(data, qend, rcode=0, answers=(), qid=None):
    qid = data[:2] if qid is None else qid
    hdr = qid + struct.pack(">HHHHH", 0x8180 | rcode, 1, len(answers), 0, 0)
    return hdr + data[12:qend] + b"".join(answers)

def rr(name, rtype, rdata):
    # name: bytes (a pointer like b"\xc0\x0c" or a full name)
    return name + struct.pack(">HHIH", rtype, 1, 300, len(rdata)) + rdata

def a(name, ip):
    return rr(name, 1, socket.inet_aton(ip))

def main():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("127.0.0.1", 0))
    with open(sys.argv[1], "w") as f:
        f.write(str(s.getsockname()[1]))
    seen = {}
    while True:
        data, peer = s.recvfrom(512)
        if len(data) < 17:
            continue
        name, qend = qname(data)
        seen[name] = seen.get(name, 0) + 1
        print(f"query {name} #{seen[name]}", file=sys.stderr, flush=True)
        ptr = b"\xc0\x0c"                    # the name in the question
        if name == "a.test":
            out = reply(data, qend, 0, [a(ptr, "10.1.2.3")])
        elif name == "alias.test":
            target = name_bytes("real.test")
            # CNAME rdata is real.test; the A record's owner points to it
            # (offset of the CNAME rdata = qend + 12)
            out = reply(data, qend, 0, [rr(ptr, 5, target),
                                        a(struct.pack(">H", 0xC000 | (qend + 12)), "10.9.8.7")])
        elif name == "two.test":
            out = reply(data, qend, 0, [a(ptr, "10.0.0.1"), a(ptr, "10.0.0.2")])
        elif name == "nodata.test":
            out = reply(data, qend, 0)
        elif name == "fail.test":
            out = reply(data, qend, 2)
        elif name == "silent.test":
            continue
        elif name == "wrongid.test":
            bad = bytes([data[0] ^ 0x55, data[1]])
            s.sendto(reply(data, qend, 0, [a(ptr, "10.6.6.6")], qid=bad), peer)
            out = reply(data, qend, 0, [a(ptr, "10.4.4.4")])
        elif name == "retry.test":
            if seen[name] % 2 == 1:
                continue
            out = reply(data, qend, 0, [a(ptr, "10.5.5.5")])
        elif name == "broken.test":
            out = reply(data, qend, 0, [a(ptr, "10.7.7.7")])[:-3]
        else:
            out = reply(data, qend, 3)
        s.sendto(out, peer)

main()
