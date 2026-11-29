module rv32i_decode(input logic [31:0] instr, output rv32i_pkg::decoded_t d);
    import rv32i_pkg::*;
    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];
    always_comb begin
        d = '0;
        d.funct3 = funct3;
        case (opcode)
            7'h33, 7'h13: begin
                d.kind = opcode == 7'h33 ? OP_REG : OP_IMM;
                d.rs1 = instr[19:15];
                d.rd = instr[11:7];
                if (opcode == 7'h33) d.rs2 = instr[24:20];
                d.imm = {{20{instr[31]}}, instr[31:20]};
                case (funct3)
                    3'd0: d.alu_op = (opcode == 7'h33 && instr[30]) ? 4'd1 : 4'd0;
                    3'd1: d.alu_op = 4'd5;
                    3'd2: d.alu_op = 4'd8;
                    3'd3: d.alu_op = 4'd9;
                    3'd4: d.alu_op = 4'd4;
                    3'd5: d.alu_op = instr[30] ? 4'd7 : 4'd6;
                    3'd6: d.alu_op = 4'd3;
                    3'd7: d.alu_op = 4'd2;
                endcase
                if (opcode == 7'h33 || funct3 == 1 || funct3 == 5) begin
                    if (funct7 != 0 && !(funct7 == 7'h20 &&
                        (funct3 == 5 || (funct3 == 0 && opcode == 7'h33))))
                        d.kind = INVALID;
                end
            end
            7'h37, 7'h17: begin
                d.kind = opcode == 7'h37 ? LUI : AUIPC;
                d.rd = instr[11:7];
                d.imm = {instr[31:12], 12'b0};
            end
            7'h6f: begin
                d.kind = JAL;
                d.rd = instr[11:7];
                d.imm = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0};
            end
            7'h67, 7'h03: begin
                d.rs1 = instr[19:15];
                d.rd = instr[11:7];
                d.imm = {{20{instr[31]}}, instr[31:20]};
                if (opcode == 7'h67 && funct3 == 0) d.kind = JALR;
                if (opcode == 7'h03 && (funct3 <= 2 || funct3 == 4 || funct3 == 5))
                    d.kind = LOAD;
            end
            7'h63, 7'h23: begin
                d.rs1 = instr[19:15];
                d.rs2 = instr[24:20];
                if (opcode == 7'h23) begin
                    if (funct3 <= 2) d.kind = STORE;
                    d.imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
                end else begin
                    if (funct3 != 2 && funct3 != 3) d.kind = BRANCH;
                    d.imm = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};
                end
            end
            7'h0f: if (funct3 == 0) d.kind = FENCE;
            7'h73: begin
                if (instr == 32'h00000073) d.kind = ECALL;
                if (instr == 32'h00100073) d.kind = EBREAK;
            end
            default: d.kind = INVALID;
        endcase
    end
endmodule
