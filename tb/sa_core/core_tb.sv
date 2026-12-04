//=============================================================================
// core_tb.sv -- self-checking test of sa_core (contract RA-CORE-01, VA-FN-*, VA-DT-05)
// Same testbench for src/ (IMPL=src) and rtl/ (IMPL=rtl). Runs both LOOPBACK_EN values.
//-----------------------------------------------------------------------------
// A burst (RA-AR-01, T = first cycle) has P tile passes of N cycles. The burst is split into
// matrix pairs at random. tile_first_i and tile_last_i are one-cycle strobes in the cycle of
// the first A row (T + N + p*N) of the first and the last pass of a pair.
// For a pair with passes p0 .. p1 and S = T + N + p1*N:
//   row_o[c] at cycle S + 2N + i = saturate_2DIN( sum over p, k of A_p[i][k] * B_p[k][c] )
//   row_valid_o is high in those N cycles. Every other cycle: row_o = 0, row_valid_o = 0.
// Unused cycles of a_din and b_din carry random garbage. Random async resets drop the data in
// flight. Directed bursts force positive and negative saturation. N = 2 has a hand-checked case.
//=============================================================================
module core_unit_tb #(
    parameter int unsigned DIN_WIDTH   = 8,
    parameter int unsigned N           = 4,
    parameter int unsigned M_MAX       = 128,
    parameter bit          LOOPBACK_EN = 1'b1,
    parameter int unsigned N_BURSTS    = 120,
    parameter int unsigned SEED        = 1
) (
    output logic        done,
    output int unsigned err_count
);

  localparam int unsigned OW   = 2 * DIN_WIDTH;
  localparam int unsigned PMAX = 5;
  localparam int MIN_V = -(1 << (DIN_WIDTH - 1));
  localparam int MAX_V = (1 << (DIN_WIDTH - 1)) - 1;
  localparam longint MAX_O = (64'sd1 << (OW - 1)) - 1;
  localparam longint MIN_O = -(64'sd1 << (OW - 1));

  logic                         clk;
  logic                         rst_n;
  logic                         in_valid, tile_first_i, tile_last_i;
  logic signed [DIN_WIDTH-1:0]  a_din [0:N-1];
  logic signed [DIN_WIDTH-1:0]  b_din [0:N-1];
  wire  signed [OW-1:0]         row_o [0:N-1];
  wire                          row_valid_o;

  sa_core #(.DIN_WIDTH(DIN_WIDTH), .N(N), .M_MAX(M_MAX), .LOOPBACK_EN(LOOPBACK_EN)) dut (
      .clk(clk), .rst_n(rst_n), .in_valid(in_valid), .tile_first_i(tile_first_i), .tile_last_i(tile_last_i),
      .a_din(a_din), .b_din(b_din), .row_o(row_o), .row_valid_o(row_valid_o));

  initial begin
    clk = 1'b0;
    forever #5 clk = ~clk;
  end

  bit                          iv_s  [int];
  bit                          tf_s  [int];
  bit                          tl_s  [int];
  logic signed [DIN_WIDTH-1:0] a_s   [int];     // key t*N + k
  logic signed [DIN_WIDTH-1:0] b_s   [int];     // key t*N + c
  logic signed [OW-1:0]        exp_r [int];     // key t*N + c
  bit                          exp_rv[int];
  logic signed [DIN_WIDTH-1:0] mA [PMAX][N][N];
  logic signed [DIN_WIDTH-1:0] mB [PMAX][N][N];
  bit                          pf [PMAX];
  bit                          pl [PMAX];

  int unsigned checks, results, sat_hi, sat_lo, pairs;
  int cyc, last_end, rst_cnt;
  bit chk_en;
  int unsigned bursts_left, resets;

  function automatic logic signed [DIN_WIDTH-1:0] rnd_din();
    logic [63:0] r;
    r = {$urandom, $urandom};
    case ($urandom_range(0, 9))
      0:       return MIN_V;
      1:       return MAX_V;
      2:       return '0;
      3:       return -1;
      default: return r[DIN_WIDTH-1:0];
    endcase
  endfunction

  task automatic place_burst(input int T, input int P);
    int p0;
    longint sum;
    for (int t = T; t < T + N + P * N; t++) iv_s[t] = 1'b1;
    for (int p = 0; p < P; p++) begin
      for (int k = 0; k < N; k++) for (int c = 0; c < N; c++) b_s[(T + p * N + (N - 1 - k) + c) * N + c] = mB[p][k][c];
      for (int i = 0; i < N; i++) for (int k = 0; k < N; k++) a_s[(T + N + p * N + i + k) * N + k] = mA[p][i][k];
      if (pf[p]) tf_s[T + N + p * N] = 1'b1;
      if (pl[p]) tl_s[T + N + p * N] = 1'b1;
    end
    p0 = 0;
    for (int p = 0; p < P; p++) begin
      if (pf[p]) p0 = p;
      if (pl[p]) begin
        pairs++;
        for (int i = 0; i < N; i++) begin
          exp_rv[T + N + p * N + 2 * N + i] = 1'b1;
          for (int c = 0; c < N; c++) begin
            sum = 0;
            for (int q = p0; q <= p; q++) for (int k = 0; k < N; k++) sum += longint'(mA[q][i][k]) * longint'(mB[q][k][c]);
            if (sum > MAX_O) begin sum = MAX_O; sat_hi++; end
            else if (sum < MIN_O) begin sum = MIN_O; sat_lo++; end
            exp_r[(T + N + p * N + 2 * N + i) * N + c] = OW'(sum);
          end
        end
      end
    end
    last_end = T + N + P * N;
  endtask

  task automatic fill_random(input int P);
    for (int p = 0; p < P; p++) begin
      pf[p] = (p == 0) ? 1'b1 : pl[p-1];
      pl[p] = (p == P - 1) ? 1'b1 : ($urandom_range(0, 2) != 0);
      for (int x = 0; x < N; x++) for (int y = 0; y < N; y++) begin
        mA[p][x][y] = rnd_din();
        mB[p][x][y] = rnd_din();
      end
    end
  endtask

  // Directed: one pair of P passes with constant matrices (forces saturation).
  task automatic fill_const(input int P, input int av, input int bv);
    for (int p = 0; p < P; p++) begin
      pf[p] = (p == 0);
      pl[p] = (p == P - 1);
      for (int x = 0; x < N; x++) for (int y = 0; y < N; y++) begin
        mA[p][x][y] = av;
        mB[p][x][y] = bv;
      end
    end
  endtask

  task automatic check_outputs();
    logic signed [OW-1:0] e;
    for (int c = 0; c < N; c++) begin
      e = exp_r.exists(cyc * N + c) ? exp_r[cyc * N + c] : '0;
      checks++;
      if (exp_r.exists(cyc * N + c)) results++;
      if (row_o[c] !== e) begin
        err_count++;
        if (err_count <= 10) $display("[%m] ERROR cycle=%0d row_o col=%0d got=%0d expected=%0d", cyc, c, row_o[c], e);
      end
    end
    checks++;
    if (row_valid_o !== (exp_rv.exists(cyc) ? 1'b1 : 1'b0)) begin
      err_count++;
      if (err_count <= 10) $display("[%m] ERROR cycle=%0d row_valid_o got=%0b", cyc, row_valid_o);
    end
  endtask

  task automatic drive_inputs();
    in_valid     = iv_s.exists(cyc);
    tile_first_i = tf_s.exists(cyc);
    tile_last_i  = tl_s.exists(cyc);
    for (int k = 0; k < N; k++) begin
      a_din[k] = a_s.exists(cyc * N + k) ? a_s[cyc * N + k] : rnd_din();
      b_din[k] = b_s.exists(cyc * N + k) ? b_s[cyc * N + k] : rnd_din();
    end
  endtask

  task automatic cycle(input bit do_reset, input int hold);
    if (chk_en) check_outputs();
    drive_inputs();
    if (do_reset) begin
      #($urandom_range(1, 8)) rst_n = 1'b0;
      iv_s.delete(); tf_s.delete(); tl_s.delete(); a_s.delete(); b_s.delete(); exp_r.delete(); exp_rv.delete();
      rst_cnt = hold;
      last_end = cyc + hold + 3;
      resets++;
    end
    @(negedge clk);
    cyc++;
    if (rst_cnt > 0) begin
      rst_cnt--;
      if (rst_cnt == 0) rst_n = 1'b1;
    end
  endtask

  int gap, P;
  initial begin
    done = 1'b0; err_count = 0; checks = 0; results = 0; sat_hi = 0; sat_lo = 0; pairs = 0; resets = 0;
    cyc = 0; rst_cnt = 0; chk_en = 1'b0; last_end = 0;
    rst_n = 1'b0; in_valid = 1'b0; tile_first_i = 1'b0; tile_last_i = 1'b0;
    for (int k = 0; k < N; k++) begin a_din[k] = '0; b_din[k] = '0; end
    void'($urandom(SEED));
    bursts_left = N_BURSTS;
    #1;
    repeat (3) @(negedge clk);
    chk_en = 1'b1;
    check_outputs();
    rst_n = 1'b1;
    repeat (2) @(negedge clk);

    // ---- T1: hand-computed N = 2 case. A = [[1,2],[3,4]], B = [[5,6],[7,8]]. C = [[19,22],[43,50]].
    if (N == 2) begin
      pf[0] = 1; pl[0] = 1;
      mA[0][0][0] = 1; mA[0][0][1] = 2; mA[0][1][0] = 3; mA[0][1][1] = 4;
      mB[0][0][0] = 5; mB[0][0][1] = 6; mB[0][1][0] = 7; mB[0][1][1] = 8;
      place_burst(cyc + 3, 1);
      begin
        int S;
        S = cyc + 3 + N;
        if (exp_r[(S + 2 * N + 0) * N + 0] !== 19 || exp_r[(S + 2 * N + 0) * N + 1] !== 22 ||
            exp_r[(S + 2 * N + 1) * N + 0] !== 43 || exp_r[(S + 2 * N + 1) * N + 1] !== 50) begin
          err_count++;
          $display("[%m] ERROR T1 model values differ from the hand values 19 22 43 50");
        end
      end
      while (cyc < last_end + 6 * N) cycle(1'b0, 0);
    end

    // ---- T2 (VA-DT-05): saturation, both limits. Two passes of MIN x MIN (high) and MIN x MAX (low).
    fill_const(2, MIN_V, MIN_V);
    place_burst(((last_end + 2) > (cyc + 1)) ? (last_end + 2) : (cyc + 1), 2);
    fill_const(2, MIN_V, MAX_V);
    place_burst(last_end + 2, 2);
    fill_const(1, MAX_V, MAX_V);          // no saturation: one pass of MAX x MAX stays small enough? checked by the model
    place_burst(last_end + 1, 1);
    while (cyc < last_end + 6 * N) cycle(1'b0, 0);
    if (sat_hi == 0 || sat_lo == 0) begin
      err_count++;
      $display("[%m] ERROR T2 saturation was not exercised (hi=%0d lo=%0d)", sat_hi, sat_lo);
    end

    // ---- T3: random bursts, several pairs inside a burst, gaps, random async resets.
    while (bursts_left > 0 || cyc < last_end + 6 * N) begin
      if (bursts_left > 0 && rst_cnt == 0 && cyc >= last_end - 1) begin
        P = $urandom_range(1, PMAX);
        case ($urandom_range(0, 4))
          0:       gap = 1;
          1:       gap = 2;
          2:       gap = N;
          3:       gap = 2 * N + 1;
          default: gap = $urandom_range(1, 3 * N);
        endcase
        fill_random(P);
        place_burst(((last_end + gap) > (cyc + 1)) ? (last_end + gap) : (cyc + 1), P);
        bursts_left--;
      end
      cycle(($urandom_range(0, 700) == 0) && rst_cnt == 0, $urandom_range(1, 3));
    end
    chk_en = 1'b0;
    @(negedge clk);
    done = 1'b1;
  end

endmodule

module core_tb;
  logic [9:0] d;
  int unsigned e [10];

  core_unit_tb #(.N(2), .LOOPBACK_EN(1'b1), .SEED(1))                          u0 (.done(d[0]), .err_count(e[0]));
  core_unit_tb #(.N(3), .LOOPBACK_EN(1'b1), .SEED(2))                          u1 (.done(d[1]), .err_count(e[1]));
  core_unit_tb #(.N(4), .LOOPBACK_EN(1'b1), .SEED(3))                          u2 (.done(d[2]), .err_count(e[2]));
  core_unit_tb #(.N(8), .LOOPBACK_EN(1'b1), .SEED(4), .N_BURSTS(80))           u3 (.done(d[3]), .err_count(e[3]));
  core_unit_tb #(.N(4), .DIN_WIDTH(4), .M_MAX(32), .LOOPBACK_EN(1'b1), .SEED(5)) u4 (.done(d[4]), .err_count(e[4]));
  core_unit_tb #(.N(2), .LOOPBACK_EN(1'b0), .SEED(6))                          u5 (.done(d[5]), .err_count(e[5]));
  core_unit_tb #(.N(3), .LOOPBACK_EN(1'b0), .SEED(7))                          u6 (.done(d[6]), .err_count(e[6]));
  core_unit_tb #(.N(4), .LOOPBACK_EN(1'b0), .SEED(8))                          u7 (.done(d[7]), .err_count(e[7]));
  core_unit_tb #(.N(8), .LOOPBACK_EN(1'b0), .SEED(9), .N_BURSTS(80))           u8 (.done(d[8]), .err_count(e[8]));
  core_unit_tb #(.N(4), .DIN_WIDTH(4), .M_MAX(32), .LOOPBACK_EN(1'b0), .SEED(10)) u9 (.done(d[9]), .err_count(e[9]));

  int unsigned total;
  initial begin
    wait (&d);
    #20;
    total = 0;
    for (int i = 0; i < 10; i++) total += e[i];
    $display("core_tb: errors LB1 N2=%0d N3=%0d N4=%0d N8=%0d N4w4=%0d | LB0 N2=%0d N3=%0d N4=%0d N8=%0d N4w4=%0d",
             e[0], e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8], e[9]);
    $display("core_tb: LB1 N4: %0d result words, %0d pairs, %0d resets, saturated hi=%0d lo=%0d",
             u2.results, u2.pairs, u2.resets, u2.sat_hi, u2.sat_lo);
    $display("core_tb: LB0 N4: %0d result words, %0d pairs, %0d resets, saturated hi=%0d lo=%0d",
             u7.results, u7.pairs, u7.resets, u7.sat_hi, u7.sat_lo);
    if (total == 0) $display("TB_RESULT: PASS");
    else            $display("TB_RESULT: FAIL");
    $finish;
  end
  initial begin
    #300_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end
endmodule
