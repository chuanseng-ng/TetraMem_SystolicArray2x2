//=============================================================================
// sat_out.sv -- saturate N signed values from IN_W bits to OUT_W bits   [SHELL]
//-----------------------------------------------------------------------------
// Shell: the ports are final, the behaviour is NOT written. The output is tied to
// 0, so the testbench compiles and FAILS until you write the design.
//
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-SAT-01 (RA-FN-04, RD-OUT-07). PRD D26, D27
// Test           : make -C sim SIM=vcs TARGET=sat IMPL=rtl   (tb/sat_out/sat_tb.sv)
//
// Contract (combinational, no clock)
//   y_o[i] = MAX_OUT  if x_i[i] > MAX_OUT
//          = MIN_OUT  if x_i[i] < MIN_OUT
//          = x_i[i]   otherwise (low OUT_W bits)
//   with MAX_OUT = 2^(OUT_W-1) - 1 and MIN_OUT = -2^(OUT_W-1). No wrap.
//   IN_W must be greater than OUT_W.
//
// Parameters: N (elements), IN_W (input width), OUT_W (output width).
//=============================================================================
`default_nettype none

module sat_out #(
    parameter int unsigned N     = 4,
    parameter int unsigned IN_W  = 24,
    parameter int unsigned OUT_W = 16
) (
    input  wire signed [IN_W-1:0]   x_i [0:N-1],
    output logic signed [OUT_W-1:0] y_o [0:N-1]
);

  // TODO: write the design here. Remove the tie-off below when done.
  for (genvar i = 0; i < N; i++) begin : g_tie
    assign y_o[i] = '0;
  end

endmodule

`default_nettype wire
