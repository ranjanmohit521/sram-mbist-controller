`timescale 1ns/1ps
// Simulation-only single-port SRAM with one injectable fault.
// Victim cell = (v_addr, v_bit), aggressor cell = (a_addr, a_bit).
module sram_fault_model #(parameter AW = 4, parameter DW = 8) (
    input  wire          clk, en, we,
    input  wire [AW-1:0] addr,
    input  wire [DW-1:0] wdata,
    output reg  [DW-1:0] rdata,
    input  wire [3:0]    ftype,
    input  wire          p0,      // aggressor transition/state, or stuck value
    input  wire          p1,      // value forced on the victim
    input  wire [AW-1:0] v_addr, a_addr,
    input  wire [31:0]   v_bit,  a_bit
);
    localparam F_NONE = 0, F_SA = 1, F_TF = 2, F_CFIN = 3, F_CFID = 4,
               F_CFST = 5, F_AF = 6, F_SOF = 7;

    reg [DW-1:0] mem [0:(1<<AW)-1];
    reg [DW-1:0] word;
    reg          olda, newa;

    // Address fault: v_addr is decoded as a_addr, so v_addr is never reached.
    wire [AW-1:0] ea = (ftype == F_AF && addr == v_addr) ? a_addr : addr;

    integer k;
    initial begin
        rdata = 0;
        for (k = 0; k < (1<<AW); k = k + 1) mem[k] = 0;
    end

    /* verilator lint_off BLKSEQ */
    always @(posedge clk) if (en) begin
        if (we) begin
            olda = mem[a_addr][a_bit];
            word = wdata;
            if (ea == v_addr) begin
                if (ftype == F_SA) word[v_bit] = p0;
                // p0 = 1: 0->1 transition fails, p0 = 0: 1->0 fails
                if (ftype == F_TF && mem[ea][v_bit] == !p0 && wdata[v_bit] == p0)
                    word[v_bit] = !p0;
                if (ftype == F_SOF) word[v_bit] = mem[ea][v_bit];
            end
            mem[ea] = word;
            newa = mem[a_addr][a_bit];
            if (olda != newa && newa == p0) begin
                if (ftype == F_CFIN) mem[v_addr][v_bit] = !mem[v_addr][v_bit];
                if (ftype == F_CFID) mem[v_addr][v_bit] = p1;
            end
            if (ftype == F_CFST && newa == p0) mem[v_addr][v_bit] = p1;
        end else begin
            word = mem[ea];
            if (ea == v_addr) begin
                if (ftype == F_SA)  word[v_bit] = p0;
                if (ftype == F_SOF) word[v_bit] = rdata[v_bit]; // sense amp holds
            end
            rdata <= word;
        end
    end
    /* verilator lint_on BLKSEQ */
endmodule
