`timescale 1ns/1ps
module tb #(parameter DYNAMIC=1);
    reg clk=0, reset=1;
    always #5 clk=~clk;
    wire [31:0] pc, addr, wdata, xpc, ir, next_pc, result;
    wire [4:0] dest;
    wire [3:0] wmask;
    wire mem_req, mem_write;
    wire mem_ready=1;
    wire [3:0] request_mask;
    wire load, halted, retire, fault, branch, miss, redirect;
    reg [31:0] rom [0:4095], ram [0:1023];
    wire [31:0] insn=pc<16384 ? rom[pc[13:2]] : 0;
    wire [31:0] rdata=ram[addr[11:2]];
    core #(.DYNAMIC(DYNAMIC)) dut(.*);
    integer i, cycle=0, fd, words;
    string image, trace, wave;
    initial begin
        if (!$value$plusargs("image=%s",image) || !$value$plusargs("trace=%s",trace)
            || !$value$plusargs("words=%d",words)) $fatal(1,"missing arguments");
        for (i=0;i<1024;i=i+1) ram[i]=0;
        for (i=0;i<4096;i=i+1) rom[i]=0;
        $readmemh(image,rom,0,words-1);
        fd=$fopen(trace,"w");
        if (!fd) $fatal(1,"trace open");
        if ($value$plusargs("wave=%s",wave)) begin
            $dumpfile(wave);
            $dumpvars(0,dut);
        end
        repeat(3) @(negedge clk);
        reset=0;
    end
    reg [1:0] flush=0;
    always @(posedge clk) if (!reset) begin
        cycle=cycle+1;
        if (cycle>100000) $fatal(1,"timeout");
        if (dut.regs[0] !== 0) $fatal(1,"x0");
        if (flush!=0 && (retire || fault)) $fatal(1,"wrong path");
        flush<=redirect ? 2 : flush!=0 ? flush-1 : 0;
        if ((load || |wmask) && addr[31:12]!=20'h10) $fatal(1,"bad data address %h",addr);
        if (!retire && (load || |wmask || |dest)) $fatal(1,"side effect");
        for (i=0;i<4;i=i+1)
            if (wmask[i]) ram[addr[11:2]][8*i+:8]<=wdata[8*i+:8];
        if (retire)
            $fdisplay(fd,"%h %h %h %h %h %h %h %h %h %h %h %h %h %h",cycle,xpc,ir,next_pc,
                      dest,dest!=0 ? result : 0,load,wmask,(load || |wmask) ? addr : 0,
                      |wmask ? wdata : 0,branch,miss,redirect,(load || |wmask) ? dut.effective : 0);
        if (fault) begin
            $fdisplay(fd,"STOP %h %h %h",cycle,xpc,ir);
            $fclose(fd);
            @(negedge clk);
            if (!halted || retire || load || |wmask) $fatal(1,"halt");
            $finish;
        end
    end
endmodule
