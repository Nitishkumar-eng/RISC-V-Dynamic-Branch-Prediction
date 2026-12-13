`timescale 1ns/1ps
module demo_tb;
    reg clk=0, reset=1;
    always #5 clk=~clk;
    wire pass,fail,halted;
    wire [5:0] received,correct;
    edge_demo demo(.*);
    always @(posedge clk) if (!reset && demo.dut.cpu.fault && demo.dut.cpu.ir!==32'h00100073) $fatal(1,"unexpected trap");
    always @(posedge clk) if (!reset && demo.score_strobe) begin
        if (demo.gpio_out!==demo.expected[received]) $fatal(1,"score %d",received);
        $display("item=%0d scores=%h predicted=%0d label=%0d",received,demo.gpio_out,demo.label,demo.labels[received]);
    end
    initial begin
        $dumpfile("build/iris.vcd"); $dumpvars(0,demo);
        repeat(4) @(negedge clk);
        reset=0;
        wait(halted);
        @(negedge clk);
        if (pass!==1 || fail!==0) $fatal(1,"inference failed");
        $display("PASS scores=%0d/30 classifications=%0d/30",received,correct);
        $finish;
    end
    initial #50000 $fatal(1,"timeout");
endmodule
