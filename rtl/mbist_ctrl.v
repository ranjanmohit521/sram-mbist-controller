`timescale 1ns/1ps
// March C- memory BIST controller.
//
//   M0 up/down (w0)   M1 up (r0,w1)     M2 up (r1,w0)
//   M3 down (r0,w1)   M4 down (r1,w0)   M5 up/down (r0)
//
// "0" is the current data background and "1" its complement. The sequence is
// repeated for NUM_BG backgrounds so that faults between bits of the same word
// are also exercised. One memory operation is issued every clock.
module mbist_ctrl #(
    parameter AW     = 4,   // address width, depth = 2**AW
    parameter DW     = 8,   // data width
    parameter NUM_BG = 4    // backgrounds; use log2(DW)+1 for full coverage
) (
    input  wire          clk,
    input  wire          rst_n,
    input  wire          start,      // pulse while not busy
    output wire          busy,
    output reg           done,       // high from end of test until next start
    output reg           fail,       // sticky
    // first failure, for diagnosis
    output reg  [AW-1:0] fail_addr,
    output reg  [DW-1:0] fail_bits,  // 1 = bit mismatched
    output reg  [2:0]    fail_elem,
    // memory port: synchronous read, data valid one clock after the request
    output wire          mem_en,
    output wire          mem_we,
    output wire [AW-1:0] mem_addr,
    output wire [DW-1:0] mem_wdata,
    input  wire [DW-1:0] mem_rdata
);
    localparam [1:0] S_IDLE = 2'd0, S_RUN = 2'd1, S_DRAIN = 2'd2;
    localparam [AW-1:0] ADDR_MAX = {AW{1'b1}};

    reg [1:0]    state;
    reg [2:0]    elem;
    reg          op;        // 0 = first operation of the element, 1 = second
    reg [AW-1:0] addr;
    reg [3:0]    bg;

    // ---- March element decode ------------------------------------------
    wire two_ops   = (elem >= 3'd1) && (elem <= 3'd4);
    wire is_read   = (elem == 3'd5) || (two_ops && !op);
    wire wr_inv    = (elem == 3'd1) || (elem == 3'd3);
    wire rd_inv    = (elem == 3'd2) || (elem == 3'd4);
    wire down      = (elem == 3'd3) || (elem == 3'd4);
    wire next_down = (elem == 3'd2) || (elem == 3'd3);

    wire last_op   = !two_ops || op;
    wire last_addr = down ? (addr == {AW{1'b0}}) : (addr == ADDR_MAX);
    wire last_elem = (elem == 3'd5);
    wire last_bg   = (bg == NUM_BG - 1);

    // ---- Data background: 0000.., 0101.., 0011.., 00001111.. ------------
    reg [DW-1:0] bg_data;
    integer i;
    always @* begin
        for (i = 0; i < DW; i = i + 1)
            bg_data[i] = (bg != 4'd0) && (((i >> (bg - 4'd1)) & 1) == 1);
    end

    assign busy      = (state != S_IDLE);
    assign mem_en    = (state == S_RUN);
    assign mem_we    = mem_en && !is_read;
    assign mem_addr  = addr;
    assign mem_wdata = wr_inv ? ~bg_data : bg_data;

    // ---- Sequencer ------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            elem  <= 3'd0;
            op    <= 1'b0;
            addr  <= {AW{1'b0}};
            bg    <= 4'd0;
            done  <= 1'b0;
        end else case (state)
            S_IDLE: if (start) begin
                state <= S_RUN;
                elem  <= 3'd0;
                op    <= 1'b0;
                addr  <= {AW{1'b0}};
                bg    <= 4'd0;
                done  <= 1'b0;
            end
            S_RUN: begin
                if (!last_op) begin
                    op <= 1'b1;
                end else begin
                    op <= 1'b0;
                    if (!last_addr) begin
                        addr <= down ? addr - 1'b1 : addr + 1'b1;
                    end else if (!last_elem) begin
                        elem <= elem + 1'b1;
                        addr <= next_down ? ADDR_MAX : {AW{1'b0}};
                    end else begin
                        elem <= 3'd0;
                        addr <= {AW{1'b0}};
                        if (last_bg) state <= S_DRAIN;
                        else         bg    <= bg + 1'b1;
                    end
                end
            end
            S_DRAIN: begin          // the final read is compared here
                state <= S_IDLE;
                done  <= 1'b1;
            end
            default: state <= S_IDLE;
        endcase
    end

    // ---- Comparator, one clock behind the read request ------------------
    reg          chk;
    reg [DW-1:0] chk_exp;
    reg [AW-1:0] chk_addr;
    reg [2:0]    chk_elem;
    wire [DW-1:0] diff = mem_rdata ^ chk_exp;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            chk       <= 1'b0;
            chk_exp   <= {DW{1'b0}};
            chk_addr  <= {AW{1'b0}};
            chk_elem  <= 3'd0;
            fail      <= 1'b0;
            fail_addr <= {AW{1'b0}};
            fail_bits <= {DW{1'b0}};
            fail_elem <= 3'd0;
        end else begin
            chk      <= mem_en && is_read;
            chk_exp  <= rd_inv ? ~bg_data : bg_data;
            chk_addr <= addr;
            chk_elem <= elem;
            if (state == S_IDLE && start) begin
                fail      <= 1'b0;
                fail_addr <= {AW{1'b0}};
                fail_bits <= {DW{1'b0}};
                fail_elem <= 3'd0;
            end else if (chk && (diff != {DW{1'b0}}) && !fail) begin
                fail      <= 1'b1;
                fail_addr <= chk_addr;
                fail_bits <= diff;
                fail_elem <= chk_elem;
            end
        end
    end
endmodule
