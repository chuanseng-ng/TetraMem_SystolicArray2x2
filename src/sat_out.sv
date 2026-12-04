//=============================================================================
// sat_out.sv -- saturate N signed values from IN_W bits to OUT_W bits
//-----------------------------------------------------------------------------
// Purpose        : The array sum is exact in IN_W (= ACC_WIDTH) bits. The user
//                  gets OUT_W (= 2 x DIN_WIDTH) bits. A value outside the signed
//                  range of OUT_W bits becomes the nearest limit. No wrap
//                  (RA-FN-04, RD-OUT-07, PRD D26).
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-SAT-01 (PRD D27)
// Contract       : combinational. y_o[i] = min(max(x_i[i], -2^(OUT_W-1)), 2^(OUT_W-1)-1).
//                  IN_W must be greater than OUT_W.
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

  // synthesis translate_off
  initial begin
    if (IN_W <= OUT_W) begin
      $fatal(1, "sat_out: IN_W must be greater than OUT_W (got %0d, %0d)", IN_W, OUT_W);
    end
  end
  // synthesis translate_on

  // Largest and smallest value of OUT_W bits, written in IN_W bits.
  localparam logic signed [IN_W-1:0] MAX_V = $signed({{(IN_W - OUT_W + 1){1'b0}}, {(OUT_W - 1){1'b1}}});
  localparam logic signed [IN_W-1:0] MIN_V = ~MAX_V;
  localparam logic signed [OUT_W-1:0] MAX_O = $signed({1'b0, {(OUT_W - 1){1'b1}}});
  localparam logic signed [OUT_W-1:0] MIN_O = $signed({1'b1, {(OUT_W - 1){1'b0}}});

  for (genvar i = 0; i < N; i++) begin : g_el
    always_comb begin
      if (x_i[i] > MAX_V) begin
        y_o[i] = MAX_O;
      end else if (x_i[i] < MIN_V) begin
        y_o[i] = MIN_O;
      end else begin
        y_o[i] = $signed(x_i[i][OUT_W-1:0]);
      end
    end
  end

endmodule

`default_nettype wire
