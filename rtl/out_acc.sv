//=============================================================================
// out_acc.sv -- tile accumulator (used when LOOPBACK_EN = 0)           [SHELL]
//-----------------------------------------------------------------------------
// Shell: the ports are final, the behaviour is NOT written. The outputs are tied
// to 0, so the testbench compiles and FAILS until you write the design.
//
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-ACC-01 (PRD D5, D27)
// Test           : make -C sim SIM=vcs TARGET=acc IMPL=rtl   (tb/out_acc/acc_tb.sv)
// Clock / reset  : clk. rst_n active low, asynchronous assert. Reset clears all.
//
// Why: with LOOPBACK_EN = 0 the array gives each tile pass alone. This block adds the
// tile passes of one matrix pair. A pass has N rows, one row in each cycle.
//
// Contract. At each rising edge with valid_i high:
//   i      = number of valid_i cycles since valid_i went high, modulo N
//            (the count restarts at 0 when valid_i was low in the cycle before)
//   s[c]   = (first_i ? 0 : acc[i][c]) + row_i[c]        exact, signed, per column
//   acc[i] = s
//   if last_i: sum_o = s and valid_o = 1 in the NEXT cycle.
//   Otherwise (including valid_i low): sum_o = 0 and valid_o = 0 in the next cycle.
// first_i and last_i are constant for the N rows of a pass (the testbench drives random
// values when valid_i is low: ignore them then). A burst of valid_i cycles is a multiple
// of N cycles. Latency: 1 cycle. Storage: N x N accumulators of W bits.
//
// Parameters: N (rows and columns), W (data width, the array ACC_WIDTH).
//=============================================================================
`default_nettype none

module out_acc #(
    parameter int unsigned N = 4,
    parameter int unsigned W = 24
) (
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire signed [W-1:0]         row_i [0:N-1],
    input  wire                        valid_i,
    input  wire                        first_i,
    input  wire                        last_i,
    output logic signed [W-1:0]        sum_o [0:N-1],
    output logic                       valid_o
);

  // TODO: write the design here. Remove the tie-offs below when done.
  for (genvar c = 0; c < N; c++) begin : g_tie
    assign sum_o[c] = '0;
  end
  assign valid_o = 1'b0;

endmodule

`default_nettype wire
