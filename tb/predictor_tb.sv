`timescale 1ns/1ps
module predictor_tb;
    reg clk=0, reset=1, train=0, taken=0;
    reg [31:0] fetch_pc=0, branch_pc=0;
    wire predict;
    predictor dut(.*);
    always #5 clk=~clk;
    integer i;
    task automatic step(input direction, input [1:0] expected);
        begin
            taken=direction;
            @(negedge clk);
            if (dut.counters[branch_pc[7:2]] !== expected || predict !== expected[1])
                $fatal(1,"counter %d expected %b",branch_pc[7:2],expected);
        end
    endtask
    initial begin
        @(negedge clk);
        reset=0;
        for (i=0;i<64;i=i+1) begin
            fetch_pc=i*4;
            branch_pc=fetch_pc+256;
            train=0;
            step(1,1);
            train=1;
            step(0,0); step(0,0);
            step(1,1); step(1,2); step(1,3); step(1,3);
            step(0,2); step(0,1); step(0,0);
        end
        reset=1;
        @(negedge clk);
        for (i=0;i<64;i=i+1)
            if (dut.counters[i] !== 1) $fatal(1,"reset");
        $display("PASS 64 counters, both saturation limits, aliasing and reset");
        $finish;
    end
endmodule
