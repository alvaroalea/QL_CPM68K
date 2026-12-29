#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""ppm2png.py IN.ppm OUT.png [scale] - tiny converter for emulator dumps"""
import struct, sys, zlib
d = open(sys.argv[1], 'rb').read()
hdr, data = d.split(b'\n', 1)
_, w, h, _ = hdr.split()
w, h = int(w), int(h)
sc = int(sys.argv[3]) if len(sys.argv) > 3 else 2
raw = bytearray()
for y in range(h):
    row = bytearray([0])
    line = data[y * w * 3:(y + 1) * w * 3]
    for x in range(w):
        row += line[x * 3:x * 3 + 3] * sc
    raw += row * sc
def chunk(t, b):
    return struct.pack('>I', len(b)) + t + b + struct.pack('>I', zlib.crc32(t + b) & 0xffffffff)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w * sc, h * sc, 8, 2, 0, 0, 0))
png += chunk(b'IDAT', zlib.compress(bytes(raw))) + chunk(b'IEND', b'')
open(sys.argv[2], 'wb').write(png)
