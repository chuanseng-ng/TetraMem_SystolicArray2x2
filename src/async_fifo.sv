//=============================================================================
// async_fifo.sv -- dual-clock FIFO with Gray-coded pointers, registered read
//-----------------------------------------------------------------------------
// Purpose        : Move a stream of WIDTH-bit words from the write clock domain to
//                  the read clock domain with no data loss. Used for the input FIFO
//                  (write sys_clk, read sr_clk) and the output FIFO (write sr_clk,
//                  read sys_clk) of sub_sys. Adapted from golden_fifo_async.sv.
// Spec           : doc/spec/sub_sys_rtl_design_requirements.md
//                  RD-FIFO-01..07, RD-FIFO-14, RD-FIFO-23, RD-FIFO-26, RD-AF-01
//                  (PRD D28)
// Clocks / reset : wr_clk with wr_rst_n, rd_clk with rd_rst_n. Both resets are active
//                  low, asynchronous assert. Each must be released synchronously to
//                  its own clock (rst_sync). The two resets can release at different
//                  times (RD-RST-06). Do not drive traffic until both are released
//                  and a few cycles of both clocks have passed.
// Interface      : wr_en_i, wr_data_i   write. Stored if wr_en_i and not wr_full_o.
//                  wr_full_o            write domain. High: a write has no effect.
//                  wr_free_o            write domain. Free words (conservative).
//                  rd_en_i              read. Takes the oldest word if not rd_empty_o.
//                  rd_data_o            read data. Valid in the cycle AFTER a read.
//                  rd_empty_o           read domain. High: a read has no effect.
//                  rd_count_o           read domain. Stored words (conservative).
// CDC            : Only the two Gray-coded pointers cross, each through a 2-flop
//                  synchroniser with nothing between the flops. full is made in the
//                  write domain, empty in the read domain. The flags and counts are
//                  pessimistic by a few cycles and never optimistic (RD-FIFO-06).
//                  The memory is not reset. It is written in wr_clk and read in
//                  rd_clk; the pointers keep the two apart.
// Review focus   : CDC (Gray pointers, 2 flops, flags in the right domain), Reset
//                  (two domains), Parameter (DEPTH a power of two, 4 or more).
//=============================================================================
`default_nettype none

module async_fifo #(
    parameter int unsigned WIDTH = 64,
    // Power of two, 4 or more (RD-FIFO-02). The full test slices [ADDR_W-2:0].
    parameter int unsigned DEPTH = 128
) (
    // ---- write domain ----
    input  wire                      wr_clk,
    input  wire                      wr_rst_n,
    input  wire                      wr_en_i,
    input  wire  [WIDTH-1:0]         wr_data_i,
    output logic                     wr_full_o,
    output logic [$clog2(DEPTH):0]   wr_free_o,
    // ---- read domain ----
    input  wire                      rd_clk,
    input  wire                      rd_rst_n,
    input  wire                      rd_en_i,
    output logic [WIDTH-1:0]         rd_data_o,
    output logic                     rd_empty_o,
    output logic [$clog2(DEPTH):0]   rd_count_o
);

  localparam int unsigned ADDR_W = $clog2(DEPTH);

  // synthesis translate_off
  initial begin
    if (DEPTH < 4) begin
      $fatal(1, "async_fifo: DEPTH must be 4 or more (got %0d)", DEPTH);
    end
    if ((DEPTH & (DEPTH - 1)) != 0) begin
      $fatal(1, "async_fifo: DEPTH must be a power of two (got %0d)", DEPTH);
    end
  end
  // synthesis translate_on

  // The extra pointer bit separates full from empty.
  logic [ADDR_W:0] wr_bin_q, wr_gray_q, wr_bin_nxt, wr_gray_nxt;
  logic [ADDR_W:0] rd_bin_q, rd_gray_q, rd_bin_nxt, rd_gray_nxt;

  // Two synchroniser stages for each direction. Nothing between the flops.
  (* ASYNC_REG = "TRUE" *) logic [ADDR_W:0] rd_gray_sync1_q, rd_gray_sync_q;  // into wr_clk
  (* ASYNC_REG = "TRUE" *) logic [ADDR_W:0] wr_gray_sync1_q, wr_gray_sync_q;  // into rd_clk

  logic do_write_w;
  logic do_read_w;

  assign do_write_w = wr_en_i & ~wr_full_o;
  assign do_read_w  = rd_en_i & ~rd_empty_o;

  function automatic logic [ADDR_W:0] gray2bin(input logic [ADDR_W:0] g);
    logic [ADDR_W:0] b;
    b[ADDR_W] = g[ADDR_W];
    for (int i = ADDR_W - 1; i >= 0; i--) begin
      b[i] = b[i+1] ^ g[i];
    end
    return b;
  endfunction

  //==========================================================================
  // WRITE DOMAIN
  //==========================================================================
  assign wr_bin_nxt  = wr_bin_q + {{ADDR_W{1'b0}}, do_write_w};
  assign wr_gray_nxt = wr_bin_nxt ^ (wr_bin_nxt >> 1);

  always_ff @(posedge wr_clk or negedge wr_rst_n) begin
    if (!wr_rst_n) begin
      wr_bin_q        <= '0;
      wr_gray_q       <= '0;
      wr_full_o       <= 1'b0;
      rd_gray_sync1_q <= '0;
      rd_gray_sync_q  <= '0;
    end else begin
      wr_bin_q        <= wr_bin_nxt;
      wr_gray_q       <= wr_gray_nxt;
      // Full: the next write pointer reaches the read pointer after one extra wrap.
      // In Gray code: the top two bits are inverted, the others are equal.
      wr_full_o       <= (wr_gray_nxt == {~rd_gray_sync_q[ADDR_W:ADDR_W-1], rd_gray_sync_q[ADDR_W-2:0]});
      rd_gray_sync1_q <= rd_gray_q;
      rd_gray_sync_q  <= rd_gray_sync1_q;
    end
  end

  // Free words, from the write pointer and the (stale) read pointer: never more than the true value.
  assign wr_free_o = (ADDR_W + 1)'(DEPTH) - (wr_bin_q - gray2bin(rd_gray_sync_q));

  //==========================================================================
  // READ DOMAIN
  //==========================================================================
  assign rd_bin_nxt  = rd_bin_q + {{ADDR_W{1'b0}}, do_read_w};
  assign rd_gray_nxt = rd_bin_nxt ^ (rd_bin_nxt >> 1);

  logic [WIDTH-1:0] mem [DEPTH];

  always_ff @(posedge rd_clk or negedge rd_rst_n) begin
    if (!rd_rst_n) begin
      rd_bin_q        <= '0;
      rd_gray_q       <= '0;
      rd_empty_o      <= 1'b1;
      wr_gray_sync1_q <= '0;
      wr_gray_sync_q  <= '0;
      rd_data_o       <= '0;
    end else begin
      rd_bin_q        <= rd_bin_nxt;
      rd_gray_q       <= rd_gray_nxt;
      // Empty: the next read pointer equals the (stale) write pointer.
      rd_empty_o      <= (rd_gray_nxt == wr_gray_sync_q);
      wr_gray_sync1_q <= wr_gray_q;
      wr_gray_sync_q  <= wr_gray_sync1_q;
      // Registered read (RD-FIFO-26): the oldest word, one cycle after the read.
      if (do_read_w) begin
        rd_data_o <= mem[rd_bin_q[ADDR_W-1:0]];
      end
    end
  end

  // Stored words, from the (stale) write pointer and the read pointer: never more than the true value.
  assign rd_count_o = gray2bin(wr_gray_sync_q) - rd_bin_q;

  //==========================================================================
  // MEMORY -- not reset. The pointers stop a read of an unwritten word.
  //==========================================================================
  always_ff @(posedge wr_clk) begin
    if (do_write_w) begin
      mem[wr_bin_q[ADDR_W-1:0]] <= wr_data_i;
    end
  end

endmodule

`default_nettype wire
