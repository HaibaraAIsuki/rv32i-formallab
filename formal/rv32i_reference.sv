// Check the real retirement channel against the upstream RV32I instruction models.
module rv32i_reference(input logic clk, reset, input rv32i_pkg::retire_t retire);
    logic rvfi_valid, rvfi_trap, rvfi_halt, rvfi_intr;
    logic [1:0] rvfi_mode, rvfi_ixl;
    logic [63:0] rvfi_order;
    logic [31:0] rvfi_insn, rvfi_pc_rdata, rvfi_pc_wdata;
    logic [4:0] rvfi_rs1_addr, rvfi_rs2_addr, rvfi_rd_addr;
    logic [31:0] rvfi_rs1_rdata, rvfi_rs2_rdata, rvfi_rd_wdata;
    logic [31:0] rvfi_mem_addr, rvfi_mem_rdata, rvfi_mem_wdata;
    logic [3:0] rvfi_mem_rmask, rvfi_mem_wmask;
    rvfi_adapter channel(.*);
    logic spec_valid, spec_trap;
    logic [4:0] rs1, rs2, rd;
    logic [31:0] next_pc, rd_data, addr, wdata;
    logic [3:0] rmask, wmask;
    rvfi_isa_rv32i spec(.rvfi_valid, .rvfi_insn, .rvfi_pc_rdata,
        .rvfi_rs1_rdata, .rvfi_rs2_rdata,
        .rvfi_mem_rdata, .spec_valid, .spec_trap,
        .spec_rs1_addr(rs1), .spec_rs2_addr(rs2), .spec_rd_addr(rd),
        .spec_rd_wdata(rd_data), .spec_pc_wdata(next_pc), .spec_mem_addr(addr),
        .spec_mem_rmask(rmask), .spec_mem_wmask(wmask), .spec_mem_wdata(wdata));

    always_comb assert (rvfi_valid == (retire.valid && !reset));
    always_comb if (rvfi_valid) begin
        assert (rvfi_halt == rvfi_trap && !rvfi_intr && rvfi_mode == 3 && rvfi_ixl == 1);
        assert (rvfi_insn == retire.insn && rvfi_pc_rdata == retire.pc);
        if (spec_valid) begin
            assert (rvfi_trap == spec_trap);
            assert (rvfi_rs1_addr == rs1 && rvfi_rs2_addr == rs2);
            if (!spec_trap) begin
                assert (rvfi_pc_wdata == next_pc);
                assert (rvfi_rd_addr == rd && rvfi_rd_wdata == rd_data);
                assert (rvfi_mem_wmask == wmask && rvfi_mem_rmask == rmask);
                if (|wmask || |rmask) assert (rvfi_mem_addr == addr);
                for (int i = 0; i < 4; i++)
                    if (wmask[i]) assert (rvfi_mem_wdata[i*8+:8] == wdata[i*8+:8]);
            end
        end else if (rvfi_insn[6:0] == 7'h0f && rvfi_insn[14:12] == 0) begin
            assert (!rvfi_trap && rvfi_pc_wdata == rvfi_pc_rdata + 4 && rvfi_rd_addr == 0);
            assert (rvfi_mem_wmask == 0 && rvfi_mem_rmask == 0);
        end else begin
            assert (rvfi_trap);
            case (rvfi_insn)
                32'h00000073: assert (retire.cause == 11);
                32'h00100073: assert (retire.cause == 3);
                default: assert (retire.cause == 2);
            endcase
        end
        if (rvfi_trap) begin
            assert (rvfi_rd_addr == 0 && rvfi_pc_wdata == rvfi_pc_rdata);
            assert (rvfi_mem_wmask == 0 && rvfi_mem_rmask == 0);
        end
    end
endmodule
