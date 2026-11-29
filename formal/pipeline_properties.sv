module pipeline_properties(input logic clk, input logic [31:0] instr, mem_rdata,
                           input logic [4:0] watch_at_reset,
                           input logic [31:0] code_addr_at_reset, code_word_at_reset);
    logic reset = 1;
    always_ff @(posedge clk) reset <= 0;
    logic fault;
    logic [31:0] pc, mem_addr, mem_wdata;
    logic [3:0] mem_rmask, mem_wmask;
    rv32i_pkg::retire_t retire;
    pipeline_cpu dut(.*);
    rv32i_reference reference_model(.clk, .reset, .retire);

    // Track an arbitrary register independently of the DUT register file/bypasses.
    logic [4:0] watched;
    logic [31:0] reference_value, expected_pc;
    logic trapped, saw_load;
    logic [31:0] code_addr, code_word;
    logic [2:0] idle_cycles;
    logic [63:0] count;
    always_ff @(posedge clk) begin
        if (reset) begin
            watched <= watch_at_reset;
            code_addr <= code_addr_at_reset;
            code_word <= code_word_at_reset;
            count <= 0;
            idle_cycles <= 0;
            reference_value <= 0;
            expected_pc <= 32'h80000000;
            trapped <= 0;
            saw_load <= 0;
        end else begin
            // A watched instruction-memory word is stable between fetch and retirement.
            if (pc == code_addr) assume (instr == code_word);
            if (!trapped) begin
                assert (idle_cycles <= 4);
                idle_cycles <= retire.valid ? 0 : idle_cycles + 1'b1;
            end
            assert (dut.regs[0] == 0);
            assert (dut.regs[watched] == reference_value);
            assert (pc[1:0] == 0);
            if (retire.valid) begin
                assert (reference_model.rvfi_order == count);
                count <= count + 1;
                if (retire.pc == code_addr) assert (retire.insn == code_word);
                assert (!trapped && retire.pc == expected_pc);
                if (retire.rs1 == watched) assert (retire.rs1_data == reference_value);
                if (retire.rs2 == watched) assert (retire.rs2_data == reference_value);
                if (retire.rd != 0 && retire.rd == watched) reference_value <= retire.rd_data;
                expected_pc <= retire.next_pc;
                trapped <= retire.trap;
                saw_load <= |retire.rmask;
                if (retire.trap) assert (!retire.rd && !retire.rmask && !retire.wmask);
                cover (saw_load && retire.rd != 0 && !retire.trap);
                cover (retire.trap);
            end
            if (!$past(reset)) begin
                // Every physical access corresponds to the very next WB record.
                assert ($past(mem_wmask) == (retire.valid ? retire.wmask : 0));
                assert ($past(mem_rmask) == (retire.valid ? retire.rmask : 0));
                if (retire.valid && |retire.wmask)
                    assert (retire.mem_addr == $past(mem_addr) && retire.mem_wdata == $past(mem_wdata));
                if (retire.valid && |retire.rmask)
                    assert (retire.mem_addr == $past(mem_addr) && retire.mem_rdata == $past(mem_rdata));
            end
            if (trapped) assert (fault && !retire.valid && !mem_wmask && !mem_rmask);
            cover (dut.load_use);
            cover (retire.valid && |retire.wmask);
        end
    end
endmodule
