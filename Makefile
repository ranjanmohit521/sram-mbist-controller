AW ?= 3
DW ?= 4
BG ?= 3
SRC = rtl/mbist_ctrl.v rtl/mbist_wrapper.v tb/sram_fault_model.v tb/tb_mbist.v

.PHONY: test test-large synth clean

# Exhaustive fault campaign on an 8 x 4 memory. Needs Verilator 5.
test:
	verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -O3 \
	    --top-module tb_mbist -GAW=$(AW) -GDW=$(DW) -GNUM_BG=$(BG) \
	    --Mdir build/$(AW)_$(DW)_$(BG) $(SRC)
	./build/$(AW)_$(DW)_$(BG)/Vtb_mbist

test-large:
	$(MAKE) test AW=4 DW=8 BG=4

synth:
	mkdir -p build
	yosys -s scripts/synth.ys
	cat build/area.txt

clean:
	rm -rf build
