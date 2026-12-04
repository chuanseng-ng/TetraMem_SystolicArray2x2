//=============================================================================
// out_deskew.sv -- output de-skew: align the columns of the array output
//-----------------------------------------------------------------------------
// Purpose        : The array output is skewed: column c of the same row leaves c
//                  cycles later than column 0. This block delays column c by
//                  N-1-c cycles, so all N columns of one row are in the same
//                  cycle (RD-OUT-01, RD-OUT-02).
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-DS-01 (PRD D27)
// Clock / reset  : clk. rst_n active low, asynchronous assert.
// Contract       : row_o[c](t) = col_i[c](t - (N-1-c)).
//                  Column N-1 is a wire (no delay). Column 0 has N-1 registers.
//                  Reset clears the delay registers (output 0) at once.
// Latency        : 0 to N-1 cycles (see contract).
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

  for (genvar c = 0; c < N; c++) begin : g_col
    localparam int unsigned D = N - 1 - c;
    if (D == 0) begin : g_wire
      assign row_o[c] = col_i[c];
    end else begin : g_dly
      logic signed [W-1:0] dly_q [D];
      always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
          for (int unsigned k = 0; k < D; k++) begin
            dly_q[k] <= '0;
          end
        end else begin
          dly_q[0] <= col_i[c];
          for (int unsigned k = 1; k < D; k++) begin
            dly_q[k] <= dly_q[k-1];
          end
        end
      end
      assign row_o[c] = dly_q[D-1];
    end
  end

endmodule

`default_nettype wire
