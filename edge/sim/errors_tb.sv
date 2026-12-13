`timescale 1ns/1ps
// Issue an illegal feature request, a read-only APB write and an unmapped load.
// All must set sticky status, suppress peripheral effects and recover on reset.
module errors_tb;
    reg clk=0,reset=1;
    always #5 clk=~clk;
    wire [31:0] pc,gpio_out,gpio_oe;
    wire irq,halted,bus_error;
    wire score_strobe;
    wire [31:0] gpio_in=0;
    reg [31:0] insn;
    integer test;
    edge_soc dut(.*);
    always @* begin
        case(pc)
            0: insn=test==0 ? 32'h000300b7 : test==1 ? 32'h400000b7 : 32'h400030b7;
            4: insn=test==0 ? 32'h0000a223 : test==1 ? 32'h0000a423 : 32'h0000a103;
            default: insn=32'h00100073;
        endcase
    end
    initial begin
        for (test=0;test<3;test=test+1) begin
            repeat(3) @(negedge clk);
            if (bus_error!==0 || halted!==0) $fatal(1,"reset");
            reset=0;
            wait(halted);
            @(negedge clk);
            if (bus_error!==1 || dut.processing || dut.valid || gpio_out!==0)
                $fatal(1,"error case %d",test);
            reset=1;
        end
        $display("PASS Edge SoC three error paths and reset recovery");
        $finish;
    end
    initial #5000 $fatal(1,"timeout");
endmodule
