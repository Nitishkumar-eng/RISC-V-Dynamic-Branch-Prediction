`timescale 1ns/1ps
// External combinational instruction ROM. All four IP blocks share one clock.
module edge_soc(
    input wire clk, reset,
    output wire [31:0] pc,
    input wire [31:0] insn, gpio_in,
    output wire [31:0] gpio_out, gpio_oe,
    output wire irq, halted,
    output wire score_strobe,
    output reg bus_error
);
    wire [31:0] addr, wdata, rdata;
    wire [3:0] mask;
    wire req, wr, ready;
    core #(.STALLABLE(1)) cpu(.clk(clk),.reset(reset),.pc(pc),.insn(insn),
        .addr(addr),.wdata(wdata),.rdata(rdata),.mem_req(req),.mem_write(wr),
        .request_mask(mask),.mem_ready(ready),.halted(halted));

    // Keep each AXI-Lite VALID asserted until its own handshake.
    wire apb=addr[31:16]==16'h4000;
    reg aw_sent, w_sent, ar_sent;
    wire awready, wready, arready, bv, rv;
    wire [1:0] bresp, rresp;
    wire [31:0] apb_data;
    wire write_apb=req && apb && wr;
    wire read_apb=req && apb && !wr;
    assign score_strobe=write_apb && bv && bresp==0 && addr==32'h40000000;
    soc_top peripherals(.clk(clk),.resetn(!reset),
        .awaddr(addr),.araddr(addr),.awprot(3'd0),.arprot(3'd0),
        .awvalid(write_apb && !aw_sent),.awready(awready),
        .wdata(wdata),.wstrb(mask),.wvalid(write_apb && !w_sent),.wready(wready),
        .arvalid(read_apb && !ar_sent),.arready(arready),
        .bvalid(bv),.bready(write_apb),.bresp(bresp),
        .rvalid(rv),.rready(read_apb),.rresp(rresp),.rdata(apb_data),
        .gpio_in(gpio_in),.gpio_out(gpio_out),.gpio_oe(gpio_oe),.irq(irq));
    always @(posedge clk) begin
        if (reset || ready) begin
            aw_sent<=0; w_sent<=0; ar_sent<=0;
        end else begin
            if (write_apb && awready) aw_sent<=1;
            if (write_apb && wready) w_sent<=1;
            if (read_apb && arready) ar_sent<=1;
        end
    end

    reg [31:0] ram[0:31];
    wire sram=addr[31:7]==25'h200;
    wire control=addr==32'h30000;
    wire feature=addr==32'h30004;
    wire result=addr==32'h30008;
    wire [4:0] index;
    wire dma_ready, done, error, cfg_valid, cfg_ready, in_ready, out_valid;
    wire [31:0] cfg_data, scores;
    reg busy, loaded, processing, valid;
    reg [31:0] saved;
    wire start=req && control && wr && mask==15 && wdata==1 &&
               !busy && !processing && dma_ready;
    wire launch=req && feature && wr && mask==15 && loaded && !busy && !processing;
    model_dma mover(.clk(clk),.rst_n(!reset),.start(start),.ready(dma_ready),
        .done(done),.error(error),.ram_index(index),.ram_word(ram[index]),
        .cfg_valid(cfg_valid),.cfg_ready(cfg_ready),.cfg_data(cfg_data));
    int8_network network(.clk(clk),.rst_n(!reset),.cfg_valid(cfg_valid),
        .cfg_ready(cfg_ready),.cfg_data(cfg_data),.in_valid(launch),
        .in_ready(in_ready),.features(wdata),.out_valid(out_valid),
        .out_ready(1'b1),.scores(scores));

    assign ready=apb ? (wr ? bv : rv) : launch ? in_ready : 1'b1;
    assign rdata=apb ? apb_data : sram ? ram[addr[6:2]] : result ? saved :
                 control ? {27'b0,bus_error,valid,processing,loaded,busy} : 0;
    wire access_ok=apb ? (wr ? bresp==0 : rresp==0) :
                   sram ? (!wr || !busy) : control ? (!wr || start) :
                   feature ? launch : result && !wr && valid;
    integer i;
    always @(posedge clk) begin
        if (reset) begin
            busy<=0; loaded<=0; processing<=0; valid<=0; saved<=0; bus_error<=0;
        end else begin
            if (req && ready && !access_ok) bus_error<=1;
            if (req && wr && sram && !busy)
                for (i=0;i<4;i=i+1)
                    if (mask[i]) ram[addr[6:2]][8*i+:8]<=wdata[8*i+:8];
            if (start) begin busy<=1; loaded<=0; valid<=0; end
            if (done) begin busy<=0; loaded<=1; end
            if (error) begin busy<=0; bus_error<=1; end
            if (launch && in_ready) begin processing<=1; valid<=0; end
            if (out_valid) begin saved<=scores; valid<=1; processing<=0; end
        end
    end
endmodule
