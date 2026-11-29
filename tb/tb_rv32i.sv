// Both implementations use the same Harvard memory model and retirement monitor.
module tb_rv32i;
    localparam logic [31:0] BASE = 32'h8000_0000, DATA_BASE = BASE + 4096;
    logic clk, reset, fault;
    logic [31:0] pc, instr, mem_addr, mem_rdata, mem_wdata;
    logic [3:0] mem_rmask, mem_wmask;
    rv32i_pkg::retire_t retire;
    logic [31:0] rom [0:1023], ram [0:1023];
    logic [31:0] arch_regs [0:31];
    string image;
    int expected_cause;
    logic [31:0] expected_pc;

`ifdef PIPELINE
    pipeline_cpu dut(.*);
`else
    single_cycle_cpu dut(.*);
`endif
    assign instr = pc >= BASE && pc < DATA_BASE ? rom[pc[11:2]] : 32'b0;
    assign mem_rdata = ram[mem_addr[11:2]];

    always_ff @(posedge clk) begin
        if (mem_rmask != 0 || mem_wmask != 0) begin
            if (mem_addr < DATA_BASE || mem_addr >= DATA_BASE + 4096 || mem_addr[1:0] != 0)
                $fatal(1, "Invalid data transaction at %h", mem_addr);
            for (int i = 0; i < 4; i++)
                if (mem_wmask[i]) ram[mem_addr[11:2]][i*8+:8] <= mem_wdata[i*8+:8];
            if (mem_wmask != 0)
                $display("STORE %08x %x %08x", mem_addr, mem_wmask, mem_wdata);
        end
    end

    task automatic tick;
        #1; clk = 1; #1; clk = 0; #1;
    endtask

    initial begin
        clk = 0;
        reset = 1;
        if (!$value$plusargs("image=%s", image) ||
            !$value$plusargs("cause=%d", expected_cause) ||
            !$value$plusargs("trap_pc=%h", expected_pc))
            $fatal(1, "Supply +image +cause +trap_pc");
        foreach (arch_regs[i]) arch_regs[i] = 0;
        foreach (ram[i]) ram[i] = 0;
        foreach (rom[i]) rom[i] = 0;
        $readmemh(image, rom);
        tick();
        reset = 0;
        #1;
        for (int cycles = 0; cycles < 500; cycles++) begin
            if (retire.valid) begin
                if ($isunknown(retire) || retire.rs1_data !== arch_regs[retire.rs1] ||
                    retire.rs2_data !== arch_regs[retire.rs2])
                    $fatal(1, "Incorrect source operands at %h", retire.pc);
                if (retire.rd != 0) arch_regs[retire.rd] = retire.rd_data;
                if (retire.trap) begin
                    if (retire.pc !== expected_pc || int'(retire.cause) != expected_cause ||
                        retire.wmask != 0 || retire.rmask != 0 || retire.rd != 0)
                        $fatal(1, "Unexpected trap at %h cause %d", retire.pc, retire.cause);
                    tick();
                    repeat (5) begin
                        if (!fault || retire.valid || mem_wmask != 0 || mem_rmask != 0 || pc != expected_pc)
                            $fatal(1, "Architectural side effect after trap");
                        tick();
                    end
                    $display("PASS trap_pc=%08x cause=%0d cycles=%0d", expected_pc, expected_cause, cycles);
                    $finish;
                    break;
                end
                $display("RET %08x %08x %08x %02x %08x %08x %x %x %08x",
                    retire.pc, retire.insn, retire.next_pc, retire.rd, retire.rd_data,
                    retire.mem_addr, retire.rmask, retire.wmask, retire.mem_wdata);
            end
            tick();
        end
        if (!fault) $fatal(1, "Retirement timeout");
    end
endmodule
