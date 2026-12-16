# CP/M-68K for the Sinclair QL + Trump Card + QICT OS card
#   make        build build/cpm68k_boot.img (QDOS boot disk) and friends
#   make test   run the emulator test suite (test/run_tests.sh)
QLROM ?= $(HOME)/kicad/QL_Ordago/ref/Minerva_1.98a1.bin

all:
	python3 tools/build.py --rom $(QLROM)

.PHONY: disks
disks:
	python3 tools/mkdisks.py

test: all
	QLROM=$(QLROM) sh test/run_tests.sh

clean:
	rm -rf build test/*.img test/*.log
	$(MAKE) -C emu clean
