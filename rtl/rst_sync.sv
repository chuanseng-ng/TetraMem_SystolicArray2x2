//=============================================================================
// rst_sync.sv -- reset synchroniser: asynchronous assert, synchronous release [SHELL]
//-----------------------------------------------------------------------------
// Shell: the ports are final, the behaviour is NOT written. The output is tied to 0, so the
// testbench compiles and FAILS until you write the design.
//
// Spec           : doc/spec/sub_sys_rtl_design_requirements.md
//                  RD-RST-01, RD-RS-01 (PRD D28)
// Test           : make -C sim SIM=vcs TARGET=rsync IMPL=rtl   (tb/rst_sync/rsync_tb.sv)
//
// Contract (RD-RS-01)
//   arst_n_i low  -> rst_n_o low at once. No clock is needed (the clock can be stopped).
//   arst_n_i high -> rst_n_o goes high at the STAGES-th rising edge of clk after arst_n_i
//                    went high, and not before.
// One instance for each clock domain makes the domain reset from the external rst_n.
//
// Parameter: STAGES (2 or more). Add an elaboration check for it.
//=============================================================================
`default_nettype none

module rst_sync #(
    parameter int unsigned STAGES = 2
) (
    input  wire  clk,
    input  wire  arst_n_i,
    output logic rst_n_o
);

  // TODO: write the design here. Remove the tie-off below when done.
  assign rst_n_o = 1'b0;

endmodule

`default_nettype wire
