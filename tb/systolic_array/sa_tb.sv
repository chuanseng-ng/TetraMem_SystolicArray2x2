//=============================================================================
// sa_tb.sv -- self-checking test of the N x N array (VA-FN-*, VA-TM-*, VA-ST-*, VA-RS-*)
// Same testbench for both implementations: src/ (IMPL=src) and rtl/ (IMPL=rtl).
// Contract under test: RA-IF-01 and RA-AR-01 (PRD D25, D26). Only the ports are checked.
//-----------------------------------------------------------------------------
// T = first cycle of a burst (in_valid rises). Tile pass p, indexes i, k, c in 0 .. N-1:
//   B_p[k][c] on b_din[c]  at T + p*N + (N-1-k) + c
//   A_p[i][k] on a_din[k]  at T + N + p*N + i + k
//   X_p[i][c] on c_din[c]  at T + N + p*N + i + c
//   c_dout[c] = X_p[i][c] + sum_k A_p[i][k]*B_p[k][c]   at T + 2N + p*N + i + c
//   out_valid at T + 4N - 2 + p*N. In every other cycle: c_dout = 0 and out_valid = 0.
// in_valid is high for N + P*N cycles from T. At least one low cycle between bursts.
// All other cycles of a_din, b_din and c_din carry random garbage (the array must ignore it).
//
// Inputs are driven at the falling clock edge and the outputs are checked at the next
// falling edge. "Cycle t" is the time between rising edge t-1 and rising edge t.
// A reset can start at any time inside a cycle (asynchronous). The expected outputs of the
// bursts that were in flight are dropped. The outputs must be 0 until the next burst.
//
// Result line for the Makefile: "TB_RESULT: PASS" or "TB_RESULT: FAIL".
//=============================================================================
module sa_unit_tb #(
    parameter int unsigned DIN_WIDTH = 8,
    parameter int unsigned N         = 4,
    parameter int unsigned M_MAX     = 128,
    parameter int unsigned N_BURSTS  = 150,
    parameter int unsigned SEED      = 1
) (
    output logic        done,
    output int unsigned err_count
);

  localparam int unsigned ACC_WIDTH = 2 * DIN_WIDTH + $unsigned($clog2(M_MAX)) + 1;  // RA-PE-02
  localparam int unsigned PMAX      = 5;   // most tile passes in one burst
  localparam int MIN_V = -(1 << (DIN_WIDTH - 1));
  localparam int MAX_V = (1 << (DIN_WIDTH - 1)) - 1;

  logic                        clk;
  logic                        rst_n;
  logic                        in_valid;
  logic signed [DIN_WIDTH-1:0] a_din  [0:N-1];
  logic signed [DIN_WIDTH-1:0] b_din  [0:N-1];
  logic signed [ACC_WIDTH-1:0] c_din  [0:N-1];
  wire  signed [ACC_WIDTH-1:0] c_dout [N-1:0];
  wire                         out_valid;

  systolic_array #(
      .DIN_WIDTH(DIN_WIDTH),
      .N        (N),
      .M_MAX    (M_MAX)
  ) dut (
      .clk      (clk),
      .rst_n    (rst_n),
      .in_valid (in_valid),
      .a_din    (a_din),
      .b_din    (b_din),
      .c_din    (c_din),
      .c_dout   (c_dout),
      .out_valid(out_valid)
  );

  initial begin
    clk = 1'b0;
    forever #5 clk = ~clk;
  end

  // ---------------------------------------------------------------- schedules
  bit                          iv_s  [int];                     // in_valid high at cycle t
  logic signed [DIN_WIDTH-1:0] a_s   [int];                     // key t*N + k
  logic signed [DIN_WIDTH-1:0] b_s   [int];                     // key t*N + c
  logic signed [ACC_WIDTH-1:0] c_s   [int];                     // key t*N + c
  logic signed [ACC_WIDTH-1:0] exp_c [int];                     // key t*N + c
  bit                          exp_ov[int];                     // out_valid expected at cycle t

  logic signed [DIN_WIDTH-1:0] mA [PMAX][N][N];                 // A_p[i][k]
  logic signed [DIN_WIDTH-1:0] mB [PMAX][N][N];                 // B_p[k][c]
  logic signed [ACC_WIDTH-1:0] mX [PMAX][N][N];                 // X_p[i][c]

  int unsigned checks;
  int unsigned nonzero_checks;
  int unsigned ov_checks;
  int          cyc;
  int          last_end;     // first cycle after the last scheduled burst
  int          rst_cnt;
  bit          chk_en;
  int unsigned bursts_left;
  int unsigned resets;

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

  // X range +-2**(ACC_WIDTH-3): sums stay inside ACC_WIDTH.
  function automatic logic signed [ACC_WIDTH-1:0] rnd_x();
    logic [63:0] r;
    r = {$urandom, $urandom};
    if ($urandom_range(0, 2) == 0) return '0;
    return {{2{r[ACC_WIDTH-3]}}, r[ACC_WIDTH-3:0]};
  endfunction

  // Put P tile passes of mA, mB, mX in the schedules, starting at cycle T.
  task automatic place_burst(input int T, input int P);
    longint sum;
    for (int t = T; t < T + N + P * N; t++) begin
      iv_s[t] = 1'b1;
    end
    for (int p = 0; p < P; p++) begin
      for (int k = 0; k < N; k++) begin
        for (int c = 0; c < N; c++) begin
          b_s[(T + p * N + (N - 1 - k) + c) * N + c] = mB[p][k][c];
        end
      end
      for (int i = 0; i < N; i++) begin
        for (int k = 0; k < N; k++) begin
          a_s[(T + N + p * N + i + k) * N + k] = mA[p][i][k];
        end
        for (int c = 0; c < N; c++) begin
          c_s[(T + N + p * N + i + c) * N + c] = mX[p][i][c];
          sum = mX[p][i][c];
          for (int k = 0; k < N; k++) begin
            sum += longint'(mA[p][i][k]) * longint'(mB[p][k][c]);
          end
          exp_c[(T + 2 * N + p * N + i + c) * N + c] = ACC_WIDTH'(sum);
        end
      end
      exp_ov[T + 4 * N - 2 + p * N] = 1'b1;
    end
    last_end = T + N + P * N;
  endtask

  task automatic fill_random(input int P);
    for (int p = 0; p < P; p++) begin
      for (int x = 0; x < N; x++) begin
        for (int y = 0; y < N; y++) begin
          mA[p][x][y] = rnd_din();
          mB[p][x][y] = rnd_din();
          mX[p][x][y] = rnd_x();
        end
      end
    end
  endtask

  task automatic report(input string what, input int c, input longint got, input longint exp);
    err_count++;
    if (err_count <= 10) begin
      $display("[%m] ERROR cycle=%0d %s col=%0d got=%0d expected=%0d", cyc, what, c, got, exp);
    end
  endtask

  task automatic check_outputs();
    logic signed [ACC_WIDTH-1:0] e;
    for (int c = 0; c < N; c++) begin
      e = exp_c.exists(cyc * N + c) ? exp_c[cyc * N + c] : '0;
      checks++;
      if (exp_c.exists(cyc * N + c)) nonzero_checks++;
      if (c_dout[c] !== e) report("c_dout", c, c_dout[c], e);
    end
    checks++;
    if (exp_ov.exists(cyc)) ov_checks++;
    if (out_valid !== (exp_ov.exists(cyc) ? 1'b1 : 1'b0)) begin
      report("out_valid", 0, out_valid, exp_ov.exists(cyc) ? 1 : 0);
    end
  endtask

  task automatic drive_inputs();
    in_valid = iv_s.exists(cyc);
    for (int k = 0; k < N; k++) begin
      a_din[k] = a_s.exists(cyc * N + k) ? a_s[cyc * N + k] : rnd_din();
      b_din[k] = b_s.exists(cyc * N + k) ? b_s[cyc * N + k] : rnd_din();
      c_din[k] = c_s.exists(cyc * N + k) ? c_s[cyc * N + k] : rnd_x();
    end
  endtask

  task automatic flush_schedules();
    iv_s.delete();
    a_s.delete();
    b_s.delete();
    c_s.delete();
    exp_c.delete();
    exp_ov.delete();
  endtask

  // One clock cycle of the main loop. do_reset = start an asynchronous reset inside this cycle.
  task automatic cycle(input bit do_reset, input int hold);
    if (chk_en) check_outputs();
    drive_inputs();
    if (do_reset) begin
      #($urandom_range(1, 8)) rst_n = 1'b0;
      flush_schedules();
      rst_cnt  = hold;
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

  // ------------------------------------------------------------------ tests
  int gap;
  int P;

  initial begin
    done        = 1'b0;
    err_count   = 0;
    checks      = 0;
    nonzero_checks = 0;
    ov_checks   = 0;
    resets      = 0;
    cyc         = 0;
    rst_cnt     = 0;
    chk_en      = 1'b0;
    rst_n       = 1'b0;
    in_valid    = 1'b0;
    for (int k = 0; k < N; k++) begin
      a_din[k] = '0;
      b_din[k] = '0;
      c_din[k] = '0;
    end
    void'($urandom(SEED));
    bursts_left = N_BURSTS;
    last_end    = 0;

    // ---- T1 (VA-RS-01): reset state. Outputs are 0 in reset.
    #1;
    repeat (3) @(negedge clk);
    chk_en = 1'b1;
    check_outputs();
    rst_n = 1'b1;
    repeat (2) @(negedge clk);
    check_outputs();

    // ---- T2 (VA-FN-02, VA-TM-01): hand-computed N = 2 example (A = [[1,2],[3,4]], B = [[5,6],[7,8]]).
    //      C = [[19,22],[43,50]]. A second pass follows with no gap (Figure 6: out_valid at 6 and 8).
    if (N == 2) begin
      for (int p = 0; p < 2; p++) begin
        for (int x = 0; x < N; x++) begin
          for (int y = 0; y < N; y++) begin
            mX[p][x][y] = '0;
          end
        end
      end
      mA[0][0][0] = 1; mA[0][0][1] = 2; mA[0][1][0] = 3; mA[0][1][1] = 4;
      mB[0][0][0] = 5; mB[0][0][1] = 6; mB[0][1][0] = 7; mB[0][1][1] = 8;
      mA[1][0][0] = 1; mA[1][0][1] = 0; mA[1][1][0] = 0; mA[1][1][1] = 1;   // identity
      mB[1][0][0] = 2; mB[1][0][1] = 3; mB[1][1][0] = 4; mB[1][1][1] = 5;
      place_burst(cyc + 3, 2);
      // Check the expected values themselves against hand numbers (checks the testbench model).
      begin
        int T0;
        T0 = cyc + 3;
        if (exp_c[(T0 + 4 + 0 + 0) * N + 0] !== 19 || exp_c[(T0 + 4 + 0 + 1) * N + 1] !== 22 ||
            exp_c[(T0 + 4 + 1 + 0) * N + 0] !== 43 || exp_c[(T0 + 4 + 1 + 1) * N + 1] !== 50) begin
          err_count++;
          $display("[%m] ERROR T2 model values differ from the hand values 19 22 43 50");
        end
        if (!exp_ov.exists(T0 + 6) || !exp_ov.exists(T0 + 8)) begin
          err_count++;
          $display("[%m] ERROR T2 out_valid is not at cycles 6 and 8 (RA-TM-01)");
        end
      end
      while (cyc < last_end + 6 * N) cycle(1'b0, 0);
    end

    // ---- T3: random bursts with gaps (VA-FN-07, VA-ST-01..04, VA-DT-*), random async resets (VA-RS-*).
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
        // The burst must start in the future (T > cyc) and after the last burst plus the gap.
        place_burst(((last_end + gap) > (cyc + 1)) ? (last_end + gap) : (cyc + 1), P);
        bursts_left--;
      end
      cycle(($urandom_range(0, 600) == 0) && rst_cnt == 0, $urandom_range(1, 3));
    end

    chk_en = 1'b0;
    @(negedge clk);
    done = 1'b1;
  end

endmodule

module sa_tb;

  logic        d_2, d_3, d_4, d_8, d_4b;
  int unsigned e_2, e_3, e_4, e_8, e_4b;

  sa_unit_tb #(.DIN_WIDTH(8), .N(2), .SEED(1)) u_n2  (.done(d_2),  .err_count(e_2));
  sa_unit_tb #(.DIN_WIDTH(8), .N(3), .SEED(2)) u_n3  (.done(d_3),  .err_count(e_3));
  sa_unit_tb #(.DIN_WIDTH(8), .N(4), .SEED(3)) u_n4  (.done(d_4),  .err_count(e_4));
  sa_unit_tb #(.DIN_WIDTH(8), .N(8), .SEED(4), .N_BURSTS(100)) u_n8  (.done(d_8),  .err_count(e_8));
  sa_unit_tb #(.DIN_WIDTH(4), .N(4), .M_MAX(16), .SEED(5)) u_n4b (.done(d_4b), .err_count(e_4b));

  initial begin
    $dumpfile("sa_tb.vcd");
    $dumpvars(1, sa_tb);
    wait (d_2 && d_3 && d_4 && d_8 && d_4b);
    #20;
    $display("sa_tb: errors N2=%0d N3=%0d N4=%0d N8=%0d N4w4=%0d", e_2, e_3, e_4, e_8, e_4b);
    $display("sa_tb: checks N2=%0d N4=%0d N8=%0d, valid results N4=%0d, out_valid N4=%0d, resets N4=%0d",
             u_n2.checks, u_n4.checks, u_n8.checks, u_n4.nonzero_checks, u_n4.ov_checks, u_n4.resets);
    if (e_2 == 0 && e_3 == 0 && e_4 == 0 && e_8 == 0 && e_4b == 0) begin
      $display("TB_RESULT: PASS");
    end else begin
      $display("TB_RESULT: FAIL");
    end
    $finish;
  end

  initial begin
    #200_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end

endmodule
