`timescale 1ns/1ps
// Places the BIST controller in front of a single-port SRAM.
// While the test runs it owns the memory port; otherwise the functional port
// passes straight through. The test is destructive: contents are lost.
module mbist_wrapper #(
    parameter AW = 4, parameter DW = 8, parameter NUM_BG = 4
) (
    input  wire          clk, rst_n,
    // functional port
    input  wire          f_en, f_we,
    input  wire [AW-1:0] f_addr,
    input  wire [DW-1:0] f_wdata,
    output wire [DW-1:0] f_rdata,
    // BIST control and status
    input  wire          bist_start,
    output wire          bist_busy, bist_done, bist_fail,
    output wire [AW-1:0] bist_fail_addr,
    output wire [DW-1:0] bist_fail_bits,
    output wire [2:0]    bist_fail_elem,
    // SRAM macro
    output wire          m_en, m_we,
    output wire [AW-1:0] m_addr,
    output wire [DW-1:0] m_wdata,
    input  wire [DW-1:0] m_rdata
);
    wire b_en, b_we;
    wire [AW-1:0] b_addr;
    wire [DW-1:0] b_wdata;

    mbist_ctrl #(.AW(AW), .DW(DW), .NUM_BG(NUM_BG)) u_ctrl (
        .clk(clk), .rst_n(rst_n), .start(bist_start),
        .busy(bist_busy), .done(bist_done), .fail(bist_fail),
        .fail_addr(bist_fail_addr), .fail_bits(bist_fail_bits),
        .fail_elem(bist_fail_elem),
        .mem_en(b_en), .mem_we(b_we), .mem_addr(b_addr),
        .mem_wdata(b_wdata), .mem_rdata(m_rdata));

    assign m_en    = bist_busy ? b_en    : f_en;
    assign m_we    = bist_busy ? b_we    : f_we;
    assign m_addr  = bist_busy ? b_addr  : f_addr;
    assign m_wdata = bist_busy ? b_wdata : f_wdata;
    assign f_rdata = m_rdata;
endmodule
