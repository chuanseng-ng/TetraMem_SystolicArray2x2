//=============================================================================
// sa_core.sv -- tiled matrix core: array + loop-back mux + de-skew + sum + saturate
//-----------------------------------------------------------------------------
// Purpose        : Makes one N x N result C = A x B for any M. The array works on
//                  one tile pass at a time (RA-FN-13). This core adds the tile
//                  passes of one matrix pair, either by loop-back through c_din
//                  (LOOPBACK_EN = 1) or by out_acc (LOOPBACK_EN = 0), then
//                  de-skews the rows and saturates them to 2 x DIN_WIDTH.
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-CORE-01 (PRD D5, D26, D27)
// Clock / reset  : clk. rst_n active low, asynchronous assert.
// Inputs         : in_valid, a_din[], b_din[] as the array (RA-AR-01). The array
//                  c_din is made inside (zero or loop-back).
//                  tile_first_i  one-cycle strobe in the cycle of the first A row
//                                (PE(0,0)) of the FIRST tile pass of a pair.
//                  tile_last_i   same, for the LAST tile pass of a pair. A pair
//                                with one pass has both strobes in the same cycle.
// Outputs        : row_o[c], row_valid_o. One row of C in each cycle for N cycles.
// Timing         : S = cycle of the first A row of the LAST tile pass of a pair
//                  (T + N + p*N). Row i of C is on row_o at cycle S + 2N + i,
//                  with row_valid_o high. In every other cycle row_o = 0 and
//                  row_valid_o = 0. LOOPBACK_EN gives the same output.
// Data           : C[i][c] = saturate(sum over the tile passes of the pair of
//                  sum over k of A_t[i][k] * B_t[k][c]).
//
// Control: the tile strobes become N-cycle windows. Loop-back: c_din of column c
// is zero during the first pass (window delayed by c), else the array output of
// the same cycle (RA-FN-33: no delay buffer). The windows are delayed by 2N - 1
// cycles to meet the de-skewed rows.
//=============================================================================
`default_nettype none

module sa_core #(
    parameter int unsigned DIN_WIDTH   = 8,
    parameter int unsigned N           = 4,
    parameter int unsigned M_MAX       = 256,
    parameter bit          LOOPBACK_EN = 1'b1,
    parameter int unsigned ACC_WIDTH   = 2 * DIN_WIDTH + $unsigned($clog2(M_MAX)) + 1
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         in_valid,
    input  wire                         tile_first_i,
    input  wire                         tile_last_i,
    input  wire signed [DIN_WIDTH-1:0]  a_din [0:N-1],
    input  wire signed [DIN_WIDTH-1:0]  b_din [0:N-1],
    output logic signed [2*DIN_WIDTH-1:0] row_o [0:N-1],
    output logic                        row_valid_o
);

  localparam int unsigned DL = 2 * N - 1;
  localparam int unsigned OW = 2 * DIN_WIDTH;
  localparam logic signed [ACC_WIDTH-1:0] ZERO_A = '0;
  localparam logic signed [OW-1:0]        ZERO_O = '0;

  // ---------------------------------------------------------------- tag windows
  logic [N-2:0] fs_q;        // tile_first_i, delayed 1 .. N-1 cycles
  logic [N-2:0] ls_q;        // tile_last_i, delayed 1 .. N-1 cycles
  logic         act_q;       // pair is active (after its first cycle)
  logic         win_first_w; // N cycles from the first strobe
  logic         win_last_w;  // N cycles from the last strobe
  logic         act_w;       // from the first strobe to N-1 cycles after the last strobe
  logic [N-2:0] wf_d_q;      // win_first_w delayed 1 .. N-1 cycles (loop-back mux)
  logic [DL-1:0] first_dl_q; // window tags delayed 1 .. 2N-1 cycles
  logic [DL-1:0] last_dl_q;
  logic [DL-1:0] act_dl_q;

  assign win_first_w = tile_first_i | (|fs_q);
  assign win_last_w  = tile_last_i | (|ls_q);
  assign act_w       = tile_first_i | act_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      fs_q       <= '0;
      ls_q       <= '0;
      act_q      <= 1'b0;
      wf_d_q     <= '0;
      first_dl_q <= '0;
      last_dl_q  <= '0;
      act_dl_q   <= '0;
    end else begin
      fs_q[0] <= tile_first_i;
      ls_q[0] <= tile_last_i;
      wf_d_q[0] <= win_first_w;
      for (int unsigned k = 1; k < N - 1; k++) begin
        fs_q[k]   <= fs_q[k-1];
        ls_q[k]   <= ls_q[k-1];
        wf_d_q[k] <= wf_d_q[k-1];
      end
      act_q      <= tile_first_i | (act_q & ~ls_q[N-2]);
      first_dl_q <= {first_dl_q[DL-2:0], win_first_w};
      last_dl_q  <= {last_dl_q[DL-2:0], win_last_w};
      act_dl_q   <= {act_dl_q[DL-2:0], act_w};
    end
  end

  // ---------------------------------------------------------------- array + loop-back
  logic signed [ACC_WIDTH-1:0] c_din_w  [0:N-1];
  logic signed [ACC_WIDTH-1:0] c_dout_w [N-1:0];
  logic signed [ACC_WIDTH-1:0] c_dout_a [0:N-1];   // same data, ascending index
  logic signed [ACC_WIDTH-1:0] row_x_w  [0:N-1];   // de-skewed, exact

  for (genvar c = 0; c < N; c++) begin : g_lb
    logic first_sel_w;   // column c is in the first pass of a pair
    if (c == 0) begin : g_c0
      assign first_sel_w = win_first_w;
    end else begin : g_cn
      assign first_sel_w = wf_d_q[c-1];
    end
    if (LOOPBACK_EN) begin : g_on
      assign c_din_w[c] = first_sel_w ? ZERO_A : c_dout_w[c];
    end else begin : g_off
      assign c_din_w[c] = ZERO_A;
    end
    assign c_dout_a[c] = c_dout_w[c];
  end

  systolic_array #(
      .DIN_WIDTH(DIN_WIDTH),
      .N        (N),
      .M_MAX    (M_MAX)
  ) u_array (
      .clk      (clk),
      .rst_n    (rst_n),
      .in_valid (in_valid),
      .a_din    (a_din),
      .b_din    (b_din),
      .c_din    (c_din_w),
      .c_dout   (c_dout_w),
      .out_valid()
  );

  out_deskew #(
      .N(N),
      .W(ACC_WIDTH)
  ) u_deskew (
      .clk  (clk),
      .rst_n(rst_n),
      .col_i(c_dout_a),
      .row_o(row_x_w)
  );

  // ---------------------------------------------------------------- final rows
  logic signed [ACC_WIDTH-1:0] fin_w [0:N-1];   // exact final row, one cycle after the de-skew
  logic                        fin_valid_w;
  logic signed [OW-1:0]        sat_w [0:N-1];

  if (LOOPBACK_EN) begin : g_fin_lb
    // The array output of the last pass is already the exact sum.
    logic signed [ACC_WIDTH-1:0] row_q [0:N-1];
    logic                        last_q;
    always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
        last_q <= 1'b0;
        for (int unsigned c = 0; c < N; c++) begin
          row_q[c] <= '0;
        end
      end else begin
        last_q <= last_dl_q[DL-1];
        for (int unsigned c = 0; c < N; c++) begin
          row_q[c] <= row_x_w[c];
        end
      end
    end
    for (genvar c = 0; c < N; c++) begin : g_o
      assign fin_w[c] = row_q[c];
    end
    assign fin_valid_w = last_q;
  end else begin : g_fin_acc
    out_acc #(
        .N(N),
        .W(ACC_WIDTH)
    ) u_acc (
        .clk    (clk),
        .rst_n  (rst_n),
        .row_i  (row_x_w),
        .valid_i(act_dl_q[DL-1]),
        .first_i(first_dl_q[DL-1]),
        .last_i (last_dl_q[DL-1]),
        .sum_o  (fin_w),
        .valid_o(fin_valid_w)
    );
  end

  sat_out #(
      .N    (N),
      .IN_W (ACC_WIDTH),
      .OUT_W(OW)
  ) u_sat (
      .x_i(fin_w),
      .y_o(sat_w)
  );

  assign row_valid_o = fin_valid_w;
  for (genvar c = 0; c < N; c++) begin : g_row
    assign row_o[c] = fin_valid_w ? sat_w[c] : ZERO_O;
  end

endmodule

`default_nettype wire
