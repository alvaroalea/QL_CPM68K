#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""Byte comparison of what the emulated CP/M wrote with the sources."""
import os, subprocess, sys, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = os.path.join(ROOT, 'test')
tmp = tempfile.mkdtemp()
fail = 0


def get(img, name):
    out = os.path.join(tmp, 'x')
    r = subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'cpmdisk.py'),
                        'get', os.path.join(T, img), name, out])
    return open(out, 'rb').read() if r.returncode == 0 else None


def same(img, name, want):
    global fail
    got = get(img, name)
    ok = got is not None and got[:len(want)] == want and \
        set(got[len(want):]) <= {0x1A} and len(got) - len(want) < 128
    print('%s %s:%s' % ('PASS' if ok else 'FAIL', img, name))
    fail |= not ok


def dri(name):
    return open(os.path.join(ROOT, 'dri', 'bin', name), 'rb').read()


same('out_d04.img', 'CB68.OUT', open(os.path.join(ROOT, 'disks', '04-basic-forth-tools', 'CB68.DOC'), 'rb').read())
same('out_b.img', 'PIP.68K', dri('PIP.REL'))
same('out_b.img', 'ED.68K', dri('ED.REL'))
same('out_b.img', 'README.TXT', dri('README.TXT'))
same('out_b.img', 'CPM68K.BIN', open(os.path.join(ROOT, 'build', 'cpm68k_bin'), 'rb').read())
same('out_err.img', 'README.TXT', dri('README.TXT'))
same('out_ed.img', 'HELLO.TXT', b'Hello, QL! (CP/M-68K) "quotes" a+b=c; x_y [ok] {br} '
     b'|pipe| ~tilde @at #hash $cash %pc &and *star\r\nsecond line 0123456789\r\n')
same('out_c.img', 'BIG.TXT', b''.join(b'line %d of a QDOS file\n' % i for i in range(1, 601)))
same('out_c.img', 'AGAIN.68K', open(os.path.join(ROOT, 'build', 'qlfmt.68k'), 'rb').read())
SYS = open(os.path.join(ROOT, 'build', 'cpm68k_bin'), 'rb').read()
same('out_qtools.img', 'SYS.BIN', SYS)
same('out_qtools.img', 'BACK.BIN', SYS)
same('out_qtools.img', 'FMT.BIN', open(os.path.join(ROOT, 'build', 'qlfmt.68k'), 'rb').read())
K = os.path.join(ROOT, 'build', 'kermit')
BIN = open(os.path.join(K, 'in', 'BIN.DAT'), 'rb').read()
same('out_kermit.img', 'TEXT.TXT', open(os.path.join(K, 'in', 'TEXT.TXT'), 'rb').read())
for f in ('BIN0.DAT', 'BIN1.DAT', 'BIN2.DAT'):
    same('out_kermit.img', f, BIN)
for d in ('out', 'noise', 'seven', 'got'):
    p = os.path.join(K, d, 'BIN.DAT')
    ok = os.path.exists(p) and open(p, 'rb').read() == BIN
    print('%s kermit %s' % ('PASS' if ok else 'FAIL', d))
    fail |= not ok
sys.exit(fail)
