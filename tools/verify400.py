#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""Check drilink output against DRI's CPM400.SR: every differing long must
point to the same symbol+offset (only common-block placement may differ)."""
import bisect, sys
sr, mapf, binf, mymap = sys.argv[1:5]
mem = {}
for l in open(sr):
    l = l.strip()
    if l[:2] == 'S1':
        n = int(l[2:4], 16); a = int(l[4:8], 16)
        for i, b in enumerate(bytes.fromhex(l[8:8 + 2 * (n - 3)])): mem[a + i] = b
mine = open(binf, 'rb').read()
def rmap(fn, official):
    d = {}
    for l in open(fn):
        p = l.split()
        if len(p) < 2 or p[0] == '#': continue
        try: v = int(p[1], 16)
        except ValueError: continue
        if official and p[-1] == 'abs': continue
        d.setdefault(v, p[0][:8])
    ks = sorted(d)
    return ks, d
ok_, od = rmap(mapf, 1); mk, md = rmap(mymap, 0)
def sym(ks, d, v):
    i = bisect.bisect_right(ks, v) - 1
    return (d[ks[i]], v - ks[i]) if i >= 0 and v - ks[i] < 0x200 else None
lo, hi = min(mem), max(mem)
bad = 0
for a in range(lo, min(hi + 1, 0x400 + len(mine))):
    if mem.get(a) == mine[a - 0x400]: continue
    s = a - ((a - 0x400) % 2); ok = False
    for st in (s - 2, s):
        ov = int.from_bytes(bytes(mem.get(st + i, 0) for i in range(4)), 'big')
        mv = int.from_bytes(mine[st - 0x400:st - 0x400 + 4], 'big')
        x, y = sym(ok_, od, ov), sym(mk, md, mv)
        if x and x == y: ok = True; break
    if not ok:
        bad += 1
        if bad < 10: print('unexplained diff at %x' % a)
print('bytes compared %d, unexplained differences: %d' % (hi + 1 - lo, bad))
sys.exit(1 if bad else 0)
