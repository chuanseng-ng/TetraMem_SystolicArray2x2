//=============================================================================
// acc_tb.sv -- self-checking test of out_acc (contract RA-ACC-01)
// Same testbench for src/ (IMPL=src) and rtl/ (IMPL=rtl).
//-----------------------------------------------------------------------------
// Bursts of tile passes (N rows each, one row in each cycle, valid_i high). A burst holds
// 1 to 5 passes, split into pairs at random. first_i is high for all rows of the first pass
// of a pair, last_i for all rows of the last pass. The expected output of a pair is the sum
// over its passes, row by row, one cycle after the last-pass row. In every other cycle
// sum_o and valid_o are 0. Garbage is driven on all inputs when valid_i is low. At least one
// low cycle between bursts. Random async resets drop the data in flight.
//=============================================================================
module acc_unit_tb #(
    parameter int unsigned N         = 4,
    parameter int unsigned W         = 24,
    parameter int unsigned N_BURSTS  = 150,
    parameter int unsigned SEED      = 1
) (
    output logic        done,
    output int unsigned err_count
);

  localparam int unsigned PMAX = 5;
  localparam logic signed [W-1:0] BIG = (1 << (W - 5)) - 1;   // 5 passes of BIG stay inside W bits

  logic                 clk;
  logic                 rst_n;
  logic signed [W-1:0]  row_i [0:N-1];
  logic                 valid_i, first_i, last_i;
  wire  signed [W-1:0]  sum_o [0:N-1];
  wire                  valid_o;

  out_acc #(.N(N), .W(W)) dut (.clk(clk), .rst_n(rst_n), .row_i(row_i), .valid_i(valid_i),
                               .first_i(first_i), .last_i(last_i), .sum_o(sum_o), .valid_o(valid_o));

  initial begin
    clk = 1'b0;
    forever #5 clk = ~clk;
  end

  bit                  v_s   [int];
  bit                  f_s   [int];
  bit                  l_s   [int];
  logic signed [W-1:0] rows_s [int];     // key t*N + c
  logic signed [W-1:0] exp_sum [int];    // key t*N + c
  bit                  exp_v [int];
  logic signed [W-1:0] mR [PMAX][N][N];
  bit                  pf [PMAX];
  bit                  pl [PMAX];

  int unsigned checks, results;
  int cyc, last_end, rst_cnt;
  bit chk_en;
  int unsigned bursts_left;

  function automatic logic signed [W-1:0] rnd_w();
    logic [63:0] r;
    r = {$urandom, $urandom};
    case ($urandom_range(0, 7))
      0:       return '0;
      1:       return BIG;
      2:       return -BIG;
      default: return {{4{r[W-5]}}, r[W-5:0]};
    endcase
  endfunction

  task automatic place_burst(input int T, input int P);
    int p0;
    logic signed [W-1:0] sm;
    for (int p = 0; p < P; p++) begin
      for (int i = 0; i < N; i++) begin
        v_s[T + p * N + i] = 1'b1;
        f_s[T + p * N + i] = pf[p];
        l_s[T + p * N + i] = pl[p];
        for (int c = 0; c < N; c++) rows_s[(T + p * N + i) * N + c] = mR[p][i][c];
      end
    end
    p0 = 0;
    for (int p = 0; p < P; p++) begin
      if (pf[p]) p0 = p;
      if (pl[p]) begin
        for (int i = 0; i < N; i++) begin
          exp_v[T + p * N + i + 1] = 1'b1;
          for (int c = 0; c < N; c++) begin
            sm = '0;
            for (int q = p0; q <= p; q++) sm += mR[q][i][c];
            exp_sum[(T + p * N + i + 1) * N + c] = sm;
          end
        end
      end
    end
    last_end = T + P * N;
  endtask

  task automatic fill_random(input int P);
    for (int p = 0; p < P; p++) begin
      pf[p] = (p == 0) ? 1'b1 : pl[p-1];
      pl[p] = (p == P - 1) ? 1'b1 : ($urandom_range(0, 1) == 1);
      for (int i = 0; i < N; i++) for (int c = 0; c < N; c++) mR[p][i][c] = rnd_w();
    end
  endtask

  task automatic check_outputs();
    logic signed [W-1:0] e;
    for (int c = 0; c < N; c++) begin
      e = exp_sum.exists(cyc * N + c) ? exp_sum[cyc * N + c] : '0;
      checks++;
      if (exp_sum.exists(cyc * N + c)) results++;
      if (sum_o[c] !== e) begin
        err_count++;
        if (err_count <= 10) $display("[%m] ERROR cycle=%0d sum_o col=%0d got=%0d expected=%0d", cyc, c, sum_o[c], e);
      end
    end
    checks++;
    if (valid_o !== (exp_v.exists(cyc) ? 1'b1 : 1'b0)) begin
      err_count++;
      if (err_count <= 10) $display("[%m] ERROR cycle=%0d valid_o got=%0b", cyc, valid_o);
    end
  endtask

  task automatic drive_inputs();
    valid_i = v_s.exists(cyc);
    first_i = valid_i ? f_s[cyc] : ($urandom_range(0, 1) == 1);
    last_i  = valid_i ? l_s[cyc] : ($urandom_range(0, 1) == 1);
    for (int c = 0; c < N; c++) row_i[c] = rows_s.exists(cyc * N + c) ? rows_s[cyc * N + c] : rnd_w();
  endtask

  task automatic cycle(input bit do_reset, input int hold);
    if (chk_en) check_outputs();
    drive_inputs();
    if (do_reset) begin
      #($urandom_range(1, 8)) rst_n = 1'b0;
      v_s.delete(); f_s.delete(); l_s.delete(); rows_s.delete(); exp_sum.delete(); exp_v.delete();
      rst_cnt = hold;
      last_end = cyc + hold + 3;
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
    done = 1'b0; err_count = 0; checks = 0; results = 0; cyc = 0; rst_cnt = 0; chk_en = 1'b0;
    rst_n = 1'b0; valid_i = 1'b0; first_i = 1'b0; last_i = 1'b0; last_end = 0;
    for (int c = 0; c < N; c++) row_i[c] = '0;
    void'($urandom(SEED));
    bursts_left = N_BURSTS;
    #1;
    repeat (3) @(negedge clk);
    chk_en = 1'b1;
    check_outputs();
    rst_n = 1'b1;
    repeat (2) @(negedge clk);
    while (bursts_left > 0 || cyc < last_end + 4 * N) begin
      if (bursts_left > 0 && rst_cnt == 0 && cyc >= last_end - 1) begin
        P = $urandom_range(1, PMAX);
        case ($urandom_range(0, 3))
          0:       gap = 1;
          1:       gap = 2;
          2:       gap = N;
          default: gap = $urandom_range(1, 3 * N);
        endcase
        fill_random(P);
        place_burst(((last_end + gap) > (cyc + 1)) ? (last_end + gap) : (cyc + 1), P);
        bursts_left--;
      end
      cycle(($urandom_range(0, 500) == 0) && rst_cnt == 0, $urandom_range(1, 3));
    end
    chk_en = 1'b0;
    @(negedge clk);
    done = 1'b1;
  end

endmodule

module acc_tb;
  logic d_2, d_3, d_4, d_8;
  int unsigned e_2, e_3, e_4, e_8;
  acc_unit_tb #(.N(2), .W(16), .SEED(1)) u2 (.done(d_2), .err_count(e_2));
  acc_unit_tb #(.N(3), .W(24), .SEED(2)) u3 (.done(d_3), .err_count(e_3));
  acc_unit_tb #(.N(4), .W(24), .SEED(3)) u4 (.done(d_4), .err_count(e_4));
  acc_unit_tb #(.N(8), .W(24), .SEED(4), .N_BURSTS(100)) u8 (.done(d_8), .err_count(e_8));
  initial begin
    wait (d_2 && d_3 && d_4 && d_8);
    #20;
    $display("acc_tb: errors N2=%0d N3=%0d N4=%0d N8=%0d, N4 checks=%0d, N4 result words=%0d",
             e_2, e_3, e_4, e_8, u4.checks, u4.results);
    if (e_2 == 0 && e_3 == 0 && e_4 == 0 && e_8 == 0 && u4.results > 500) $display("TB_RESULT: PASS");
    else                                                                   $display("TB_RESULT: FAIL");
    $finish;
  end
  initial begin
    #100_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end
endmodule
