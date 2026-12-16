#!/usr/bin/env python3
"""tests/dupes/race.py DUPES MAKE_TESTDIR DIR - files change while dupes
waits for "yes": they must be left alone, everything else still done.
Runs dupes -D in a pseudo-terminal (so it can ask), and at the question:
  1. changes the bytes of a copy, keeping its size and its time stamps
     (only the byte-by-byte check can notice)
  2. replaces another copy by a new file under the same name (new inode)
  3. changes the file that was to be kept in another group
then types "yes" and checks the result."""
import os, pty, subprocess, sys, time
dupes, make, d = (os.path.abspath(a) for a in sys.argv[1:4])
subprocess.run([sys.executable, "-I", make, d], check=True, stdout=subprocess.DEVNULL)
p = lambda rel: os.path.join(d, rel)
pid, fd = pty.fork()
if pid == 0:
    os.chdir(d)
    os.execv(dupes, [dupes, "-D"])
out = b""
while b"Type yes" not in out:
    out += os.read(fd, 4096)
# 1. same size, same times, other bytes
victim = p("Backup/Photos/2024/IMG_0412.jpg")
st = os.stat(victim)
with open(victim, "r+b") as f:
    f.seek(1000); b = f.read(1); f.seek(1000); f.write(bytes([b[0] ^ 0xFF]))
os.utime(victim, ns=(st.st_atime_ns, st.st_mtime_ns))
# 2. a new file under the same name
other = p("Documents/report-final.txt")
data = open(other, "rb").read()
os.rename(other, other + ".old"); open(other, "wb").write(data); os.unlink(other + ".old")
# 3. the file to be kept in the song group changes
with open(p("Music/Album/01 Song.flac"), "ab") as f:
    f.write(b"!")
os.write(fd, b"yes\n")
while True:
    try:
        chunk = os.read(fd, 4096)
    except OSError:
        break
    if not chunk: break
    out += chunk
_, status = os.waitpid(pid, 0)
text = out.decode(errors="replace")
code = os.waitstatus_to_exitcode(status)
gone = lambda rel: not os.path.lexists(p(rel))
checks = {
  "exit status 1 (some files left alone)": code == 1,
  "changed bytes noticed, copy kept": not gone("Backup/Photos/2024/IMG_0412.jpg") and "IMG_0412.jpg: its contents differ" in text,
  "the other IMG_0412 copy still deleted": gone("Photos/phone/IMG_0412 (1).jpg"),
  "replaced file noticed, kept": not gone("Documents/report-final.txt") and "report-final.txt: changed since the scan" in text,
  "the other report copy still deleted": gone("Documents/report-final (copy).txt"),
  "kept file changed: its group left alone": not gone("Downloads/01 Song.flac") and "01 Song.flac changed since the scan; its group is left alone" in text,
  "unrelated groups done": gone("Backup/Photos/2024/IMG_0413.jpg") and gone(".config/app/notes.txt"),
  "summary": "Deleted 4 files (4 names)" in text and "3 files were left alone" in text,
}
bad = [k for k, v in checks.items() if not v]
for k, v in checks.items():
    print(("ok   " if v else "FAIL ") + k)
if bad or os.environ.get("SHOW"):
    print(text)
if bad:
    sys.exit(1)
