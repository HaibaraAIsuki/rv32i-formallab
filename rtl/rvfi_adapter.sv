// Attach to either core's retire port to expose a single RVFI channel.
module rvfi_adapter(
    input logic clk, reset,
    input rv32i_pkg::retire_t retire,
    output logic rvfi_valid, rvfi_trap, rvfi_halt, rvfi_intr,
    output logic [1:0] rvfi_mode, rvfi_ixl,
    output logic [63:0] rvfi_order,
    output logic [31:0] rvfi_insn, rvfi_pc_rdata, rvfi_pc_wdata,
    output logic [4:0] rvfi_rs1_addr, rvfi_rs2_addr, rvfi_rd_addr,
    output logic [31:0] rvfi_rs1_rdata, rvfi_rs2_rdata, rvfi_rd_wdata,
    output logic [31:0] rvfi_mem_addr, rvfi_mem_rdata, rvfi_mem_wdata,
    output logic [3:0] rvfi_mem_rmask, rvfi_mem_wmask
);
    assign rvfi_valid = retire.valid && !reset;
    assign rvfi_insn = retire.insn;
    assign rvfi_trap = retire.trap;
    assign rvfi_halt = retire.trap;
    assign rvfi_intr = 0;
    assign rvfi_mode = 2'b11;
    assign rvfi_ixl = 2'b01;
    assign rvfi_pc_rdata = retire.pc;
    assign rvfi_pc_wdata = retire.next_pc;
    assign rvfi_rs1_addr = retire.rs1;
    assign rvfi_rs1_rdata = retire.rs1_data;
    assign rvfi_rs2_addr = retire.rs2;
    assign rvfi_rs2_rdata = retire.rs2_data;
    assign rvfi_rd_addr = retire.rd;
    assign rvfi_rd_wdata = retire.rd_data;
    assign rvfi_mem_addr = retire.mem_addr;
    assign rvfi_mem_rdata = retire.mem_rdata;
    assign rvfi_mem_wdata = retire.mem_wdata;
    assign rvfi_mem_rmask = retire.rmask;
    assign rvfi_mem_wmask = retire.wmask;
    always_ff @(posedge clk) begin
        if (reset) rvfi_order <= 0;
        else if (rvfi_valid) rvfi_order <= rvfi_order + 1;
    end
endmodule
