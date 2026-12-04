//=============================================================================
// out_acc.sv -- tile accumulator (used when LOOPBACK_EN = 0)
//-----------------------------------------------------------------------------
// Purpose        : Adds the result rows of the tile passes of one matrix pair.
//                  A pass has N rows, one row in each cycle (valid_i high for N
//                  cycles). Row i of every pass goes to accumulator row i.
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-ACC-01 (PRD D5, D27)
// Clock / reset  : clk. rst_n active low, asynchronous assert. Reset clears all.
// Contract       : At each rising edge with valid_i high:
//                    i   = number of valid_i cycles since valid_i went high,
//                          modulo N (0 when valid_i was low in the cycle before)
//                    s   = (first_i ? 0 : acc[i]) + row_i    (exact, per column)
//                    acc[i] = s
//                    if last_i: sum_o = s and valid_o = 1 in the NEXT cycle.
//                  Otherwise sum_o = 0 and valid_o = 0 in the next cycle.
//                  first_i and last_i are constant for the N rows of a pass.
//                  A burst of valid_i cycles is a multiple of N cycles.
// Latency        : 1 cycle.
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

  localparam int unsigned IW = (N > 1) ? $clog2(N) : 1;

  logic [IW-1:0]        idx_q;
  logic signed [W-1:0]  acc_q [N][N];     // [row i][column c]
  logic signed [W-1:0]  s_w   [N];

  for (genvar c = 0; c < N; c++) begin : g_sum
    assign s_w[c] = (first_i ? '0 : acc_q[idx_q][c]) + row_i[c];
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      idx_q   <= '0;
      valid_o <= 1'b0;
      for (int unsigned i = 0; i < N; i++) begin
        for (int unsigned c = 0; c < N; c++) begin
          acc_q[i][c] <= '0;
        end
      end
      for (int unsigned c = 0; c < N; c++) begin
        sum_o[c] <= '0;
      end
    end else begin
      valid_o <= valid_i & last_i;
      for (int unsigned c = 0; c < N; c++) begin
        sum_o[c] <= (valid_i & last_i) ? s_w[c] : '0;
      end
      if (valid_i) begin
        idx_q <= (idx_q == IW'(N - 1)) ? '0 : idx_q + 1'b1;
        for (int unsigned c = 0; c < N; c++) begin
          acc_q[idx_q][c] <= s_w[c];
        end
      end else begin
        idx_q <= '0;
      end
    end
  end

endmodule

`default_nettype wire
