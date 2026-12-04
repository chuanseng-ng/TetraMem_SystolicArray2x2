//=============================================================================
// out_deskew.sv -- output de-skew: align the columns of the array output  [SHELL]
//-----------------------------------------------------------------------------
// Shell: the ports are final, the behaviour is NOT written. The output is tied to
// 0, so the testbench compiles and FAILS until you write the design.
//
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-DS-01 (RD-OUT-01, RD-OUT-02). PRD D27
// Test           : make -C sim SIM=vcs TARGET=ds IMPL=rtl   (tb/out_deskew/ds_tb.sv)
// Clock / reset  : clk. rst_n active low, asynchronous assert.
//
// Why: the array output is skewed. Column c of one row leaves c cycles after
// column 0. This block delays column c so that all N columns of one row are in the
// same cycle.
//
// Contract
//   row_o[c](t) = col_i[c](t - (N-1-c))
//   - Column N-1 is a wire (no delay). Column 0 has N-1 registers.
//   - Reset clears the delay registers at once (no clock edge): delayed columns give 0.
//   - Signed data, W bits. No saturation. No valid signal.
//
// Parameters: N (columns, 2 or more), W (data width, the array ACC_WIDTH).
//=============================================================================
`default_nettype none

module out_deskew #(
    parameter int unsigned N = 4,
    parameter int unsigned W = 24
) (
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire signed [W-1:0]         col_i [0:N-1],
    output logic signed [W-1:0]        row_o [0:N-1]
);

  // TODO: write the design here. Remove the tie-off below when done.
  for (genvar c = 0; c < N; c++) begin : g_tie
    assign row_o[c] = '0;
  end

endmodule

`default_nettype wire
