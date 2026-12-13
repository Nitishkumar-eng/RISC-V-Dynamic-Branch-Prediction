`timescale 1ns/1ps
// Portable self-test top. Supply a constrained clock and synchronized reset.
module edge_demo(input wire clk, reset, output wire pass, output reg fail,
                 output reg [5:0] received, correct, output wire halted);
    reg [31:0] rom[0:1023], expected[0:29], labels[0:29];
    initial begin
        $readmemh("build/iris.hex",rom);
        $readmemh("build/iris_scores.hex",expected);
        $readmemh("build/iris_labels.hex",labels);
    end
    wire [31:0] pc,gpio_out;
    wire bus_error,score_strobe;
    edge_soc dut(.clk(clk),.reset(reset),.insn(rom[pc[11:2]]),.pc(pc),
                 .gpio_in(32'd0),.gpio_out(gpio_out),.bus_error(bus_error),
                 .score_strobe(score_strobe),.halted(halted));
    wire signed [7:0] a=gpio_out[7:0], b=gpio_out[15:8], c=gpio_out[23:16];
    wire [1:0] label=(a>=b && a>=c) ? 0 : b>=c ? 1 : 2;
    assign pass=halted && !bus_error && !fail && received==30;
    always @(posedge clk) begin
        if(reset) begin received<=0; correct<=0; fail<=0; end
        else begin
            if(bus_error || (halted && received!=30)) fail<=1;
            if(score_strobe) begin
                if(received>=30 || gpio_out!=expected[received]) fail<=1;
                if(label==labels[received]) correct<=correct+1;
                received<=received+1;
            end
        end
    end
endmodule
