#!/usr/bin/env python3
"""Make a folder tree of text files for testing apps/seek against grep.

    seek_corpus.py DIR

About 400 files in nested folders, ASCII text from a small vocabulary (so
"needle", "Needle", "eta" in "beta" ... occur often), plus the edge cases:
empty files, no final newline, a 200 KB line, files of exactly 256 KiB and
one byte less (seek's read/map boundary), 3 MB (mapped), matches at the
very first and last byte, a hidden folder. Seeded: always the same tree.
"""
import os
import random
import sys

WORDS = ("alpha beta gamma Delta EPSILON zeta eta theta iota kappa lambda mu "
         "nu xi omicron pi rho sigma tau upsilon phi chi psi omega foo_bar foo "
         "bar x1 needle Needle NEEDLE needles haystack _needle needle_ "
         "a b c").split()
PUNCT = [" ", " ", " ", " ", ", ", ". ", "-", "(", ")", ":", "/"]


def line(rng, n=None):
    n = rng.randrange(0, 14) if n is None else n
    return "".join(rng.choice(WORDS) + rng.choice(PUNCT) for _ in range(n)).rstrip()


def text(rng, lines):
    return "\n".join(line(rng) for _ in range(lines)) + "\n"


def main():
    root = sys.argv[1]
    rng = random.Random(4242)
    os.makedirs(root, exist_ok=True)
    dirs = [root]
    for i in range(40):
        d = os.path.join(rng.choice(dirs), "d%d" % i)
        os.makedirs(d, exist_ok=True)
        dirs.append(d)
    for i in range(380):
        d = rng.choice(dirs)
        body = text(rng, rng.choice([0, 1, 3, 10, 50, 200]))
        if rng.random() < 0.15:
            body = body.rstrip("\n")                    # no final newline
        with open(os.path.join(d, "f%d.txt" % i), "w") as f:
            f.write(body)
    def put(name, data):
        with open(os.path.join(root, name), "w") as f:
            f.write(data)
    put("empty.txt", "")
    put("first_last.txt", "needle in the first and last bytes needle")
    put("only.txt", "needle")
    put("longline.txt", line(rng, 20000) + "\nneedle after the long line\n")
    for size in (256 * 1024 - 1, 256 * 1024, 256 * 1024 + 1):
        data = ""
        while len(data) < size:
            data += line(rng) + "\n"
        data = data[:size - 7] + "needle\n"            # a match at the end
        put("exact%d.txt" % size, data)
    put("big.txt", text(rng, 60000))                   # ~3 MB: mapped
    os.makedirs(os.path.join(root, ".hidden"), exist_ok=True)
    put(".hidden/secret.txt", "needle in a hidden folder\n")
    put(".dotfile", "needle in a hidden file\n")


if __name__ == "__main__":
    main()
