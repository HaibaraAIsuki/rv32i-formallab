package rv32i_pkg;
    typedef enum logic [3:0] {
        INVALID, OP_REG, OP_IMM, LUI, AUIPC, JAL, JALR, BRANCH,
        LOAD, STORE, FENCE, ECALL, EBREAK
    } operation_t;

    typedef struct packed {
        operation_t kind;
        logic [3:0] alu_op;
        logic [2:0] funct3;
        logic [31:0] imm;
        logic [4:0] rs1, rs2, rd;
    } decoded_t;

    // One in-order retirement channel, including aligned little-endian memory lanes.
    typedef struct packed {
        logic valid, trap;
        logic [3:0] cause;
        logic [31:0] insn, pc, next_pc;
        logic [4:0] rs1, rs2, rd;
        logic [31:0] rs1_data, rs2_data, rd_data;
        logic [31:0] mem_addr, mem_wdata, mem_rdata;
        logic [3:0] rmask, wmask;
    } retire_t;

    function automatic logic [31:0] load_value(
        input logic [2:0] funct3, input logic [1:0] offset, input logic [31:0] word
    );
        logic [31:0] shifted;
        shifted = word >> {offset, 3'b000};
        case (funct3)
            3'b000: load_value = {{24{shifted[7]}}, shifted[7:0]};
            3'b001: load_value = {{16{shifted[15]}}, shifted[15:0]};
            3'b100: load_value = {24'b0, shifted[7:0]};
            3'b101: load_value = {16'b0, shifted[15:0]};
            default: load_value = shifted;
        endcase
    endfunction
endpackage
