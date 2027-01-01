# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 Alvaro Alea
# CAD, for the Sinclair QL: CAD.68K for CP/M-68K, and CAD_exe for QDOS
#   make         build/cad.img, a CP/M disk for B:
#   make qdos    build/qdos/acad-qdos.img, a disk of QDOS, that starts with BOOT
#   make test    the tests, in the emulator of QL_CPM68K (which is built first)
#   make test-qdos   the ones of QDOS, in sQLux (test/test_qdos.py)
# It needs QL_CPM68K, in ../QL_CPM68K or where CPM68K says (tools/cpm68k.py)
QLROM ?= $(HOME)/kicad/QL_Ordago/ref/Minerva_1.98a1.bin
export QLROM

.PHONY: all qdos system test test-qdos
.NOTPARALLEL:
all:
	python3 tools/build.py

qdos:
	python3 tools/build_qdos.py

test-qdos: qdos
	python3 test/test_qdos.py

# the boot disk and the emulator (CADPULL=0: its extras/cad is not used here)
system:
	d=$$(python3 tools/cpm68k.py) && $(MAKE) -C "$$d" CADPULL=0 all

test: system all
	python3 test/test_cad.py
