//=============================================================================
// data_align.sv -- input data alignment: tile buffer, A transpose, B reverse, skew
//-----------------------------------------------------------------------------
// Purpose        : Turns the stream of input words (word k = column k of A + row k of B)
//                  into the skewed streams that the array needs (RA-AR-01). The words
//                  of a matrix pair arrive one in each cycle, in tiles of N words. The
//                  last tile is zero-padded by the caller (sub_sys), so a pair has
//                  P x N words (RD-DAT-04).
// Spec           : doc/spec/sub_sys_rtl_design_requirements.md
//                  RD-ALN-01..04, RD-AL-01 (PRD D29)
// Clock / reset  : clk. rst_n active low, asynchronous assert. Reset clears all state.
// Inputs         : sv_i      word valid. High for each word of a burst, no gap inside.
//                  word_i    the word: A part in the low half (element i at
//                            [i*DIN_WIDTH +: DIN_WIDTH]), B part in the high half.
//                  lane_i    index of the word in its tile (word index modulo N).
//                  first_i   high on word 0 of a pair (lane 0 of its first tile).
//                  lastt_i   high on the first word of the last tile of a pair (lane 0).
// Outputs        : in_valid_o, a_dout[], b_dout[], tile_first_o, tile_last_o: the array
//                  inputs (RA-AR-01) and the strobes of sa_core.
// Timing         : U = cycle of the first word of a burst. T = U + N. For word w of
//                  the burst (tile p = w div N, lane k = w mod N):
//                    b_dout[c] at T + p*N + (N-1-k) + c  = B element c of word w
//                    a_dout[k] at T + N + p*N + i + k    = A element i of word w
//                    tile_first_o at T + N + p*N  if first_i was high on word p*N
//                    tile_last_o  at T + N + p*N  if lastt_i was high on word p*N
//                  in_valid_o is high from T to T + N + W - 1 (W = words in the burst).
//                  A burst has a multiple of N words (pairs are padded). Between two
//                  bursts sv_i is low for at least N + 1 cycles.
// Structure      : B: a window of the last N words, loaded in reverse order into a tile
//                  register when the tile is complete, then shifted out one word in each
//                  cycle, column c delayed by c cycles. A: the A part delayed 2N-1 cycles,
//                  then loaded into the shift register of its lane.
//=============================================================================
`default_nettype none

module data_align #(
    parameter int unsigned DIN_WIDTH = 8,
    parameter int unsigned N         = 4,
    parameter int unsigned BUS_WIDTH = 2 * DIN_WIDTH * N
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         sv_i,
    input  wire [BUS_WIDTH-1:0]         word_i,
    input  wire [$clog2(N)-1:0]         lane_i,
    input  wire                         first_i,
    input  wire                         lastt_i,
    output logic                        in_valid_o,
    output logic signed [DIN_WIDTH-1:0] a_dout [0:N-1],
    output logic signed [DIN_WIDTH-1:0] b_dout [0:N-1],
    output logic                        tile_first_o,
    output logic                        tile_last_o
);

  localparam int unsigned HW = N * DIN_WIDTH;     // width of the A part and of the B part
  localparam int unsigned LW = $clog2(N);
  localparam int unsigned DA = 2 * N - 1;         // delay stages of the A path

  // synthesis translate_off
  initial begin
    if (N < 2) begin
      $fatal(1, "data_align: N must be 2 or more (got %0d)", N);
    end
    if (BUS_WIDTH != 2 * DIN_WIDTH * N) begin
      $fatal(1, "data_align: BUS_WIDTH must be 2*DIN_WIDTH*N (got %0d)", BUS_WIDTH);
    end
  end
  // synthesis translate_on

  logic [HW-1:0] a_part_w;
  logic [HW-1:0] b_part_w;
  assign a_part_w = word_i[HW-1:0];
  assign b_part_w = word_i[2*HW-1:HW];

  // ---------------------------------------------------------------- valid window
  logic [2*N-1:0] sv_dl_q;      // sv_i delayed 1 .. 2N cycles
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      sv_dl_q <= '0;
    end else begin
      sv_dl_q <= {sv_dl_q[2*N-2:0], sv_i};
    end
  end
  // Delayed by N .. 2N cycles: from T, and N cycles longer than the words.
  assign in_valid_o = |sv_dl_q[2*N-1:N-1];

  // ---------------------------------------------------------------- B path
  logic [HW-1:0] bw_q [N];      // window of the last N B parts, newest in bw_q[0]
  logic [HW-1:0] bt_q [N];      // tile register, word N-1 of the tile first
  logic signed [DIN_WIDTH-1:0] b_lane_w [0:N-1];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int unsigned j = 0; j < N; j++) begin
        bw_q[j] <= '0;
        bt_q[j] <= '0;
      end
    end else begin
      if (sv_i) begin
        bw_q[0] <= b_part_w;
        for (int unsigned j = 1; j < N; j++) begin
          bw_q[j] <= bw_q[j-1];
        end
      end
      if (sv_i && (lane_i == LW'(N - 1))) begin
        // The tile is complete with this word: load it, newest word first.
        bt_q[0] <= b_part_w;
        for (int unsigned j = 1; j < N; j++) begin
          bt_q[j] <= bw_q[j-1];
        end
      end else begin
        for (int unsigned j = 0; j < N - 1; j++) begin
          bt_q[j] <= bt_q[j+1];
        end
        bt_q[N-1] <= '0;
      end
    end
  end

  for (genvar c = 0; c < N; c++) begin : g_b
    assign b_lane_w[c] = $signed(bt_q[0][c*DIN_WIDTH +: DIN_WIDTH]);
    if (c == 0) begin : g_c0
      assign b_dout[c] = b_lane_w[c];
    end else begin : g_cn
      logic signed [DIN_WIDTH-1:0] dly_q [c];     // column c is delayed by c cycles
      always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
          for (int unsigned k = 0; k < c; k++) begin
            dly_q[k] <= '0;
          end
        end else begin
          dly_q[0] <= b_lane_w[c];
          for (int unsigned k = 1; k < c; k++) begin
            dly_q[k] <= dly_q[k-1];
          end
        end
      end
      assign b_dout[c] = dly_q[c-1];
    end
  end

  // ---------------------------------------------------------------- A path
  logic [HW-1:0]  a_dl_q    [DA];   // A part delayed 1 .. DA cycles
  logic [LW-1:0]  lane_dl_q [DA];
  logic [DA-1:0]  sv_a_dl_q;
  logic [DA-1:0]  first_dl_q;
  logic [DA-1:0]  lastt_dl_q;
  logic signed [DIN_WIDTH-1:0] a_sh_q [N][N];   // [lane][element]

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      sv_a_dl_q    <= '0;
      first_dl_q   <= '0;
      lastt_dl_q   <= '0;
      tile_first_o <= 1'b0;
      tile_last_o  <= 1'b0;
      for (int unsigned s = 0; s < DA; s++) begin
        a_dl_q[s]    <= '0;
        lane_dl_q[s] <= '0;
      end
      for (int unsigned k = 0; k < N; k++) begin
        for (int unsigned i = 0; i < N; i++) begin
          a_sh_q[k][i] <= '0;
        end
      end
    end else begin
      a_dl_q[0]    <= a_part_w;
      lane_dl_q[0] <= lane_i;
      for (int unsigned s = 1; s < DA; s++) begin
        a_dl_q[s]    <= a_dl_q[s-1];
        lane_dl_q[s] <= lane_dl_q[s-1];
      end
      sv_a_dl_q  <= {sv_a_dl_q[DA-2:0], sv_i};
      first_dl_q <= {first_dl_q[DA-2:0], first_i & sv_i};
      lastt_dl_q <= {lastt_dl_q[DA-2:0], lastt_i & sv_i};
      tile_first_o <= first_dl_q[DA-1];
      tile_last_o  <= lastt_dl_q[DA-1];
      for (int unsigned k = 0; k < N; k++) begin
        if (sv_a_dl_q[DA-1] && (lane_dl_q[DA-1] == LW'(k))) begin
          for (int unsigned i = 0; i < N; i++) begin
            a_sh_q[k][i] <= $signed(a_dl_q[DA-1][i*DIN_WIDTH +: DIN_WIDTH]);
          end
        end else begin
          for (int unsigned i = 0; i < N - 1; i++) begin
            a_sh_q[k][i] <= a_sh_q[k][i+1];
          end
          a_sh_q[k][N-1] <= '0;
        end
      end
    end
  end

  for (genvar k = 0; k < N; k++) begin : g_a
    assign a_dout[k] = a_sh_q[k][0];
  end

endmodule

`default_nettype wire
