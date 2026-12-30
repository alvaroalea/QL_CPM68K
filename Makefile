# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
# CP/M-68K for the Sinclair QL + Trump Card + QICT OS card
#   make        build build/cpm68k_boot.img (QDOS boot disk) and friends
#   make disks  utility disks (disks/) into build/disks
#   make te     compile the editor TE (third_party/te) into disks/05-te-editor
#   make soft   more utility disks, with downloaded software (tools/mksoft.py)
#   make gem    GEM (gem/) and its CP/M disk for B:, build/gem/gem.img
#                (GEMLANG=es: the games and the notepad in Spanish)
#   make cad    CAD.68K (extras/cad), and its CP/M disk for B:, build/cad/cad.img
#   make cad-pull  bring to extras/cad what is new in QL_ACad, its own project. Every make
#                does it, except make disks and clean; CADPULL=0: do not
#   make test   run the emulator test suite (test/run_tests.sh)
QLROM ?= $(HOME)/kicad/QL_Ordago/ref/Minerva_1.98a1.bin

PROGS = $(patsubst %,build/bin/%.68K,SETUP QDOSDIR QDOSREAD QDOSWRIT KERMIT)
QLCC  = QLROM=$(QLROM) python3 tools/qlcc.py -o build/bin

# extras/cad is a git subtree of this repository
CADURL    ?= https://github.com/alvaroalea/QL_ACad.git
CADBRANCH ?= main
CADPULL   ?= 1

all: $(if $(filter 0,$(CADPULL)),,cad-pull) $(PROGS)
	python3 tools/mkdist.py build/cpm68k_boot.img

.PHONY: all system disks te soft gem cad cad-pull test clean
.NOTPARALLEL:
# the BIOS and the loader, and what is needed to compile the C programs: the
# emulator and a boot disk without them
system:
	python3 tools/build.py --rom $(QLROM)
	$(MAKE) -s -C emu
	python3 tools/mkdist.py --base build/base.img

# the C programs of the boot disk, with Alcyon C in the emulator
build/bin/KERMIT.68K: src/c/KERMIT.C | system
	$(QLCC) $<
build/bin/%.68K: src/c/%.C src/c/QDISK.C src/c/QDISK.H | system
	$(QLCC) -p $* $< src/c/QDISK.C

disks:
	python3 tools/mkdisks.py

te: all
	QLROM=$(QLROM) python3 tools/mksoft.py --te

# needs the network the first time; the images are for your own use
soft: all
	QLROM=$(QLROM) python3 tools/mksoft.py

GEMLANG ?= en
gem: all
	python3 gem/tools/build.py --lang $(GEMLANG)

cad-pull:
	sh tools/cad_pull.sh $(CADURL) $(CADBRANCH)

cad: all
	python3 extras/cad/tools/build.py

test: all
	QLROM=$(QLROM) sh test/run_tests.sh

clean:
	rm -rf build test/*.img test/*.log
	$(MAKE) -C emu clean
