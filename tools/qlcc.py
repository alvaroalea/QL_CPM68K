#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""
qlcc.py - compiles C programs with the DRI Alcyon C compiler (disks/01 and
disks/02) running inside the test emulator, and extracts the .68K files.

  qlcc.py [-o OUTDIR] [-l LIB] prog.c [prog2.c ...]

Each file NAME.C becomes NAME.68K in OUTDIR (default: current directory).
  -p PROG  link all the sources into one program PROG.68K (default: one
           program per source file)
  -l LIB   extra library to link after CLIB (default: none; use LIBF.A or
           LIBE.A for floating point, otherwise -U_NOFLOAT is used)
Needs build/ (make) and a QL ROM (QLROM, default as in the Makefile).
The sources must use 8.3 names, headers from disks/02 are available.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROM = os.environ.get('QLROM', os.path.expanduser(
    '~/kicad/QL_Ordago/ref/Minerva_1.98a1.bin'))
sys.path.insert(0, os.path.join(ROOT, 'tools'))


def link(a, out, objs):
    lib = a.l.upper()
    opt = '-R' + ('' if lib else ' -U_NOFLOAT')
    return ['type B:LO68 %s -O %s.68K S.O %s CLIB %s\\n'
            % (opt, out, ' '.join(o + '.O' for o in objs), lib), 'run 200000'] + \
           [x for o in objs for x in ('type ERA %s.O\\n' % o, 'run 3000')]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('-o', default='.')
    ap.add_argument('-l', default='')
    ap.add_argument('-p', default='')
    ap.add_argument('src', nargs='+')
    a = ap.parse_args()
    subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'mkdisks.py')],
                   check=True, stdout=subprocess.DEVNULL)
    tmp = tempfile.mkdtemp(prefix='qlcc')
    d1 = os.path.join(ROOT, 'build', 'disks', '01-c-compiler-1.img')
    work = os.path.join(tmp, 'work.img')
    cpm = [sys.executable, os.path.join(ROOT, 'tools', 'cpmdisk.py')]
    # work disk (C:): the libraries and headers + the sources
    d2 = os.path.join(ROOT, 'disks', '02-c-compiler-2')
    keep = [os.path.join(d2, f) for f in os.listdir(d2)
            if f.upper() in ('CLIB', 'S.O', 'LIBF.A', 'LIBE.A')
            or f.upper().endswith('.H')]
    # headers next to the sources are available too
    for sdir in {os.path.dirname(os.path.abspath(x)) for x in a.src}:
        keep += [os.path.join(sdir, f) for f in os.listdir(sdir)
                 if f.upper().endswith('.H') and len(f) <= 12
                 and f.upper() not in [os.path.basename(k).upper() for k in keep]]
    subprocess.run(cpm + ['new', work] + keep + a.src, check=True,
                   stdout=subprocess.DEVNULL)
    lines = ['disk 0 %s' % os.path.join(ROOT, 'build', 'base.img'),
             'disk 1 %s' % d1, 'disk 2 %s' % work,
             'start 0xF0000', 'wait A> 5000', 'type C:\\n', 'run 3000']
    names = []
    for s in a.src:
        n = os.path.splitext(os.path.basename(s))[0].upper()
        names.append(n)
        lines += ['type B:CP68 -I C: %s.C %s.I\\n' % (n, n), 'run 60000',
                  'type B:C068 %s.I %s.1 %s.2 %s.3 -F\\n' % (n, n, n, n),
                  'run 250000',
                  'type ERA %s.I\\n' % n, 'run 3000',
                  'type B:C168 %s.1 %s.2 %s.S\\n' % (n, n, n), 'run 200000',
                  'type ERA %s.1\\n' % n, 'run 3000',
                  'type ERA %s.2\\n' % n, 'run 3000',
                  'type ERA %s.3\\n' % n, 'run 3000',
                  'type B:AS68 -L -U -S B: %s.S\\n' % n, 'run 200000',
                  'type ERA %s.S\\n' % n, 'run 3000']
        if os.environ.get('QLCC_VERBOSE'):
            lines.append('screen')
        if not a.p:
            lines += link(a, n, [n])
    if a.p:
        lines += link(a, a.p.upper(), names)
        names = [a.p.upper()]
    lines += ['screen', 'save 2 %s' % work]
    script = os.path.join(tmp, 'script')
    open(script, 'w').write('\n'.join(lines) + '\n')
    r = subprocess.run([os.path.join(ROOT, 'emu', 'qlemu'), ROM,
                        os.path.join(ROOT, 'build', 'cpm68k_bin'), script],
                       capture_output=True, text=True)
    out = [l for l in r.stdout.splitlines() if l.startswith('|')
           and l.strip('| ')]
    print('\n'.join(out[-int(os.environ.get('QLCC_LINES', 25)):]))
    # the compiler says it on the screen; everything typed is in the last ones
    bad = [l for l in out if re.search(r'", \*+ \d+: ', l) or 'ndefined symbol' in l
           or 'Exception' in l]
    if bad:
        raise SystemExit('qlcc: ' + bad[0].strip('| '))
    os.makedirs(a.o, exist_ok=True)
    for n in names:
        dst = os.path.join(a.o, n + '.68K')
        r = subprocess.run(cpm + ['get', work, n + '.68K', dst])
        if r.returncode:
            raise SystemExit('qlcc: no ' + n + '.68K')
        print(dst, 'OK')


if __name__ == '__main__':
    main()
