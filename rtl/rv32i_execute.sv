module rv32i_execute(
    input logic valid,
    input rv32i_pkg::decoded_t d,
    input logic [31:0] pc, instr, a, b,
    output rv32i_pkg::retire_t effect,
    output logic [1:0] byte_offset
);
    import rv32i_pkg::*;
    wire [31:0] operand_b = d.kind == OP_REG ? b : d.imm;
    wire [31:0] result;
    alu arithmetic(.a(a), .b(operand_b), .op(d.alu_op), .result(result));
    wire [31:0] target = pc + d.imm;
    assign byte_offset = result[1:0];

    logic taken;
    always_comb begin
        case (d.funct3)
            3'b000: taken = a == b;
            3'b001: taken = a != b;
            3'b100: taken = $signed(a) < $signed(b);
            3'b101: taken = $signed(a) >= $signed(b);
            3'b110: taken = a < b;
            3'b111: taken = a >= b;
            default: taken = 0;
        endcase
    end

    logic [3:0] lanes;
    logic misaligned;
    always_comb begin
        case (d.funct3[1:0])
            0: begin lanes = 4'b0001 << byte_offset; misaligned = 0; end
            1: begin lanes = 4'b0011 << byte_offset; misaligned = byte_offset[0]; end
            default: begin lanes = 4'b1111; misaligned = byte_offset != 0; end
        endcase
    end

    always_comb begin
        effect = '0;
        effect.valid = valid;
        effect.pc = pc;
        effect.insn = instr;
        effect.next_pc = pc + 4;
        effect.rs1 = d.rs1;
        effect.rs2 = d.rs2;
        effect.rs1_data = a;
        effect.rs2_data = b;
        effect.rd = d.rd;
        case (d.kind)
            OP_IMM, OP_REG: effect.rd_data = result;
            LUI: effect.rd_data = d.imm;
            AUIPC: effect.rd_data = target;
            JAL, JALR: begin
                effect.rd_data = pc + 4;
                effect.next_pc = d.kind == JAL ? target : (result & 32'hffff_fffe);
            end
            BRANCH: if (taken) effect.next_pc = target;
            LOAD, STORE: begin
                effect.mem_addr = {result[31:2], 2'b00};
                if (misaligned) begin
                    effect.trap = 1;
                    effect.cause = d.kind == LOAD ? 4'd4 : 4'd6;
                end else if (d.kind == LOAD) begin
                    effect.rmask = lanes;
                end else begin
                    effect.wmask = lanes;
                    effect.mem_wdata = b << {byte_offset, 3'b000};
                end
            end
            FENCE: ; // All accesses complete in order on the single-hart memory port.
            default: begin
                effect.trap = 1;
                case (d.kind)
                    ECALL: effect.cause = 11;
                    EBREAK: effect.cause = 3;
                    default: effect.cause = 2;
                endcase
            end
        endcase
        if (effect.next_pc[1:0] != 0) begin
            effect.trap = 1;
            effect.cause = 0;
        end
        if (effect.trap) begin
            effect.next_pc = pc;
            effect.rd = 0;
        end
        if (effect.rd == 0) effect.rd_data = 0;
    end
endmodule
