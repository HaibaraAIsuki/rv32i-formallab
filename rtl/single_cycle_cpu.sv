module single_cycle_cpu #(
    parameter logic [31:0] RESET_PC = 32'h8000_0000
) (
    input logic clk, reset,
    output logic [31:0] pc,
    input logic [31:0] instr,
    output logic fault,
    output logic [31:0] mem_addr, mem_wdata,
    output logic [3:0] mem_rmask, mem_wmask,
    input logic [31:0] mem_rdata,
    output rv32i_pkg::retire_t retire
);
    import rv32i_pkg::*;
    logic [31:0] regs [0:31];
    logic halted;
    decoded_t d;
    retire_t effect;
    logic [1:0] offset;
    rv32i_decode decode(.instr, .d);
    rv32i_execute execute(.valid(!reset && !halted), .d, .pc, .instr,
        .a(regs[d.rs1]), .b(regs[d.rs2]), .effect, .byte_offset(offset));

    assign mem_addr = effect.mem_addr;
    assign mem_wdata = effect.mem_wdata;
    assign mem_rmask = effect.valid ? effect.rmask : 4'b0;
    assign mem_wmask = effect.valid ? effect.wmask : 4'b0;
    assign fault = halted || (effect.valid && effect.trap);

    always_comb begin
        retire = effect;
        if (effect.rmask != 0) begin
            retire.mem_rdata = mem_rdata;
            if (effect.rd != 0) retire.rd_data = load_value(d.funct3, offset, mem_rdata);
        end
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            pc <= RESET_PC;
            halted <= 0;
            for (int i = 0; i < 32; i++) regs[i] <= 0;
        end else if (retire.valid) begin
            pc <= retire.next_pc;
            halted <= retire.trap;
            if (retire.rd != 0) regs[retire.rd] <= retire.rd_data;
        end
    end
endmodule
