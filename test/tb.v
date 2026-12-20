
`timescale 1ns/1ps
module tb;
    reg clk=0,rst=1,run=0,host_we=0;
    reg [6:0] host_addr=0;
    reg [7:0] host_wdata=0;
    wire [7:0] host_rdata, a,b,psw;
    wire [15:0] pc;
    wire retire,fault,done;
    reg host_prog_we=0;
    reg [4:0] host_prog_addr=0;
    reg [7:0] host_prog_data=0;
    shared8051 dut(.clk(clk),.rst(rst),.run(run),.host_we(host_we),
        .host_addr(host_addr),.host_wdata(host_wdata),.host_rdata(host_rdata),
        .host_prog_we(host_prog_we),.host_prog_addr(host_prog_addr),.host_prog_data(host_prog_data),
        .dbg_pc(pc),.dbg_a(a),.dbg_b(b),.dbg_psw(psw),.retire(retire),.fault(fault),.done(done));
    always #5 clk=~clk;

    reg [7:0] initial_mem[0:639]; // 5 workloads * 128 bytes
    reg [7:0] program_mem[0:104]; // 5 workloads * 21 bytes
    reg [39:0] expected_meta[0:219]; // PC:16, A/B/PSW:8 each
    reg [7:0] expected_ram[0:28159];
    reg [7:0] expected_cycles[0:219];
    reg [7:0] lengths[0:4];
    integer w,j,k,i,idx=0,clks,work_clks,total_clks=0, trace_fd;
    reg [1023:0] vcd_file,trace_file;
    initial begin
        if(!$value$plusargs("vcd=%s",vcd_file)) vcd_file="sim.vcd";
        if(!$value$plusargs("trace=%s",trace_file)) trace_file="retirement.csv";
        $dumpfile(vcd_file);
        $dumpvars(0,clk,rst,run,retire,fault,done,pc,a,b,psw,host_addr,host_rdata);
        trace_fd=$fopen(trace_file,"w");
        if(trace_fd==0) $fatal(1,"Unable to open retirement trace");
        $fdisplay(trace_fd,"workload,instruction,active_cycles,pc,a,b,psw,sum");
        $readmemh("initial_ram.mem",initial_mem);
        $readmemh("program.mem",program_mem);
        $readmemh("expected_meta.mem",expected_meta);
        $readmemh("expected_ram.mem",expected_ram);
        $readmemh("expected_cycles.mem",expected_cycles);
        $readmemh("lengths.mem",lengths);
        for(w=0;w<5;w=w+1) begin
            @(negedge clk); rst=1; run=0; host_we=0; host_prog_we=0;
            repeat(2) @(posedge clk);
            @(negedge clk); rst=0;
            // Load the 21-byte program for this workload (byte 5 = len).
            for(j=0;j<21;j=j+1) begin
                @(negedge clk);host_prog_we=1;host_prog_addr=j[4:0];host_prog_data=program_mem[w*21+j];
            end
            @(negedge clk); host_prog_we=0;
            // Load exactly one byte per cycle via the same RAM port.
            // Only the X (0x40) and W (0x50) slots are non-zero; R0/R1/R2
            // and RAM[30H] start at 0 and are set by the init program.
            for(j=0;j<128;j=j+1) begin
                @(negedge clk);host_we=1;host_addr=j[6:0];host_wdata=initial_mem[w*128+j];
            end
            @(negedge clk); host_we=0;
            work_clks=0;
            for(k=0;k<4+8*lengths[w];k=k+1) begin
                @(negedge clk); run=1; clks=0;
                do begin
                    @(posedge clk); #1;clks=clks+1;
                    if(fault!==1'b0 || clks>20) $fatal(1,"fault/timeout w=%0d instruction=%0d",w,k);
                end while(retire!==1'b1);
                run=0;
                if({pc,a,b,psw}!==expected_meta[idx])
                    $fatal(1,"state w=%0d i=%0d got=%h expected=%h",w,k,{pc,a,b,psw},expected_meta[idx]);
                if(clks!=={24'd0,expected_cycles[idx]})
                    $fatal(1,"cycles w=%0d i=%0d got=%0d expected=%0d",w,k,clks,expected_cycles[idx]);
                if(done!==((k+1)==4+8*lengths[w])) $fatal(1,"done not aligned");
                for(i=0;i<128;i=i+1) begin
                    host_addr=i[6:0]; #1;
                    if(host_rdata!==expected_ram[idx*128+i])
                        $fatal(1,"RAM mismatch w=%0d i=%0d addr=%02h got=%h expected=%h",w,k,i,host_rdata,expected_ram[idx*128+i]);
                end
                host_addr=7'h30; #1;
                $fdisplay(trace_fd,"%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",w,k+1,clks,pc,a,b,psw,host_rdata);
                work_clks=work_clks+clks; total_clks=total_clks+clks; idx=idx+1;
            end
            $display("PASS workload %0d, n=%0d, SUM=%0d, active clocks=%0d",w,lengths[w],host_rdata,work_clks);
        end
        $fclose(trace_fd);
        if(idx!=220 || total_clks!=1180) $fatal(1,"unexpected trace totals");
        $display("PASS ALL: retirements=%0d active_clocks=%0d",idx,total_clks);
        $finish;
    end
    initial begin #3000000; $fatal(1,"Global timeout"); end
endmodule
