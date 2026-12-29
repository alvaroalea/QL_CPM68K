#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""
cpmdisk.py - CP/M-68K QL disk images (raw 737280 bytes, 80 cyl x 2 sides x
9 x 512, sector order cylinder/side/sector) from Linux.

  cpmdisk.py new  IMG [files...]   create a formatted disk with files
  cpmdisk.py ls   IMG              list the directory (user 0..15)
  cpmdisk.py get  IMG NAME.EXT [OUT]
  cpmdisk.py put  IMG files...     add files (user 0)

Layout (same as the BIOS dpb_cpm): 36 records/track (track = cyl*2+side),
1 reserved track (sector 1 = id), 2K blocks, 128 dir entries in blocks 0-1,
dsm 356, 16 bit little endian block numbers, 16K per directory entry.
"""
import os
import struct
import sys

SIZE = 737280
OFF = 36 * 128          # reserved track: 9 sectors
BLS = 2048
DSM = 356
DRM = 128
ID = b'CP/M-68K QL disk, 80x2x9x512\0'


def blk(img, b):
    return OFF + b * BLS


def load(path):
    return bytearray(open(path, 'rb').read())


def entries(img):
    for i in range(DRM):
        o = OFF + i * 32
        yield i, o, img[o:o + 32]


def name83(n):
    n = os.path.basename(n).upper()
    base, _, ext = n.partition('.')
    return (base[:8].ljust(8) + ext[:3].ljust(3)).encode('ascii')


def files(img):
    res = {}
    for i, o, e in entries(img):
        if e[0] > 15:
            continue
        key = (e[0], bytes(x & 0x7F for x in e[1:12]))
        ext = e[12] + 32 * e[14]
        blocks = [e[16 + 2 * k] | e[17 + 2 * k] << 8 for k in range(8)]
        res.setdefault(key, []).append((ext, e[15], blocks))
    return res


def read_file(img, exts):
    data = bytearray()
    for ext, rc, blocks in sorted(exts):
        n = rc * 128
        for b in blocks:
            if not b or n <= 0:
                continue
            take = min(n, BLS)
            data += img[blk(img, b):blk(img, b) + take]
            n -= take
    return bytes(data)


def put(img, name, data):
    used = {0, 1}
    for (u, n), exts in files(img).items():
        for ext, rc, blocks in exts:
            used.update(b for b in blocks if b)
        if u == 0 and n == name83(name):
            raise SystemExit('%s exists' % name)
    free_e = [o for i, o, e in entries(img) if e[0] == 0xE5]
    free_b = [b for b in range(2, DSM + 1) if b not in used]
    data = bytes(data) + b'\x1a' * (-len(data) % 128)
    recs = len(data) // 128
    nb = (len(data) + BLS - 1) // BLS
    nent = max(1, (recs + 127) // 128)
    if nb > len(free_b) or nent > len(free_e):
        raise SystemExit('disk full')
    bl = free_b[:nb]
    for k, b in enumerate(bl):
        chunk = data[k * BLS:(k + 1) * BLS]
        img[blk(img, b):blk(img, b) + len(chunk)] = chunk
    for e in range(nent):
        o = free_e[e]
        ent = bytearray(32)
        ent[0] = 0
        ent[1:12] = name83(name)
        ent[12] = e & 31
        ent[14] = e >> 5
        ent[15] = min(128, recs - e * 128)
        for k in range(8):
            if e * 8 + k < nb:
                struct.pack_into('<H', ent, 16 + 2 * k, bl[e * 8 + k])
        img[o:o + 32] = ent


def main():
    cmd, path = sys.argv[1], sys.argv[2]
    if cmd == 'new':
        img = bytearray(b'\xe5' * SIZE)
        img[0:512] = ID.ljust(512, b'\0')
        img[512:OFF] = bytes(OFF - 512)
        for f in sys.argv[3:]:
            put(img, f, open(f, 'rb').read())
        open(path, 'wb').write(img)
    elif cmd == 'put':
        img = load(path)
        for f in sys.argv[3:]:
            put(img, f, open(f, 'rb').read())
        open(path, 'wb').write(img)
    elif cmd == 'ls':
        img = load(path)
        for (u, n), exts in sorted(files(img).items()):
            size = len(read_file(img, exts))
            print('%2d %s.%s %7d' % (u, n[:8].decode(), n[8:].decode(), size))
    elif cmd == 'get':
        img = load(path)
        want = name83(sys.argv[3])
        for (u, n), exts in files(img).items():
            if n == want:
                out = sys.argv[4] if len(sys.argv) > 4 else sys.argv[3].lower()
                open(out, 'wb').write(read_file(img, exts))
                return
        raise SystemExit('not found')


if __name__ == '__main__':
    main()
