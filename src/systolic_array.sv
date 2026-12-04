//=============================================================================
// systolic_array.sv -- N x N weight-stationary systolic array (reference RTL)
//-----------------------------------------------------------------------------
// Purpose        : Multiplies one N x N tile of B (held in the PEs) by the rows
//                  of A that stream through it. Partial sums flow down. The
//                  array makes the tile boundary itself by counting the cycles
//                  of in_valid (PRD D19, D25).
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-IF-01, RA-FN-12, RA-CT-01..03, RA-AR-01 (cycle-accurate
//                  contract, checked by tb/systolic_array/sa_tb.sv)
// Clock / reset  : clk. rst_n is active low, asynchronous assert. The release
//                  must be synchronous to clk (done outside).
// Inputs         : a_din[r]  A element for PE row r, already skewed by r cycles.
//                  b_din[c]  B preload element for PE column c, already skewed by
//                            c cycles. The bottom row of a tile enters first.
//                  c_din[c]  partial sum added at the top of column c.
//                  in_valid  level. High from the first B preload row of a burst
//                            to the last A row of the burst. No gap inside.
// Outputs        : c_dout[c] exact result (ACC_WIDTH). Zero when not valid.
//                  out_valid high in the cycle of C[N-1][N-1] of each tile pass.
// Timing         : T = first cycle of a burst (in_valid rises). For tile pass p:
//                    B_p[k][c] on b_din[c]   at T + p*N + (N-1-k) + c
//                    A_p[i][k] on a_din[k]   at T + N + p*N + i + k
//                    c_din[c] for C[i][c]    at T + N + p*N + i + c
//                    c_dout[c] of C[i][c]    at T + 2N + p*N + i + c
//                    out_valid               at T + 4N - 2 + p*N
//                  First swap at T + N. First load strobe at T + N - 1.
// Latency        : 2N + c cycles from the first A row to C[0][c].
//
// Control (all registered, RA-CT-02):
//   phase_q   counts in_valid cycles modulo N, 0 when in_valid is low.
//   ld0_q     load strobe, at phase N-1 (made one cycle early). All rows get it
//             in the same cycle (every PE of a column captures its own B row at
//             the same time). It moves right one PE for each cycle.
//   swap0_q   swap strobe, at phase 0 after the first N cycles. Delayed by r
//             cycles for row r (A skew), then moves right one PE for each cycle.
//   The strobes are made one cycle early from the registers. This uses the
//   protocol rule that in_valid does not go low inside a burst.
//
// Review focus   : Reset (all control regs clear), Protocol (no gap rule),
//                  Width (ACC_WIDTH from M_MAX), generate loops for N x N.
//=============================================================================
`default_nettype none

module systolic_array #(
    parameter int unsigned DIN_WIDTH = 8,
    parameter int unsigned N         = 4,
    parameter int unsigned M_MAX     = 256,
    // ACC_WIDTH = 2*DIN_WIDTH + clog2(M_MAX) + 1 (RA-PE-02, PRD D15). Do not override.
    parameter int unsigned ACC_WIDTH = 2 * DIN_WIDTH + $unsigned($clog2(M_MAX)) + 1
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         in_valid,
    input  wire signed [DIN_WIDTH-1:0]  a_din  [0:N-1],
    input  wire signed [DIN_WIDTH-1:0]  b_din  [0:N-1],
    input  wire signed [ACC_WIDTH-1:0]  c_din  [0:N-1],
    output logic signed [ACC_WIDTH-1:0] c_dout [N-1:0],
    output logic                        out_valid
);

  // synthesis translate_off
  initial begin
    if (N < 2) begin
      $fatal(1, "systolic_array: N must be 2 or more (got %0d)", N);
    end
    if (M_MAX < 1) begin
      $fatal(1, "systolic_array: M_MAX must be 1 or more");
    end
  end
  // synthesis translate_on

  localparam int unsigned PW    = $clog2(N);
  localparam int unsigned VDEPTH = 2 * N - 1;   // depth of the valid pipelines
  localparam logic signed [ACC_WIDTH-1:0] ZERO_C = '0;

  // ---------------------------------------------------------------- control
  logic [PW-1:0]    phase_q;
  logic             loaded_q;
  logic             ld0_q;
  logic             swap0_q;
  logic [VDEPTH-1:0] av_pipe_q;    // A-row valid, delayed 1 .. 2N-1 cycles
  logic [VDEPTH-1:0] lr_pipe_q;    // last A row of a tile, delayed 1 .. 2N-1 cycles
  logic [N-1:1]     sw_dly_q;      // swap strobe delayed by r cycles (row r)
  logic             av0_w;
  logic             lr0_w;

  assign av0_w = in_valid & loaded_q;
  assign lr0_w = in_valid & loaded_q & (phase_q == PW'(N - 1));

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      phase_q   <= '0;
      loaded_q  <= 1'b0;
      ld0_q     <= 1'b0;
      swap0_q   <= 1'b0;
      av_pipe_q <= '0;
      lr_pipe_q <= '0;
      sw_dly_q  <= '0;
    end else begin
      if (in_valid) begin
        phase_q  <= (phase_q == PW'(N - 1)) ? '0 : phase_q + 1'b1;
        loaded_q <= loaded_q | (phase_q == PW'(N - 1));
      end else begin
        phase_q  <= '0;
        loaded_q <= 1'b0;
      end
      // Strobes are made one cycle early (see header).
      ld0_q     <= in_valid & (phase_q == PW'(N - 2));
      swap0_q   <= in_valid & (phase_q == PW'(N - 1));
      av_pipe_q <= {av_pipe_q[VDEPTH-2:0], av0_w};
      lr_pipe_q <= {lr_pipe_q[VDEPTH-2:0], lr0_w};
      sw_dly_q[1] <= swap0_q;
      for (int unsigned r = 2; r < N; r++) begin
        sw_dly_q[r] <= sw_dly_q[r-1];
      end
    end
  end

  // ---------------------------------------------------------------- PE mesh
  logic                        ld_w   [N][N];
  logic                        swap_w [N][N];
  logic signed [DIN_WIDTH-1:0] a_w    [N][N];
  logic signed [DIN_WIDTH-1:0] b_w    [N][N];
  logic signed [ACC_WIDTH-1:0] c_w    [N][N];

  for (genvar r = 0; r < N; r++) begin : g_row
    logic swap_row_w;   // swap strobe of PE (r,0): swap0 delayed by r cycles
    if (r == 0) begin : g_s0
      assign swap_row_w = swap0_q;
    end else begin : g_sr
      assign swap_row_w = sw_dly_q[r];
    end

    for (genvar c = 0; c < N; c++) begin : g_col
      logic                        ld_in_w;
      logic                        swap_in_w;
      logic signed [DIN_WIDTH-1:0] a_in_w;
      logic signed [DIN_WIDTH-1:0] b_in_w;
      logic signed [ACC_WIDTH-1:0] c_in_w;

      if (c == 0) begin : g_left
        assign ld_in_w   = ld0_q;
        assign swap_in_w = swap_row_w;
        assign a_in_w    = a_din[r];
      end else begin : g_mid
        assign ld_in_w   = ld_w[r][c-1];
        assign swap_in_w = swap_w[r][c-1];
        assign a_in_w    = a_w[r][c-1];
      end

      if (r == 0) begin : g_top
        assign b_in_w = b_din[c];
        assign c_in_w = c_din[c];
      end else begin : g_below
        assign b_in_w = b_w[r-1][c];
        assign c_in_w = c_w[r-1][c];
      end

      pe #(
          .DIN_WIDTH(DIN_WIDTH),
          .ACC_WIDTH(ACC_WIDTH)
      ) u_pe (
          .clk     (clk),
          .rst_n   (rst_n),
          .ld_i    (ld_in_w),
          .swap_i  (swap_in_w),
          .a_i     (a_in_w),
          .b_i     (b_in_w),
          .c_i     (c_in_w),
          .ld_q_o  (ld_w[r][c]),
          .swap_q_o(swap_w[r][c]),
          .a_q_o   (a_w[r][c]),
          .b_q_o   (b_w[r][c]),
          .c_q_o   (c_w[r][c])
      );
    end
  end

  // ---------------------------------------------------------------- outputs
  // Column c is valid N + c cycles after the A row enters row 0 (RA-FN-22).
  for (genvar c = 0; c < N; c++) begin : g_out
    assign c_dout[c] = av_pipe_q[N+c-1] ? c_w[N-1][c] : ZERO_C;
  end

  assign out_valid = lr_pipe_q[VDEPTH-1];

endmodule

`default_nettype wire
