//=============================================================================
// sys_tb.sv -- self-checking end-to-end test of sub_sys (VR-01 .. VR-21)
// Same testbench for src/ (IMPL=src) and rtl/ (IMPL=rtl). Only the ports are used.
//-----------------------------------------------------------------------------
// Model: pairs of matrices A (N x M) and B (M x N), M from 1 to a limit. Word k of a pair =
// { B row k (upper half), A column k (lower half) }, element 0 at the LSB (REQ-DAT-01..03).
// Expected output: N words per pair, row i of C = saturate_2DIN(A x B), element c at
// [c*2*DIN_WIDTH +: 2*DIN_WIDTH] (REQ-DAT-10..12). The words come in the order of the pairs.
// Checks:
//   - every word read equals the expected word, in the cycle after rd_fifo (REQ-RD-01), no X;
//   - no word is lost, repeated or invented (end of test: all expected words read, nothing more);
//   - writes while in_fifo_full is high and reads while out_fifo_empty is high have no effect
//     (the traffic attempts both);
//   - after reset: out_fifo_empty = 1 and in_fifo_full = 0; random asynchronous resets (also in
//     the middle of a pair), released asynchronously; the next pair is correct;
//   - M_minus_one follows Rule A (REQ-M-06/07): it changes only after all outputs of the
//     previous pair were read, and it is held for 4 sr_clk cycles before the next write;
//   - throughput (VR-21): a stream of pairs with the same M, fast writer, fast reader: one pair
//     every ceil(M/N) x N sr_clk cycles (checked when sys_clk is not slower than sr_clk);
//   - data modes: random, all-minimum, minimum x maximum (saturation both ways), zero, small,
//     M = 1, M < N, M = N, M not a multiple of N, M = M_MAX.
// Hand-checked case (N = 2, DIN_WIDTH = 8): A = [[1,2],[3,4]], B = [[5,6],[7,8]], C = [[19,22],[43,50]].
//=============================================================================
module sys_unit_tb #(
    parameter int unsigned DIN_WIDTH     = 8,
    parameter int unsigned N             = 4,
    parameter int unsigned IN_FIFO_DEPTH = 128,
    parameter int unsigned MAX_INFLIGHT  = 8,
    parameter bit          LOOPBACK_EN   = 1'b1,
    parameter int          SYS_HALF      = 5,
    parameter int          SR_HALF       = 5,
    parameter int          SYS_OFF       = 0,
    parameter int          SR_OFF        = 0,
    parameter int unsigned N_PAIRS       = 80,
    parameter int unsigned SEED          = 1
) (
    output logic        done,
    output int unsigned err_count
);

  localparam int unsigned BUS_WIDTH = 2 * DIN_WIDTH * N;
  localparam int unsigned OW        = 2 * DIN_WIDTH;
  localparam int unsigned M_MAX     = (IN_FIFO_DEPTH < 256) ? IN_FIFO_DEPTH : 256;
  localparam int MIN_V = -(1 << (DIN_WIDTH - 1));
  localparam int MAX_V = (1 << (DIN_WIDTH - 1)) - 1;
  localparam longint MAX_O = (64'sd1 << (OW - 1)) - 1;
  localparam longint MIN_O = -(64'sd1 << (OW - 1));

  logic                 rst_n, sys_clk, sr_clk;
  logic [7:0]           M_minus_one;
  logic [BUS_WIDTH-1:0] din;
  logic                 wr_fifo, rd_fifo;
  wire                  in_fifo_full, out_fifo_empty;
  wire  [BUS_WIDTH-1:0] dout;

  sub_sys #(.DIN_WIDTH(DIN_WIDTH), .N(N), .IN_FIFO_DEPTH(IN_FIFO_DEPTH), .MAX_INFLIGHT(MAX_INFLIGHT),
            .LOOPBACK_EN(LOOPBACK_EN)) dut (
      .rst_n(rst_n), .sys_clk(sys_clk), .sr_clk(sr_clk), .M_minus_one(M_minus_one), .din(din),
      .wr_fifo(wr_fifo), .rd_fifo(rd_fifo), .in_fifo_full(in_fifo_full), .dout(dout),
      .out_fifo_empty(out_fifo_empty));

  initial begin sys_clk = 1'b0; #SYS_OFF; forever #SYS_HALF sys_clk = ~sys_clk; end
  initial begin sr_clk  = 1'b0; #SR_OFF;  forever #SR_HALF  sr_clk  = ~sr_clk;  end

  // ---------------------------------------------------------------- model
  logic [BUS_WIDTH-1:0] exp_q [$];     // expected output words, in order
  logic [BUS_WIDTH-1:0] pend_word;
  bit                   pend_v;
  bit                   wr_acc;        // the last write was accepted (set at the rising edge)
  int unsigned          words_in, words_out, w_while_full, r_while_empty, pairs_done, resets, sat_hi, sat_lo, checks;
  int unsigned          unexpected;
  bit                   chk_en, in_reset;
  int                   pw, pr;
  time                  rst_ev;

  task automatic fail(input string what);
    err_count++;
    if (err_count <= 10) $display("[%m] ERROR t=%0t %s", $time, what);
  endtask

  // Monitors at the rising edges: they follow the real events.
  always @(posedge sys_clk) begin
    wr_acc = 1'b0;
    if (wr_fifo && !in_fifo_full && !in_reset) begin
      wr_acc = 1'b1;
      words_in++;
    end
    if (wr_fifo && in_fifo_full) w_while_full++;
  end

  always @(posedge sys_clk) begin
    pend_v = 1'b0;
    if (rd_fifo && !out_fifo_empty && !in_reset && chk_en) begin
      if (exp_q.size() == 0) begin
        unexpected++;
        fail("a word was read but none is expected");
      end else begin
        pend_word = exp_q.pop_front();
        pend_v    = 1'b1;
        words_out++;
        rd_times.push_back($time);
      end
    end
    if (rd_fifo && out_fifo_empty) r_while_empty++;
  end

  time rd_times [$];

  always @(negedge sys_clk) begin
    if (chk_en) begin
      checks++;
      if (^{in_fifo_full, out_fifo_empty} === 1'bx) fail("X on in_fifo_full or out_fifo_empty");
      if (in_reset && $time != rst_ev) begin
        if (in_fifo_full !== 1'b0 || out_fifo_empty !== 1'b1) fail("flags not clear in reset");
      end
      if (pend_v) begin
        if (^dout === 1'bx)       fail("X on dout");
        else if (dout !== pend_word) fail($sformatf("dout %0h, expected %0h", dout, pend_word));
      end
    end
  end

  // ---------------------------------------------------------------- pair generation
  logic signed [DIN_WIDTH-1:0] mA [][];     // [i][k]
  logic signed [DIN_WIDTH-1:0] mB [][];     // [k][c]
  int                          pair_m;

  function automatic logic signed [DIN_WIDTH-1:0] rnd_el(input int mode);
    logic [63:0] r;
    r = {$urandom, $urandom};
    case (mode)
      1:       return MIN_V;
      3:       return '0;
      4:       return $signed(DIN_WIDTH'($urandom_range(0, 6))) - 3;
      default: begin
        case ($urandom_range(0, 9))
          0:       return MIN_V;
          1:       return MAX_V;
          2:       return '0;
          3:       return -1;
          default: return r[DIN_WIDTH-1:0];
        endcase
      end
    endcase
  endfunction

  // Build one pair. mode 0 random, 1 MIN x MIN, 2 MIN x MAX, 3 zero, 4 small.
  task automatic make_pair(input int m, input int mode, output logic [BUS_WIDTH-1:0] words [$]);
    longint sum;
    logic [BUS_WIDTH-1:0] w;
    mA = new[N];
    for (int i = 0; i < N; i++) mA[i] = new[m];
    mB = new[m];
    for (int k = 0; k < m; k++) mB[k] = new[N];
    for (int i = 0; i < N; i++) for (int k = 0; k < m; k++) mA[i][k] = (mode == 2) ? MIN_V : rnd_el(mode);
    for (int k = 0; k < m; k++) for (int c = 0; c < N; c++) mB[k][c] = (mode == 2) ? MAX_V : rnd_el(mode);
    words.delete();
    for (int k = 0; k < m; k++) begin
      w = '0;
      for (int i = 0; i < N; i++) w[i * DIN_WIDTH +: DIN_WIDTH] = mA[i][k];
      for (int c = 0; c < N; c++) w[N * DIN_WIDTH + c * DIN_WIDTH +: DIN_WIDTH] = mB[k][c];
      words.push_back(w);
    end
  endtask

  task automatic expect_pair(input int m);
    longint sum;
    logic [BUS_WIDTH-1:0] w;
    for (int i = 0; i < N; i++) begin
      w = '0;
      for (int c = 0; c < N; c++) begin
        sum = 0;
        for (int k = 0; k < m; k++) sum += longint'(mA[i][k]) * longint'(mB[k][c]);
        if (sum > MAX_O) begin sum = MAX_O; sat_hi++; end
        else if (sum < MIN_O) begin sum = MIN_O; sat_lo++; end
        w[c * OW +: OW] = OW'(sum);
      end
      exp_q.push_back(w);
    end
  endtask

  // ---------------------------------------------------------------- traffic
  always @(negedge sys_clk) begin
    rd_fifo <= (!in_reset) && ($urandom_range(0, 99) < pr);
  end

  task automatic wait_outputs_read();
    // all expected words read (Rule A: change M only after the output of the previous pair)
    while (exp_q.size() != 0 || pend_v) @(negedge sys_clk);
    repeat (2) @(negedge sys_clk);
  endtask

  task automatic do_reset();
    int hold_sys, hold_sr;
    in_reset = 1'b1;
    wr_fifo  = 1'b0;
    #($urandom_range(1, 9));
    rst_n  = 1'b0;
    rst_ev = $time;
    exp_q.delete();
    pend_v = 1'b0;
    resets++;
    hold_sys = $urandom_range(1, 4);
    #(2 * ((SYS_HALF > SR_HALF) ? SYS_HALF : SR_HALF) * hold_sys + $urandom_range(1, 6));
    rst_n = 1'b1;           // released asynchronously
    repeat (8) @(negedge sys_clk);
    repeat (8) @(negedge sr_clk);
    // VR-01
    if (out_fifo_empty !== 1'b1 || in_fifo_full !== 1'b0) fail("after reset: out_fifo_empty must be 1 and in_fifo_full 0");
    in_reset = 1'b0;
  endtask

  bit rst_pending;

  time wr_end_t;

  // Write all words of one pair. Returns 1 if a reset aborted the pair.
  // The pair ends at a negedge: the next pair can start in the same time step (no idle cycle).
  task automatic write_pair(input logic [BUS_WIDTH-1:0] words [$], output bit aborted);
    int widx;
    aborted = 1'b0;
    widx = 0;
    if ($time != wr_end_t) @(negedge sys_clk);
    while (widx < words.size()) begin
      if ($urandom_range(0, 99) < pw) begin
        wr_fifo <= 1'b1;
        din     <= words[widx];
      end else begin
        wr_fifo <= 1'b0;
        din     <= {$urandom, $urandom};     // garbage while not writing
      end
      @(negedge sys_clk);
      if (wr_acc) begin widx++; wr_acc = 1'b0; end
      if (rst_pending && $urandom_range(0, 3) == 0) begin
        rst_pending = 1'b0;
        wr_fifo = 1'b0;
        do_reset();
        aborted = 1'b1;
        return;
      end
    end
    wr_fifo <= 1'b0;
    din     <= {$urandom, $urandom};
    wr_end_t = $time;
  endtask

  // One pair, M in the range, with the Rule A protocol for M_minus_one.
  int last_m;
  task automatic send_pair(input int m, input int mode);
    logic [BUS_WIDTH-1:0] words [$];
    bit aborted;
    if (m != last_m) begin
      wait_outputs_read();
      @(negedge sys_clk);
      M_minus_one = 8'(m - 1);
      repeat (4) @(negedge sr_clk);
      last_m = m;
    end
    make_pair(m, mode, words);
    expect_pair(m);
    write_pair(words, aborted);
    if (aborted) begin
      last_m = -1;
    end else begin
      pairs_done++;
    end
  endtask

  function automatic int rnd_m(input int lim);
    case ($urandom_range(0, 9))
      0:       return 1;
      1:       return (N > 1) ? N - 1 : 1;
      2:       return N;
      3:       return N + 1;
      4:       return 2 * N;
      5:       return 2 * N + 1;
      default: return $urandom_range(1, lim);
    endcase
  endfunction

  // ---------------------------------------------------------------- test sequence
  int unsigned  tp_k;
  time          tp_t0, tp_t1;
  int           tp_m, tp_p, tp_pairs;
  int           lim;

  initial begin
    done = 1'b0; err_count = 0; checks = 0; words_in = 0; words_out = 0; w_while_full = 0; r_while_empty = 0;
    pairs_done = 0; resets = 0; sat_hi = 0; sat_lo = 0; unexpected = 0; chk_en = 1'b0; in_reset = 1'b1;
    pw = 0; pr = 0; wr_end_t = 64'hFFFF_FFFF; wr_acc = 1'b0; pend_v = 1'b0; rst_pending = 1'b0; last_m = -1; rst_ev = 0;
    rst_n = 1'b0; M_minus_one = 8'd0; din = '0; wr_fifo = 1'b0; rd_fifo = 1'b0;
    void'($urandom(SEED));
    lim = (3 * N + 5 < M_MAX) ? 3 * N + 5 : M_MAX;
    #(3 * SYS_HALF + 7);
    chk_en = 1'b1;
    rst_n = 1'b1;
    repeat (8) @(negedge sys_clk);
    repeat (8) @(negedge sr_clk);
    in_reset = 1'b0;
    // VR-01
    if (out_fifo_empty !== 1'b1 || in_fifo_full !== 1'b0) fail("VR-01: out_fifo_empty must be 1 and in_fifo_full 0 after reset");

    // ---- T1 (VR-20): hand-checked N = 2 case
    if (N == 2 && DIN_WIDTH == 8) begin
      logic [BUS_WIDTH-1:0] hw [$];
      logic [BUS_WIDTH-1:0] ew [$];
      hw.push_back({8'd6, 8'd5, 8'd3, 8'd1});         // B row 0 = [5,6], A column 0 = [1,3]
      hw.push_back({8'd8, 8'd7, 8'd4, 8'd2});         // B row 1 = [7,8], A column 1 = [2,4]
      ew.push_back({16'd22, 16'd19});                 // row 0 of C
      ew.push_back({16'd50, 16'd43});                 // row 1 of C
      pw = 100; pr = 100;
      @(negedge sys_clk);
      M_minus_one = 8'd1;
      repeat (4) @(negedge sr_clk);
      last_m = 2;
      foreach (ew[i]) exp_q.push_back(ew[i]);
      begin
        bit ab;
        write_pair(hw, ab);
      end
      pairs_done++;
      wait_outputs_read();
    end

    // ---- T2: directed M values and saturation, fast traffic
    pw = 100; pr = 100;
    send_pair(1, 0);
    send_pair(1, 0);
    send_pair((N > 1) ? N - 1 : 1, 0);
    send_pair(N, 0);
    send_pair(N + 1, 0);
    send_pair(2 * N, 1);              // saturate high
    send_pair(2 * N, 2);              // saturate low
    send_pair(2 * N + 1, 3);          // zero
    send_pair(2 * N + 1, 4);
    send_pair(M_MAX, 0);              // M = M_MAX (no deadlock)
    send_pair(M_MAX, 1);
    wait_outputs_read();

    // ---- T3 (VR-21): throughput, same M back to back, fast writer and reader
    if (SYS_HALF <= SR_HALF) begin
      pw = 100; pr = 100;
      tp_m = 4 * N;
      tp_pairs = 24;
      rd_times.delete();
      for (int q = 0; q < tp_pairs; q++) send_pair(tp_m, 4);
      wait_outputs_read();
      // time of the first word of pair q: rd_times[q*N]; steady state from pair 6 to pair 20
      tp_t0 = rd_times[6 * N];
      tp_t1 = rd_times[20 * N];
      tp_p  = ((tp_m + N - 1) / N) * N;           // sr_clk cycles for one pair
      begin
        longint cyc;
        cyc = (tp_t1 - tp_t0) / (2 * SR_HALF);
        checks++;
        if (cyc < 14 * tp_p - 4 || cyc > 14 * tp_p + 4) begin
          fail($sformatf("VR-21: 14 pairs took %0d sr_clk cycles, expected %0d (+-4)", cyc, 14 * tp_p));
        end
      end
    end

    // ---- T4: random pairs, traffic mixes (slow writer, slow reader, balanced), M changes, resets
    for (int q = 0; q < N_PAIRS; q++) begin
      case (q % 5)
        0: begin pw = 100; pr = 100; end
        1: begin pw = 30;  pr = 100; end        // slow writer (VR-10)
        2: begin pw = 100; pr = 15;  end        // slow reader (VR-09)
        3: begin pw = 60;  pr = 60;  end
        default: begin pw = 100; pr = 100; end
      endcase
      if ($urandom_range(0, 24) == 0) rst_pending = 1'b1;
      send_pair((((q % 3) == 0) && (last_m > 0)) ? last_m : rnd_m(lim), $urandom_range(0, 4));
      if (last_m < 1) last_m = -1;
    end
    pw = 0; pr = 100;
    wait_outputs_read();
    repeat (60) @(negedge sys_clk);
    checks++;
    if (exp_q.size() != 0) fail($sformatf("end: %0d expected words were never read", exp_q.size()));
    if (out_fifo_empty !== 1'b1) fail("end: out_fifo_empty is low but no word is expected");
    chk_en = 1'b0;
    @(negedge sys_clk);
    done = 1'b1;
  end

endmodule

module sys_tb;
  localparam int NI = 6;
  logic [NI-1:0] d;
  int unsigned e [NI];

  sys_unit_tb #(.N(4), .DIN_WIDTH(8), .IN_FIFO_DEPTH(128), .LOOPBACK_EN(1'b1), .SYS_HALF(5), .SR_HALF(5), .SYS_OFF(0), .SR_OFF(0), .SEED(1)) u0 (.done(d[0]), .err_count(e[0]));
  sys_unit_tb #(.N(4), .DIN_WIDTH(8), .IN_FIFO_DEPTH(128), .LOOPBACK_EN(1'b0), .SYS_HALF(5), .SR_HALF(5), .SYS_OFF(0), .SR_OFF(3), .SEED(2)) u1 (.done(d[1]), .err_count(e[1]));
  sys_unit_tb #(.N(2), .DIN_WIDTH(8), .IN_FIFO_DEPTH(32),  .LOOPBACK_EN(1'b1), .SYS_HALF(3), .SR_HALF(6), .SYS_OFF(0), .SR_OFF(1), .SEED(3)) u2 (.done(d[2]), .err_count(e[2]));
  sys_unit_tb #(.N(3), .DIN_WIDTH(8), .IN_FIFO_DEPTH(32),  .LOOPBACK_EN(1'b1), .SYS_HALF(6), .SR_HALF(3), .SYS_OFF(2), .SR_OFF(0), .SEED(4)) u3 (.done(d[3]), .err_count(e[3]));
  sys_unit_tb #(.N(4), .DIN_WIDTH(4), .IN_FIFO_DEPTH(16),  .LOOPBACK_EN(1'b0), .SYS_HALF(3), .SR_HALF(2), .SYS_OFF(0), .SR_OFF(1), .SEED(5)) u4 (.done(d[4]), .err_count(e[4]));
  sys_unit_tb #(.N(8), .DIN_WIDTH(8), .IN_FIFO_DEPTH(64),  .LOOPBACK_EN(1'b1), .SYS_HALF(5), .SR_HALF(5), .SYS_OFF(0), .SR_OFF(2), .N_PAIRS(40), .SEED(6)) u5 (.done(d[5]), .err_count(e[5]));

  int unsigned total;
  initial begin
    wait (&d);
    #20;
    total = 0;
    for (int i = 0; i < NI; i++) total += e[i];
    $display("sys_tb: errors %0d %0d %0d %0d %0d %0d", e[0], e[1], e[2], e[3], e[4], e[5]);
    $display("sys_tb: u0: %0d words in, %0d words out, %0d pairs, %0d resets, sat hi=%0d lo=%0d, writes while full=%0d, reads while empty=%0d",
             u0.words_in, u0.words_out, u0.pairs_done, u0.resets, u0.sat_hi, u0.sat_lo, u0.w_while_full, u0.r_while_empty);
    if (total == 0 && u0.words_out > 300 && u0.w_while_full > 0 && u0.r_while_empty > 0 && u0.sat_hi > 0 && u0.sat_lo > 0) $display("TB_RESULT: PASS");
    else                                                                   $display("TB_RESULT: FAIL");
    $finish;
  end
  initial begin
    #900_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end
endmodule
