# RV32I execution and verification

Both cores reset synchronously to `0x80000000` by default and zero their register files. The fetch address selects a 32-bit instruction combinationally. The separate data port presents a word-aligned byte address and four read/write byte enables. A load samples the returned word in the same cycle. Enabled store lanes update memory on the rising edge. The environment supplies valid memory and completes every access without wait states. The tests use separate 4 KiB instruction and data regions, with data at `0x80001000`.

The five-stage core resolves branches, jumps and exceptions in EX. EX/MEM and MEM/WB forward operands to EX, including branch and store operands. ID also sees simultaneous WB writes. A load followed immediately by a consumer holds PC and IF/ID and inserts a bubble in ID/EX. Redirects flush younger instructions. On a trap, older work drains, the faulting instruction retires once with its PC held and no side effects, and the core waits for reset.

| Instruction or event | Execution environment behavior |
| --- | --- |
| FENCE | Retires in order. The single-hart port completes transactions in program order. |
| ECALL / EBREAK | Terminal trap with cause 11 / 3 respectively |
| Unknown instruction, including unsupported extensions | Illegal-instruction trap, cause 2 |
| Misaligned taken control transfer | Instruction-address-misaligned trap, cause 0. JALR clears bit zero before the alignment check. |
| Misaligned halfword or word access | Trap with cause 4 for loads and 6 for stores. Both memory masks remain zero. |

This target models the unprivileged RV32I base. Privileged trap handlers, CSRs, interrupts, peripherals and an FPGA memory controller are outside its execution environment.

## Reproduce the checks

| Command | Evidence |
| --- | --- |
| `make sim-cpu` | Original five-instruction smoke program on the single-cycle reference |
| `make sim-rv32i` | Both cores execute the linked regression ELF's text. Checks each retired PC, instruction, next PC, destination and value, memory address and lanes, masked store value, and the stores observed on the physical bus. Ten directed trap tests also check younger side effects and fault persistence. |
| `make compare-spike` | Runs Spike in RV32I mode on the same ELF up to the terminal EBREAK. Compares its live commit log to the saved trace and compares both RTL cores with that trace. Requires a Spike build with commit logging. |
| `make formal-cpu` | Checks both retirement channels using the upstream riscv-formal instruction models and the local execution-environment rules. The first run fetches the pinned model revision into the ignored build directory. |
| `make test` | Runs lint, the original ALU simulation and proof, the CPU simulations and the CPU formal checks |

The regression executes 55 instructions before the terminal EBREAK and makes six stores. It covers both paths of a backward loop, a call and return through an odd JALR operand, load-to-store and load-to-ALU dependencies, byte enables and signed loads. For example, a byte containing `0x80` produces `0xffffff80` through LB and `0x00000080` through LBU. The final LW writes `0x00808000` to x31. The saved trace was generated with Spike 1.1.1-dev. CI replays this fixture and runs the formal checks.

## Formal scope

Attach `rvfi_adapter` to either core's `retire` port for a single RVFI channel with a 64-bit retirement order, aligned memory addresses and per-byte masks. `formal/cpu.sby` runs three tasks using Yosys with the slang frontend and SMTBMC/Boolector.

- **isa** checks one step of the actual single-cycle core from any running state with an aligned PC and x0 equal to zero. The other registers, instruction and data response are symbolic. It compares the results with the 37 upstream RV32I instruction models. Local assertions cover FENCE, ECALL, EBREAK and remaining illegal encodings.
- **pipeline** checks ten symbolic time steps starting at reset, including instruction semantics at retirement, PC continuity, source values and writeback for an arbitrary tracked register, retirement progress, and physical memory masks/data. Instruction contents at one arbitrary watched address are held stable. Other instruction and read-data inputs remain unconstrained.
- **cover** produces witnesses for a load-use stall, a retired store, a retired trap, and a load followed by a register-writing retirement.

The pipeline result has a ten-step bound. The arbitrary-state single-instruction check and the independent ALU proof have different scopes. The model sources are pinned to [riscv-formal c992aa6](https://github.com/YosysHQ/riscv-formal/tree/c992aa61fdfe0846c5ed90324c596202a1c69b76/insns).

## Reproduced load-use counterexample

In a disposable copy, disable the `else if (load_use)` stall in `pipeline_cpu.sv` by changing its condition to `load_use && 1'b0`. Run `make sim-rv32i`: the single-cycle run passes and the pipeline reports an incorrect source operand at `0x80000078`. The preceding LB at `0x80000074` loads -128 into x25. The dependent ADD needs that value in EX, before the load reaches WB. Run `make formal-cpu` in the same copy to obtain a smaller symbolic counterexample: the watched-register source assertion fails at step 7. Restoring the one-cycle interlock passes both checks.
