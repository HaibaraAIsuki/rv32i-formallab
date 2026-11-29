# Native setup installs OSS CAD Suite in ~/opt.
# Prepending it here also makes VS Code Tasks work when launched from GUI.
OSS_CAD_BIN ?= $(HOME)/opt/oss-cad-suite/bin
export PATH := $(OSS_CAD_BIN):$(PATH)

VERILATOR ?= verilator
SBY ?= sby
BASH ?= bash
RISCV_GCC ?= riscv64-unknown-elf-gcc
RISCV_OBJCOPY ?= riscv64-unknown-elf-objcopy
RISCV_OBJDUMP ?= riscv64-unknown-elf-objdump
RISCV_NM ?= riscv64-unknown-elf-nm
SPIKE ?= spike
COMMON_RTL := rtl/rv32i_pkg.sv rtl/alu.sv rtl/rv32i_decode.sv rtl/rv32i_execute.sv
CPU_RTL := $(COMMON_RTL) rtl/single_cycle_cpu.sv rtl/pipeline_cpu.sv
# GNU Make inside Verilator requires a build directory without spaces.
ifneq ($(word 2,$(CURDIR)),)
workspace_id := $(shell pwd -P | sha256sum | cut -c1-16)
local_sim_cache := $(HOME)/.cache/rv32i-formallab/$(workspace_id)
SIM_DIR ?= $(local_sim_cache)
else
SIM_DIR ?= build
endif

.PHONY: doctor lint sim-alu formal-alu sim-cpu wave-alu toolchain-check test clean sim-rv32i compare-spike formal-cpu

doctor:
	$(BASH) scripts/check-env.sh

lint:
	$(VERILATOR) --lint-only --sv -Wall --top-module single_cycle_cpu $(CPU_RTL)
	$(VERILATOR) --lint-only --sv -Wall --top-module pipeline_cpu $(CPU_RTL)

sim-alu:
	mkdir -p build $(SIM_DIR)/obj_dir
	$(VERILATOR) --binary --trace --timing -Wall --top-module tb_alu --Mdir $(SIM_DIR)/obj_dir tb/tb_alu.sv rtl/alu.sv
	$(SIM_DIR)/obj_dir/Vtb_alu

build/%.elf: sw/asm/%.S Makefile
	mkdir -p build
	$(RISCV_GCC) -march=rv32i -mabi=ilp32 -nostdlib -Wl,-Ttext=0x80000000,-e,_start,--no-relax $< -o $@

build/%.hex: build/%.elf
	$(RISCV_OBJCOPY) -j .text --change-section-address .text=0 -O verilog --verilog-data-width=4 $< $@

sim-cpu: build/alu_smoke.hex
	mkdir -p $(SIM_DIR)/cpu_obj
	$(VERILATOR) --binary --timing -Wall --top-module tb_cpu_smoke --Mdir $(SIM_DIR)/cpu_obj $(CPU_RTL) tb/tb_cpu_smoke.sv
	$(SIM_DIR)/cpu_obj/Vtb_cpu_smoke

$(SIM_DIR)/%/Vtb_rv32i: $(CPU_RTL) tb/tb_rv32i.sv Makefile
	mkdir -p $(SIM_DIR)/$*
	$(VERILATOR) --binary --timing -Wall $(if $(filter pipeline,$*),-DPIPELINE) --top-module tb_rv32i --Mdir $(SIM_DIR)/$* $(CPU_RTL) tb/tb_rv32i.sv

regression_inputs := build/rv32i_regression.elf build/rv32i_regression.hex $(SIM_DIR)/single/Vtb_rv32i $(SIM_DIR)/pipeline/Vtb_rv32i

sim-rv32i: $(regression_inputs)
	python3 scripts/check-cpu.py --sim-dir "$(SIM_DIR)" --nm "$(RISCV_NM)"

compare-spike: $(regression_inputs)
	python3 scripts/check-cpu.py --sim-dir "$(SIM_DIR)" --nm "$(RISCV_NM)" --spike "$(SPIKE)"

formal-cpu:
	bash scripts/prove-cpu.sh

formal-alu:
	$(SBY) -f -d build/alu_formal formal/alu.sby

wave-alu: sim-alu
	gtkwave build/alu.vcd

toolchain-check:
	mkdir -p build
	$(RISCV_GCC) -march=rv32i -mabi=ilp32 -c sw/asm/alu_smoke.S -o build/alu_smoke.o
	$(RISCV_OBJDUMP) -dr build/alu_smoke.o

test: lint sim-alu formal-alu sim-cpu sim-rv32i formal-cpu

clean:
	rm -rf build $(local_sim_cache)
