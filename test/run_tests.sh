#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
# Builds the disk images and runs every test script in the emulator.
# usage: test/run_tests.sh   (from the cpm68k directory, after tools/build.py)
set -e
cd "$(dirname "$0")/.."
ROM=${QLROM:-$HOME/kicad/QL_Ordago/ref/Minerva_1.98a1.bin}
TCROM=${TCROM:-$HOME/kicad/QL_Ordago/ref/trumpcard_versions/tc219_src/tc219_bin}
make -s -C emu
python3 tools/mkdist.py test/boot.img >/dev/null
python3 tools/mkqldisk.py test/noboot.img DATA build/qlfmt.68k=qlfmt_68k >/dev/null
python3 tools/cpmdisk.py new test/cpm.img tools/cpmdisk.py
python3 tools/cpmdisk.py new test/cpm3.img
python3 tools/cpmdisk.py new test/tools.img build/bin/*.68K build/setup.dat
python3 tools/mkdisks.py >/dev/null
for d in 01-c-compiler-1:d01 02-c-compiler-2:d02 04-basic-forth-tools:d04; do
    cp build/disks/${d%%:*}.img test/${d##*:}.img
done
for b in blank blank2; do rm -f test/$b.img; truncate -s 737280 test/$b.img; done
python3 test/kermit_files.py
python3 tools/cpmdisk.py new test/kermit.img build/kermit/in/BIN.DAT
"${VASM:-vasmm68k_mot}" -quiet -m68000 -Fbin -o build/SERBOTH.68K test/serboth.s
python3 tools/cpmdisk.py new test/serial.img build/SERBOTH.68K
for d in 2:TWO 3:THREE 4:FOUR; do       # one file in each, named after the drive
    echo "drive ${d%%:*}" > build/${d##*:}.TXT
    python3 tools/cpmdisk.py new test/drv${d%%:*}.img build/${d##*:}.TXT
done
gem=
if command -v qcc >/dev/null; then      # (GEM needs the C compiler c68)
    python3 gem/tools/build.py >/dev/null
    cp build/gem/gem.img test/gem.img
    gem=1
fi
fail=0
for t in test/t*.txt; do
    case $t in *_gem*) [ -n "$gem" ] || { echo "SKIP $t"; continue; };; esac
    [ -z "$gem" ] || cp build/gem/gem.img test/gem2.img     # (written by some)
    sed "s|TCROM|$TCROM|" "$t" > test/.script
    if ./emu/qlemu "$ROM" build/cpm68k_bin test/.script > "${t%.txt}.log" 2>&1 \
       && grep -q 'RESULT: OK' "${t%.txt}.log"; then
        echo "PASS $t"
    else
        echo "FAIL $t (see ${t%.txt}.log)"; fail=1
    fi
done
# check the copied data byte by byte
python3 test/check_files.py || fail=1
exit $fail
