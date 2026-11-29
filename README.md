# RV32I-FormalLab

> Learn RISC-V microarchitecture and formal verification by building a small RV32I processor from scratch.

The single-cycle reference core and the five-stage IF/ID/EX/MEM/WB core implement the RV32I base instruction set for a single hart with aligned, little-endian memory. Both cores run the same linked assembly program, expose instruction retirement, and stop precisely on traps. The pipeline forwards register results, interlocks load-use dependencies, and flushes younger instructions on redirects.

## Goals

1. Understand RV32I instruction encoding, registers, control flow, and load/store semantics.
2. Implement an educational single-cycle RV32I CPU in SystemVerilog.
3. Test RTL with simulation and progressively prove properties using Yosys + SymbiYosys.
4. Expose the RISC-V Formal Interface (RVFI) and integrate [riscv-formal](https://github.com/YosysHQ/riscv-formal).
5. Preserve meaningful bugs, counterexamples, fixes, and reproducible evidence in a **Formal-Guided Bug Lab**.

## Core and verification status

| Component | What the repository checks |
| --- | --- |
| Integer datapath and control | Register and immediate ALU operations, upper immediates, all six branches, JAL and JALR |
| Memory | Byte, halfword and word lanes, signed and unsigned loads, masked stores and misalignment traps |
| Execution environment | Ordered FENCE, terminal ECALL/EBREAK, illegal instructions and misaligned control transfers |
| Regression | Both cores versus a Spike retirement fixture, actual bus stores, trap side effects and optional live Spike comparison |
| Formal | ALU combinational proof, arbitrary-state single-instruction ISA checks, ten-step pipeline checks and reachability covers |

The memory timing, formal assumptions and a reproduced load-use counterexample are described in the [verification notes](docs/cpu-verification.md).

## Tooling

- SystemVerilog (RTL)
- [Verilator](https://www.veripool.org/verilator/) (simulation and lint)
- [Yosys](https://github.com/YosysHQ/yosys) and [SymbiYosys](https://github.com/YosysHQ/sby) (formal)
- An SMT solver such as Boolector
- Spike (optional live comparison), RVFI and pinned riscv-formal instruction models

On Ubuntu, the [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) is a convenient option for Yosys/SymbiYosys/solvers. Ensure `verilator` and `sby` are on your `PATH`.

## Quick start (Ubuntu 24.04 + VS Code)

This project uses **native Ubuntu tools** with **VS Code as the editor**; Docker and FPGA boards are not needed.

See the [complete Ubuntu + VS Code installation guide](docs/ubuntu-setup.md). On a machine without Git, install it with `sudo apt install git`. Then:

```bash
mkdir -p ~/projects && cd ~/projects
git clone https://github.com/HaibaraAIsuki/rv32i-formallab.git
cd rv32i-formallab
bash scripts/setup-ubuntu.sh
code .
```

This installer prepares VS Code, Verilator, GTKWave, RISC-V GNU tools, OSS CAD Suite (Yosys / SBY / solver), Python Cocotb and project extensions; it also runs initial checks locally. It needs sudo, an internet connection and disk space. Review the script before running it.

In the VS Code terminal or via **Terminal → Run Task**:

```bash
make doctor            # check installed dependencies
make test              # lint, both cores, ALU and CPU formal checks
make sim-rv32i         # compare both cores against the saved Spike trace
make compare-spike     # repeat with spike installed locally
make formal-cpu        # check the single-cycle and pipeline retirement channels
make sim-cpu           # execute sw/asm/alu_smoke.S on the single-cycle RTL
make wave-alu          # generate wave and open GTKWave
make toolchain-check   # assemble a small RV32I example
```

[GitHub Actions](.github/workflows/rtl-formal.yml) runs starter checks on PRs and pushes. **Check the real Actions results**; a committed workflow is not proof of passing tests.

## Run the single-cycle core

`make sim-cpu` assembles and links `sw/asm/alu_smoke.S` at the reset address `0x80000000`, then loads its text into the testbench instruction memory. The core writes 5, 7, 12 and 7 to x1 through x4. The final JAL leaves x0 at zero and the PC at `0x80000010`. The testbench prints the trace and checks all 32 registers after each clock edge that executes an instruction.

## Start with the ALU

Clone:

```bash
git clone https://github.com/HaibaraAIsuki/rv32i-formallab.git
cd rv32i-formallab
```

When the initial ALU files are present, run:

```bash
make lint
make sim-alu
make formal-alu
```

The formal entry point is `formal/alu.sby`; it checks combinational properties over symbolic ALU inputs. **A bounded pass or an overly restrictive assumption is not a blanket proof of CPU correctness.**

## Repository layout

```text
rtl/           Single-cycle and pipeline cores, shared decode/execute, ALU, RVFI adapter
tb/            Simulation testbenches (Cocotb planned)
formal/        Properties and SymbiYosys configurations
docs/          Learning roadmap and verification notes
sw/            RV32I assembly regressions
```

## References

- [RISC-V Unprivileged ISA specification](https://github.com/riscv/riscv-isa-manual)
- [YosysHQ / sby](https://github.com/YosysHQ/sby)
- [YosysHQ / riscv-formal](https://github.com/YosysHQ/riscv-formal)
- [YosysHQ / NERV](https://github.com/YosysHQ/nerv)

## Scope and evidence

Keep three concepts separate: **simulation passed**, **specific formal properties proved**, and **full ISA conformance**. Each completed stage should record tool versions, exact commands, constraints, outputs, and known limitations.

Licensed under the MIT License.
