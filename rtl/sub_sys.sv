//=============================================================================
// sub_sys.sv -- [SHELL] ports are final, behaviour is NOT written
//-----------------------------------------------------------------------------
// All outputs are tied to 0, so the testbench compiles and FAILS until you write the design.
// Spec : doc/spec/sub_sys_rtl_design_requirements.md, RD-IF-01 .. RD-QA-09 (PRD D29)
// Test : make -C sim SIM=vcs TARGET=sys IMPL=rtl   (tb/sub_sys/sys_tb.sv, whole sub-system)
//        All modules of etc/rtl_sys.f must exist. Use the reference in src/ for the others
//        by editing etc/rtl_sys.f while you work on one module.
// Contract: Top level: two rst_sync, M_minus_one 2-flop sync, input async_fifo, sa_controller, data_align, sa_core, output async_fifo. dout valid one sys_clk cycle after rd_fifo. Latency last word read to last row written: 4N+1 sr_clk cycles.
//           The full port description is in the header of src/sub_sys.sv.
//=============================================================================
`default_nettype none

module sub_sys #(
    parameter int unsigned DIN_WIDTH      = 8,
    parameter int unsigned N              = 4,
    parameter int unsigned BUS_WIDTH      = 2 * DIN_WIDTH * N,
    parameter int unsigned IN_FIFO_DEPTH  = 128,
    // MAX_INFLIGHT >= ceil((4N + 1) / N) + 1 = 6 (RD-LAT-04).
    parameter int unsigned MAX_INFLIGHT   = 8,
    parameter int unsigned OUT_FIFO_DEPTH = 1 << $clog2(N * MAX_INFLIGHT),
    parameter bit          LOOPBACK_EN    = 1'b1
) (
    input  wire                  rst_n,
    input  wire                  sys_clk,
    input  wire                  sr_clk,
    input  wire [7:0]            M_minus_one,
    input  wire [BUS_WIDTH-1:0]  din,
    input  wire                  wr_fifo,
    input  wire                  rd_fifo,
    output logic                 in_fifo_full,
    output logic [BUS_WIDTH-1:0] dout,
    output logic                 out_fifo_empty
);

  // TODO: write the design here. Remove the tie-offs below when done.
  assign in_fifo_full = '0;
  assign dout = '0;
  assign out_fifo_empty = '0;

endmodule

`default_nettype wire
