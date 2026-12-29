#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""
mkdisks.py [OUTDIR] - builds CP/M-68K disk images (720K, QL format) from the
folders in disks/: every file in disks/NN-name/ goes to build/disks/NN-name.img
(file names are upper-cased; the 8.3 CP/M names are the file names).
"""
import glob
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, 'build', 'disks')
    os.makedirs(out, exist_ok=True)
    for d in sorted(glob.glob(os.path.join(ROOT, 'disks', '[0-9][0-9]-*'))):
        files = sorted(f for f in glob.glob(os.path.join(d, '*'))
                       if os.path.isfile(f) and not f.lower().endswith('.md'))
        img = os.path.join(out, os.path.basename(d) + '.img')
        if os.path.exists(img):
            os.remove(img)
        subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'cpmdisk.py'),
                        'new', img] + files, check=True, stdout=subprocess.DEVNULL)
        print('%s: %d files' % (img, len(files)))


if __name__ == '__main__':
    main()
