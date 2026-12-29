#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""
mkkeys.py - keyboard layouts and accented fonts for the BIOS and SETUP

  from tools/keyboards.txt and a QL ROM image (accented characters) makes
    build/cfgkeys.bin   layout UK, the one inside the BIOS (src/cfg.inc)
    build/cfgfont.bin   characters $80-$BF of the ROM, 9 bytes each
    build/setup.dat     what SETUP.68K offers: "QLSETUP1", number of layouts
                        (word), length of a layout (word), QL font, Greek
                        font, layouts

A layout: name[8], flags (word; bit 0: it has a second alphabet, bit 1: it
wants the Greek font), the two accents alone, 4 spare bytes, 6 planes of 64
keys (plain, CTRL, SHIFT, CTRL+SHIFT, second alphabet plain and SHIFT; 0 =
nothing) and 2 lists of 8 pairs letter, accented letter for the dead keys.

Differences with QDOS, for CP/M: CTRL+[ ] \\ ` give the ASCII control codes
as on every other terminal, when the layout has those keys unshifted.
"""
import re
import struct
import sys
import os

HERE = os.path.dirname(os.path.abspath(__file__))
LAYOUT = 16 + 6 * 64 + 32
SPECIAL = {0x0A, 0x09, 0x1B, 0x20}

# Greek letters, own drawing: 5 x 9 pixels, rows separated by /, the end of
# the empty ones left out. "=X" copies the Latin letter of the QL font.
GREEK = {
    0x80: '=A', 0x81: '=B', 0x84: '=E', 0x85: '=Z', 0x86: '=H', 0x88: '=I',
    0x89: '=K', 0x8B: '=M', 0x8C: '=N', 0x8E: '=O', 0x90: '=P', 0x93: '=T',
    0x94: '=Y', 0x96: '=X', 0xAE: '=o',
    0x82: '#####/#...#/#..../#..../#..../#..../#....',
    0x83: '..#../..#../.#.#./.#.#./#...#/#...#/#####',
    0x87: '.###./#...#/#...#/#####/#...#/#...#/.###.',
    0x8A: '..#../..#../.#.#./.#.#./#...#/#...#/#...#',
    0x8D: '#####/#...#/...../.###./...../#...#/#####',
    0x8F: '#####/#...#/#...#/#...#/#...#/#...#/#...#',
    0x91: '#####/#...#/.#.../..#../.#.../#...#/#####',
    0x92: '#####/#...#/.#.../..#../.#.../#...#/#####',
    0x95: '..#../.###./#.#.#/#.#.#/#.#.#/.###./..#..',
    0x97: '#.#.#/#.#.#/#.#.#/.###./..#../..#../..#..',
    0x98: '.###./#...#/#...#/#...#/#...#/.#.#./##.##',
    0xA0: '...../...../.##.#/#..#./#..#./#..#./.##.#',
    0xA1: '.##../#..#./#..#./###../#..#./#...#/####./#..../#....',
    0xA2: '...../...../#...#/#...#/.#.#./..#../..#../..#../..#..',
    0xA3: '.###./#..../.#.../.###./#...#/#...#/.###.',
    0xA4: '...../...../.####/#..../.###./#..../.####',
    0xA5: '#####/...#./..#../.#.../#..../#..../.###./....#/...#.',
    0xA6: '...../...../#.##./##..#/#...#/#...#/#...#/....#/....#',
    0xA7: '.##../#..#./#..#./####./#..#./#..#./.##..',
    0xA8: '...../...../.#.../.#.../.#.../.#..#/..##.',
    0xA9: '...../...../#..#./#.#../##.../#.#../#..#.',
    0xAA: '##.../..#../..#../.#.#./.#.#./#...#/#...#',
    0xAB: '...../...../#...#/#...#/#...#/#..##/###.#/#..../#....',
    0xAC: '...../...../#...#/#...#/#...#/.#.#./..#..',
    0xAD: '#####/.#.../.#.../..##./.#.../#..../.###./....#/..##.',
    0xAF: '...../...../#####/.#.#./.#.#./.#.#./.#.##',
    0xB0: '...../...../.###./#...#/#...#/#...#/####./#..../#....',
    0xB1: '...../...../.####/#..#./#...#/#...#/.###.',
    0xB2: '...../...../.####/#..../#..../.###./....#/..##.',
    0xB3: '...../...../#####/..#../..#../..#../...##',
    0xB4: '...../...../#...#/#...#/#...#/#...#/.###.',
    0xB5: '...../...../#.##./#.#.#/#.#.#/#.#.#/.###./..#../..#..',
    0xB6: '...../...../#...#/.#.#./..#../..#../.#.#./#...#',
    0xB7: '...../...../#.#.#/#.#.#/#.#.#/#.#.#/.###./..#../..#..',
    0xB8: '...../...../.#.#./#...#/#.#.#/#.#.#/.#.#.',
    0xB9: '.#.#./...../#...#/#...#/#...#/#...#/.###.',
}
ACCENT = {0x99: 0xA0, 0x9A: 0xA4, 0x9B: 0xA6, 0x9C: 0xA8, 0x9D: 0xAE,
          0x9E: 0xB4, 0x9F: 0xB8}
SAME = {0xBA: 0xB8, 0xBB: 0xB9, 0xBC: 0xBC, 0xBD: 0xBD, 0xBE: 0xBE,
        0xBF: 0xBF}                     # « » and arrows of the QL font


def fonts_from_rom(rom):
    """first font (chars $1F-$7F) and second one (from $80, 64 characters)"""
    d = open(rom, 'rb').read()
    A = bytes([0x38, 0x44, 0x44, 0x7C, 0x44, 0x44, 0x44, 0x00, 0x00])
    for i in range(len(d) - 1600):
        if d[i] != 0x1F or d[i + 1] != 0x60:
            continue
        f = d[i + 2:i + 2 + 97 * 9]
        if f[(0x41 - 0x1F) * 9:(0x42 - 0x1F) * 9] != A:
            continue
        j = i + 2 + 97 * 9              # the second one follows: header
        for k in range(3):              # (7F 40, or 2 bytes in Minerva)
            if d[j + k:j + k + 2] == b'\x7F\x40':
                j += k
                break
        g = j + 2 + 9
        return f, d[g:g + 64 * 9]
    raise SystemExit('font not found in ' + rom)


def greek_font(f1, f2):
    out = {}
    for c, t in GREEK.items():
        if t[0] == '=':
            o = (ord(t[1]) - 0x1F) * 9
            out[c] = f1[o:o + 9]
            continue
        rows = [int(r.replace('.', '0').replace('#', '1'), 2) << 2
                for r in t.split('/')]
        out[c] = bytes(rows + [0] * (9 - len(rows)))
    for c, b in ACCENT.items():
        g = bytearray(out[b])
        g[0] = 0x08                     # ...#.  over the letter
        out[c] = bytes(g)
    for c, q in SAME.items():
        out[c] = f2[(q - 0x80) * 9:(q - 0x7F) * 9]
    return b''.join(out[c] for c in range(0x80, 0xC0))


def read_layouts(path):
    lays, cur = [], None
    for n, l in enumerate(open(path), 1):
        w = l.split('#')[0].split()
        if not w:
            continue
        if w[0] == 'layout':
            cur = dict(name=w[1], key=[], alt=[], dead={}, greek=False)
            if len(w) == 4:
                o = [x for x in lays if x['name'] == w[3]][0]
                cur = dict(o, name=w[1], key=[bytes(p) for p in o['key']])
            lays.append(cur)
        elif w[0] in ('key', 'alt'):
            p = bytes.fromhex(w[1])
            if len(p) != 61:
                raise SystemExit('%s:%d: %d keys' % (path, n, len(p)))
            cur[w[0]].append(p)
        elif w[0] == 'dead':
            cur['dead'][int(w[1], 16)] = (int(w[2], 16), bytes.fromhex(w[3]))
        elif w[0] == 'swap':
            a, b = int(w[1], 16), int(w[2], 16)
            cur['key'] = [p.translate(bytes.maketrans(bytes([a, b]),
                                                      bytes([b, a])))
                          for p in cur['key']]
        elif w[0] == 'font':
            cur['greek'] = True
        else:
            raise SystemExit('%s:%d: %r' % (path, n, w[0]))
    return lays


def pack(l, specials):
    """layout -> LAYOUT bytes"""
    plain, shift, ctrl, cshift = l['key']
    ctrl = bytearray(ctrl)
    for k, c in enumerate(plain):
        if c in b'[\\]':
            ctrl[k] = c & 0x1F
        elif c == 0x60:
            ctrl[k] = 0
    alt = l['alt'] or [bytes(61)] * 2
    out = l['name'].encode().ljust(8)
    dead = b''
    alone = b''
    for code in (0xFE, 0xFF):
        ch, pairs = l['dead'].get(code, (0, b''))
        alone += bytes([ch])
        dead += pairs.ljust(16, b'\0')
    out += struct.pack('>H', (1 if l['alt'] else 0) | (2 if l['greek'] else 0))
    out += alone + bytes(4)
    for p in (plain, ctrl, shift, cshift, alt[0], alt[1]):
        # the special keys are decoded by the BIOS itself
        out += bytes(3) + bytes(0 if k in specials else c
                                for k, c in enumerate(p))
    out += dead
    if len(out) != LAYOUT or len(l['name']) > 8:
        raise SystemExit('bad layout ' + l['name'])
    return out


def main():
    rom, build = sys.argv[1:3]
    lays = read_layouts(os.path.join(HERE, 'keyboards.txt'))
    # special keys: where the UK table has ENTER, cursor, F1-F5, CAPS...
    uk = lays[0]['key'][0]
    sp = {k for k, c in enumerate(uk) if c in SPECIAL or c >= 0xC0}
    for l in lays:
        for k in sp:
            if l['key'][0][k] != uk[k]:
                raise SystemExit('%s: special key %d differs: %02X'
                                 % (l['name'], k + 3, l['key'][0][k]))
        for k, c in enumerate(l['key'][0]):
            if k not in sp and 0xC0 <= c < 0xFE:
                print('mkkeys: %s key %d: %02X' % (l['name'], k + 3, c))
    f1, f2 = fonts_from_rom(rom)
    packed = [pack(l, sp) for l in lays]

    def w(name, data):
        open(os.path.join(build, name), 'wb').write(data)
    w('font.bin', f1)
    w('cfgfont.bin', f2)
    w('cfgkeys.bin', packed[0])
    w('setup.dat', b'QLSETUP1' + struct.pack('>HH', len(packed), LAYOUT) +
      f2 + greek_font(f1, f2) + b''.join(packed))


if __name__ == '__main__':
    main()
