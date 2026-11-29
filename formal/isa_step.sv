// One instruction from an arbitrary aligned PC and arbitrary architectural state.
module isa_step(input logic clk, input logic [31:0] instr, mem_rdata);
    rv32i_pkg::retire_t retire;
    logic [31:0] pc, mem_addr, mem_wdata;
    logic [3:0] mem_rmask, mem_wmask;
    single_cycle_cpu dut(.clk, .reset(1'b0), .pc, .instr, .fault(),
        .mem_addr, .mem_wdata, .mem_rmask, .mem_wmask, .mem_rdata, .retire);

    rv32i_reference reference_model(.clk, .reset(1'b0), .retire);
    always_comb begin
        assume (!dut.halted);
        assume (pc[1:0] == 0);
        assume (dut.regs[0] == 0);
        assert (retire.valid && retire.pc == pc && retire.insn == instr);
        assert (retire.rs1_data == dut.regs[retire.rs1] && retire.rs2_data == dut.regs[retire.rs2]);
        assert (retire.rmask == mem_rmask && retire.wmask == mem_wmask);
        if (|mem_rmask) assert (retire.mem_rdata == mem_rdata && retire.mem_addr == mem_addr);
        if (|mem_wmask) assert (retire.mem_wdata == mem_wdata && retire.mem_addr == mem_addr);
    end
endmodule
