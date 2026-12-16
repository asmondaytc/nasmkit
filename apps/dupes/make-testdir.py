#!/usr/bin/env python3
"""make-testdir.py [DIR] - build a test folder for dupes (default:
apps/dupes/testdir, next to this script). Always the same files: the
contents come from a fixed random seed, and the modification times are set,
so "keep the oldest" has a known answer. Removes DIR first if it exists."""
import os, random, shutil, sys, time

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "testdir"))
R = random.Random(1234)
def blob(n): return bytes(R.getrandbits(8) for _ in range(n))
DAY = 86400
base = time.mktime((2024, 1, 1, 12, 0, 0, 0, 0, -1))

if os.path.isdir(root):
    shutil.rmtree(root)
made = []
def put(rel, data, age_days):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(data)
    t = base + age_days * DAY            # bigger = newer
    os.utime(p, (t, t))
    made.append(rel)

photo1 = blob(300_000)                    # "photos": 300 KB of noise each
photo2 = blob(180_000)
photo3 = blob(250_000)
song   = blob(1_200_000)                  # a 1.2 MB "song"
report = b"Quarterly report\n" + b"All numbers are fine.\n" * 400
notes  = b"shopping: milk, eggs, bread\n"
head   = blob(4096)                       # shared first 4 KiB
# three copies of a photo, with different ages
put("Photos/2024/IMG_0412.jpg", photo1, 0)            # the oldest
put("Photos/phone/IMG_0412 (1).jpg", photo1, 30)
put("Backup/Photos/2024/IMG_0412.jpg", photo1, 60)
put("Photos/2024/IMG_0413.jpg", photo2, 1)
put("Backup/Photos/2024/IMG_0413.jpg", photo2, 61)
put("Photos/2024/IMG_0414.jpg", photo3, 2)            # unique
# same size as IMG_0412, differs only in the very last byte: NOT a copy
put("Photos/edited/IMG_0412-edit.jpg", photo1[:-1] + bytes([photo1[-1] ^ 1]), 5)
# the song twice, plus a hard link to one of them
put("Music/Album/01 Song.flac", song, 10)
put("Downloads/01 Song.flac", song, 40)
os.makedirs(os.path.join(root, "Music/Favourites"), exist_ok=True)
os.link(os.path.join(root, "Music/Album/01 Song.flac"), os.path.join(root, "Music/Favourites/01 Song.flac"))
# documents: same text under different names
put("Documents/report-final.txt", report, 20)
put("Documents/report-final (copy).txt", report, 21)
put("Documents/old/report.txt", report, 3)
put("Documents/notes.txt", notes, 4)
put(".config/app/notes.txt", notes, 50)              # hidden folder
# same first 4 KiB and same size, different after: NOT copies
put("Data/a.bin", head + blob(6000), 7)
put("Data/b.bin", head + blob(6000), 8)
# empty files (only counted with -z)
put("Data/empty1", b"", 9)
put("Data/empty2", b"", 9)
# a symbolic link to a photo: never followed
os.symlink("../Photos/2024/IMG_0413.jpg", os.path.join(root, "Data/link-to-photo.jpg"))
print(f"made {root}: {len(made)} files, 1 hard link, 1 symbolic link")
