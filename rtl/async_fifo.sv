//=============================================================================
// async_fifo.sv -- dual-clock FIFO, Gray-coded pointers, registered read  [SHELL]
//-----------------------------------------------------------------------------
// Shell: the ports are final, the behaviour is NOT written. The outputs are tied to
// 0 / "full and empty", so the testbench compiles and FAILS until you write the design.
//
// Spec           : doc/spec/sub_sys_rtl_design_requirements.md
//                  RD-FIFO-01..07, RD-FIFO-14, RD-FIFO-23, RD-FIFO-26, RD-AF-01 (PRD D28)
// Test           : make -C sim SIM=vcs TARGET=fifo IMPL=rtl   (tb/async_fifo/fifo_tb.sv)
// Used as        : the input FIFO (write sys_clk, read sr_clk) and the output FIFO
//                  (write sr_clk, read sys_clk) of sub_sys.
//
// Ports
//   wr_clk, wr_rst_n   write clock and its reset (active low, async assert, released
//                      synchronously to wr_clk by rst_sync)
//   wr_en_i, wr_data_i write. The word is stored if wr_en_i is high and wr_full_o is low.
//   wr_full_o          write domain. High: a write has no effect.
//   wr_free_o          write domain. Number of free words. Never more than the true value.
//   rd_clk, rd_rst_n   read clock and its reset (same rules)
//   rd_en_i            read. The oldest word is taken if rd_en_i is high and rd_empty_o is low.
//   rd_data_o          read data. The word is valid in the cycle AFTER the read (registered read).
//   rd_empty_o         read domain. High: a read has no effect.
//   rd_count_o         read domain. Number of stored words. Never more than the true value.
//
// Contract (RD-AF-01)
//   1. Words come out in the order they went in. None is lost or repeated.
//   2. The flags are never optimistic: wr_full_o low = there is space for one word.
//      rd_empty_o low = there is at least one word. They can be late by a few cycles.
//   3. wr_free_o <= true free words. rd_count_o <= true stored words. wr_free_o = 0 forces
//      wr_full_o high. rd_count_o = 0 forces rd_empty_o high.
//   4. After 8 cycles of each clock with no write and no read, everything is exact.
//   5. wr_rst_n low: wr_full_o = 0 and wr_free_o = DEPTH at once. rd_rst_n low: rd_empty_o = 1
//      and rd_count_o = 0 at once. After both are released the FIFO is empty.
//   6. Only the two Gray-coded pointers cross between the clocks, each through a 2-flop
//      synchroniser with nothing between the flops. full is made in the write domain,
//      empty in the read domain. Use binary pointers inside each domain.
//
// Parameters: WIDTH (data width), DEPTH (a power of two, 4 or more). Use $clog2(DEPTH)+1 bits
// for the pointers and the counts. The memory is not reset.
//=============================================================================
`default_nettype none

module async_fifo #(
    parameter int unsigned WIDTH = 64,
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

  // TODO: parameter checks, pointers, synchronisers, memory, flags, counts.

  // TODO: write the design here. Remove the tie-offs below when done.
  assign wr_full_o  = 1'b1;
  assign wr_free_o  = '0;
  assign rd_data_o  = '0;
  assign rd_empty_o = 1'b1;
  assign rd_count_o = '0;

endmodule

`default_nettype wire
