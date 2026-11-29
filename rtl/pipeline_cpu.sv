// Five stages, separate combinational instruction/data reads, synchronous masked stores.
module pipeline_cpu #(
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
    logic stopped;
    typedef struct packed {
        logic valid;
        logic [31:0] pc, instr;
    } fetch_t;
    fetch_t if_id;
    typedef struct packed {
        fetch_t fetch;
        decoded_t d;
        logic [31:0] a, b;
    } id_ex_t;
    id_ex_t id_ex;
    retire_t ex_mem, mem_wb, executed, memory_result;
    logic [1:0] ex_offset, mem_offset;

    decoded_t decoded;
    rv32i_decode decode(.instr(if_id.instr), .d(decoded));

    // Register reads share the WB edge with retirement.
    function automatic logic [31:0] read_reg(input logic [4:0] index);
        if (index != 0 && mem_wb.valid && mem_wb.rd == index)
            read_reg = mem_wb.rd_data;
        else read_reg = regs[index];
    endfunction

    // The youngest writer wins. A dependent load consumer waits one cycle in ID.
    function automatic logic [31:0] forward_operand(
        input logic [4:0] src, input logic [31:0] original
    );
        if (src != 0 && ex_mem.valid && ex_mem.rd == src)
            forward_operand = ex_mem.rd_data;
        else if (src != 0 && mem_wb.valid && mem_wb.rd == src)
            forward_operand = mem_wb.rd_data;
        else forward_operand = original;
    endfunction

    rv32i_execute execute(.valid(id_ex.fetch.valid), .d(id_ex.d),
        .pc(id_ex.fetch.pc), .instr(id_ex.fetch.instr),
        .a(forward_operand(id_ex.d.rs1, id_ex.a)),
        .b(forward_operand(id_ex.d.rs2, id_ex.b)),
        .effect(executed), .byte_offset(ex_offset));

    wire load_use = if_id.valid && id_ex.fetch.valid && id_ex.d.kind == LOAD &&
        id_ex.d.rd != 0 && (id_ex.d.rd == decoded.rs1 || id_ex.d.rd == decoded.rs2);
    wire redirect = executed.valid && (executed.trap || executed.next_pc != executed.pc + 4);

    assign mem_addr = ex_mem.mem_addr;
    assign mem_wdata = ex_mem.mem_wdata;
    assign mem_rmask = ex_mem.valid && !reset ? ex_mem.rmask : 4'b0;
    assign mem_wmask = ex_mem.valid && !reset ? ex_mem.wmask : 4'b0;

    always_comb begin
        memory_result = ex_mem;
        if (ex_mem.rmask != 0) begin
            memory_result.mem_rdata = mem_rdata;
            if (ex_mem.rd != 0)
                memory_result.rd_data = load_value(ex_mem.insn[14:12], mem_offset, mem_rdata);
        end
        retire = mem_wb;
        retire.valid = mem_wb.valid && !reset;
    end
    assign fault = !reset && stopped && !ex_mem.valid;

    always_ff @(posedge clk) begin
        if (reset) begin
            pc <= RESET_PC;
            stopped <= 0;
            if_id <= '0;
            id_ex <= '0;
            ex_mem <= '0;
            mem_offset <= 0;
            mem_wb <= '0;
            for (int i = 0; i < 32; i++) regs[i] <= 0;
        end else begin
            if (mem_wb.valid && mem_wb.rd != 0) regs[mem_wb.rd] <= mem_wb.rd_data;
            mem_wb <= memory_result;
            ex_mem <= executed;
            mem_offset <= ex_offset;
            if (redirect) begin
                pc <= executed.next_pc;
                stopped <= executed.trap;
                if_id <= '0;
                id_ex <= '0;
            end else if (stopped) begin
                if_id <= '0;
                id_ex <= '0;
            end else if (load_use) begin
                id_ex <= '0;
            end else begin
                pc <= pc + 4;
                if_id <= {1'b1, pc, instr};
                id_ex.fetch <= if_id;
                id_ex.d <= decoded;
                id_ex.a <= read_reg(decoded.rs1);
                id_ex.b <= read_reg(decoded.rs2);
            end
        end
    end
endmodule
