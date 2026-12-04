//=============================================================================
// fifo_tb.sv -- self-checking test of async_fifo (contract RD-AF-01, VR-09..13, VR-17)
// Same testbench for src/ (IMPL=src) and rtl/ (IMPL=rtl).
//-----------------------------------------------------------------------------
// Two independent clocks (ratios 1:1, 2:1, 1:2, 3:2, 4:7, with phase offsets), several
// depths and widths. A queue model keeps the expected words. The model is updated at the
// rising clock edges (monitors), so it follows the real events. Checks at the falling edges:
//   - Data: every word read is the oldest word written, in order, in the cycle after the read.
//   - Never optimistic: !wr_full_o -> at least 1 free word; !rd_empty_o -> at least 1 word.
//   - Counts: wr_free_o <= true free words. rd_count_o <= true stored words.
//   - Consistency: wr_free_o == 0 -> wr_full_o. rd_count_o == 0 -> rd_empty_o.
//   - Exact after idle (8 cycles of each clock): flags and counts equal the truth.
//   - Writes while full and reads while empty (the traffic attempts them) have no effect.
//   - Random async resets of both domains. Released at different times, each at its own
//     clock edge. In reset: wr_full_o = 0, wr_free_o = DEPTH, rd_empty_o = 1, rd_count_o = 0.
// Result line for the Makefile: "TB_RESULT: PASS" or "TB_RESULT: FAIL".
//=============================================================================
module fifo_unit_tb #(
    parameter int unsigned WIDTH    = 8,
    parameter int unsigned DEPTH    = 8,
    parameter int          WR_HALF  = 5,
    parameter int          RD_HALF  = 5,
    parameter int          WR_OFF   = 0,
    parameter int          RD_OFF   = 0,
    parameter int unsigned PHASES   = 200,
    parameter int unsigned SEED     = 1
) (
    output logic        done,
    output int unsigned err_count
);

  localparam int unsigned AW = $clog2(DEPTH);

  logic                wr_clk, rd_clk, wr_rst_n, rd_rst_n;
  logic                wr_en, rd_en;
  logic [WIDTH-1:0]    wr_data;
  wire                 wr_full, rd_empty;
  wire  [AW:0]         wr_free, rd_count;
  wire  [WIDTH-1:0]    rd_data;

  async_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (
      .wr_clk(wr_clk), .wr_rst_n(wr_rst_n), .wr_en_i(wr_en), .wr_data_i(wr_data),
      .wr_full_o(wr_full), .wr_free_o(wr_free),
      .rd_clk(rd_clk), .rd_rst_n(rd_rst_n), .rd_en_i(rd_en), .rd_data_o(rd_data),
      .rd_empty_o(rd_empty), .rd_count_o(rd_count));

  initial begin
    wr_clk = 1'b0;
    #WR_OFF;
    forever #WR_HALF wr_clk = ~wr_clk;
  end
  initial begin
    rd_clk = 1'b0;
    #RD_OFF;
    forever #RD_HALF rd_clk = ~rd_clk;
  end

  // ---------------------------------------------------------------- model
  logic [WIDTH-1:0] q [$];
  longint           wcnt, rcnt;
  logic [WIDTH-1:0] pend_data;
  bit               pend_v;
  longint           seq;
  logic [WIDTH-1:0] next_word;
  int unsigned      words_in, words_out, w_while_full, r_while_empty, full_seen, empty_seen, resets, checks;
  bit               chk_en;
  time              rst_ev;    // time of the last reset assertion (the DUT outputs change in that time step)

  function automatic logic [WIDTH-1:0] word_of(input longint s);
    return WIDTH'((s * 64'd2654435761) + SEED);
  endfunction

  task automatic fail(input string what);
    err_count++;
    if (err_count <= 10) $display("[%m] ERROR t=%0t %s (wcnt=%0d rcnt=%0d)", $time, what, wcnt, rcnt);
  endtask

  always @(posedge wr_clk) begin
    if (wr_rst_n) begin
      if (wr_en && !wr_full) begin
        q.push_back(wr_data);
        wcnt++;
        words_in++;
        seq++;
        next_word = word_of(seq);
      end
      if (wr_en && wr_full) w_while_full++;
      if (wr_full) full_seen++;
    end
  end

  always @(posedge rd_clk) begin
    pend_v = 1'b0;
    if (rd_rst_n) begin
      if (rd_en && !rd_empty) begin
        if (q.size() == 0) begin
          fail("read allowed but the model has no word (underflow)");
        end else begin
          pend_data = q.pop_front();
          pend_v    = 1'b1;
          rcnt++;
          words_out++;
        end
      end
      if (rd_en && rd_empty) r_while_empty++;
      if (rd_empty) empty_seen++;
    end
  end

  // ---------------------------------------------------------------- checks
  always @(negedge wr_clk) begin
    longint free_true;
    if (chk_en) begin
      checks++;
      free_true = DEPTH - (wcnt - rcnt);
      if (^{wr_full, wr_free} === 1'bx) fail("X on write-domain outputs");
      if (!wr_rst_n) begin
        if ($time != rst_ev && (wr_full !== 1'b0 || wr_free !== (AW + 1)'(DEPTH))) fail($sformatf("write side not cleared in reset: full=%0b free=%0d", wr_full, wr_free));
      end else begin
        if (longint'(wr_free) > free_true)  fail("wr_free_o larger than the true free words");
        if (!wr_full && free_true < 1)      fail("wr_full_o low but the FIFO is full");
        if (wr_free == 0 && !wr_full)       fail("wr_free_o = 0 but wr_full_o low");
      end
    end
  end

  always @(negedge rd_clk) begin
    longint cnt_true;
    if (chk_en) begin
      checks++;
      cnt_true = wcnt - rcnt;
      if (^{rd_empty, rd_count} === 1'bx) fail("X on read-domain outputs");
      if (!rd_rst_n) begin
        if ($time != rst_ev && (rd_empty !== 1'b1 || rd_count !== '0)) fail($sformatf("read side not cleared in reset: empty=%0b count=%0d", rd_empty, rd_count));
      end else begin
        if (longint'(rd_count) > cnt_true)  fail("rd_count_o larger than the true stored words");
        if (!rd_empty && cnt_true < 1)      fail("rd_empty_o low but the FIFO is empty");
        if (rd_count == 0 && !rd_empty)     fail("rd_count_o = 0 but rd_empty_o low");
        if (pend_v) begin
          if (rd_data !== pend_data) fail($sformatf("read data %0h, expected %0h", rd_data, pend_data));
        end
      end
    end
  end

  int pw, pr;                 // percent of cycles with wr_en / rd_en
  bit in_reset_w, in_reset_r;

  task automatic quiesce_and_check();
    longint occ;
    int save_pw, save_pr;
    save_pw = pw;
    save_pr = pr;
    pw = 0;
    pr = 0;
    wr_en = 1'b0;
    rd_en = 1'b0;
    fork
      repeat (8) @(negedge wr_clk);
      repeat (8) @(negedge rd_clk);
    join
    occ = wcnt - rcnt;
    checks++;
    if (wr_full !== (occ == DEPTH))            fail($sformatf("idle: wr_full_o=%0b, occupancy %0d", wr_full, occ));
    if (rd_empty !== (occ == 0))               fail($sformatf("idle: rd_empty_o=%0b, occupancy %0d", rd_empty, occ));
    if (longint'(wr_free) !== DEPTH - occ)     fail($sformatf("idle: wr_free_o=%0d, expected %0d", wr_free, DEPTH - occ));
    if (longint'(rd_count) !== occ)            fail($sformatf("idle: rd_count_o=%0d, expected %0d", rd_count, occ));
    pw = save_pw;
    pr = save_pr;
  endtask

  // ---------------------------------------------------------------- traffic
  always @(negedge wr_clk) begin
    wr_en   <= (!in_reset_w) && ($urandom_range(0, 99) < pw);
    wr_data <= next_word;
  end
  always @(negedge rd_clk) begin
    rd_en <= (!in_reset_r) && ($urandom_range(0, 99) < pr);
  end

  task automatic run_cycles(input int n);
    repeat (n) @(negedge wr_clk);
  endtask

  task automatic do_reset();
    int dw, dr;
    in_reset_w = 1'b1;
    in_reset_r = 1'b1;
    #($urandom_range(1, 7));
    wr_rst_n = 1'b0;
    rd_rst_n = 1'b0;
    rst_ev = $time;
    q.delete();
    wcnt = 0;
    rcnt = 0;
    pend_v = 1'b0;
    seq = 0;
    next_word = word_of(0);
    resets++;
    dw = $urandom_range(1, 4);
    dr = $urandom_range(1, 4);
    fork
      begin repeat (dw) @(posedge wr_clk); @(negedge wr_clk); wr_rst_n = 1'b1; end   // held for at least one clock edge
      begin repeat (dr) @(posedge rd_clk); @(negedge rd_clk); rd_rst_n = 1'b1; end
    join
    // wait before traffic (RD-RST-06)
    fork
      repeat (6) @(negedge wr_clk);
      repeat (6) @(negedge rd_clk);
    join
    in_reset_w = 1'b0;
    in_reset_r = 1'b0;
  endtask

  int phase_pw [10] = '{50, 90, 20, 100, 100, 0, 70, 30, 100, 50};
  int phase_pr [10] = '{50, 20, 90, 0, 100, 100, 70, 30, 50, 100};

  initial begin
    done = 1'b0; err_count = 0; checks = 0; chk_en = 1'b0;
    words_in = 0; words_out = 0; w_while_full = 0; r_while_empty = 0; full_seen = 0; empty_seen = 0; resets = 0;
    rst_ev = 0; wcnt = 0; rcnt = 0; seq = 0; pend_v = 1'b0; next_word = word_of(0);
    wr_rst_n = 1'b0; rd_rst_n = 1'b0; wr_en = 1'b0; rd_en = 1'b0; wr_data = '0;
    in_reset_w = 1'b1; in_reset_r = 1'b1; pw = 0; pr = 0;
    void'($urandom(SEED));
    #1;
    repeat (3) @(negedge wr_clk);
    chk_en = 1'b1;
    fork
      begin @(negedge wr_clk); wr_rst_n = 1'b1; end
      begin @(negedge rd_clk); rd_rst_n = 1'b1; end
    join
    fork
      repeat (6) @(negedge wr_clk);
      repeat (6) @(negedge rd_clk);
    join
    in_reset_w = 1'b0; in_reset_r = 1'b0;

    // ---- T1 (VR-01, VR-11): after reset the FIFO is empty, then fill to full, then drain to empty.
    quiesce_and_check();
    pw = 100; pr = 0;
    run_cycles(DEPTH * 3);
    quiesce_and_check();
    if (!wr_full || wr_free !== 0) fail("FIFO did not become full after DEPTH writes");
    pw = 100; pr = 0;                      // writes while full: no effect
    run_cycles(20);
    quiesce_and_check();
    pw = 0; pr = 100;
    run_cycles(DEPTH * 4);
    quiesce_and_check();
    if (!rd_empty || rd_count !== 0) fail("FIFO did not become empty after the reads");
    pw = 0; pr = 100;                      // reads while empty: no effect
    run_cycles(20);
    quiesce_and_check();

    // ---- T2 (VR-06, VR-09, VR-10): random traffic phases, idle checks, random resets.
    for (int ph = 0; ph < PHASES; ph++) begin
      pw = phase_pw[ph % 10];
      pr = phase_pr[ph % 10];
      run_cycles($urandom_range(DEPTH * 2, DEPTH * 6) + 40);
      if ($urandom_range(0, 2) == 0) quiesce_and_check();
      if ($urandom_range(0, 7) == 0) do_reset();
    end
    quiesce_and_check();
    pw = 0; pr = 100;
    run_cycles(DEPTH * 4);
    quiesce_and_check();
    chk_en = 1'b0;
    @(negedge wr_clk);
    done = 1'b1;
  end

endmodule

module fifo_tb;
  localparam int NI = 7;
  logic [NI-1:0] d;
  int unsigned e [NI];

  fifo_unit_tb #(.WIDTH(8),  .DEPTH(4),   .WR_HALF(5), .RD_HALF(5), .WR_OFF(0), .RD_OFF(0), .SEED(1)) u0 (.done(d[0]), .err_count(e[0]));
  fifo_unit_tb #(.WIDTH(8),  .DEPTH(8),   .WR_HALF(5), .RD_HALF(5), .WR_OFF(0), .RD_OFF(3), .SEED(2)) u1 (.done(d[1]), .err_count(e[1]));
  fifo_unit_tb #(.WIDTH(16), .DEPTH(16),  .WR_HALF(3), .RD_HALF(6), .WR_OFF(1), .RD_OFF(0), .SEED(3)) u2 (.done(d[2]), .err_count(e[2]));
  fifo_unit_tb #(.WIDTH(16), .DEPTH(16),  .WR_HALF(6), .RD_HALF(3), .WR_OFF(0), .RD_OFF(2), .SEED(4)) u3 (.done(d[3]), .err_count(e[3]));
  fifo_unit_tb #(.WIDTH(8),  .DEPTH(8),   .WR_HALF(3), .RD_HALF(2), .WR_OFF(0), .RD_OFF(1), .SEED(5)) u4 (.done(d[4]), .err_count(e[4]));
  fifo_unit_tb #(.WIDTH(64), .DEPTH(128), .WR_HALF(5), .RD_HALF(5), .WR_OFF(0), .RD_OFF(3), .PHASES(80), .SEED(6)) u5 (.done(d[5]), .err_count(e[5]));
  fifo_unit_tb #(.WIDTH(64), .DEPTH(32),  .WR_HALF(4), .RD_HALF(7), .WR_OFF(2), .RD_OFF(0), .SEED(7)) u6 (.done(d[6]), .err_count(e[6]));

  int unsigned total;
  initial begin
    wait (&d);
    #20;
    total = 0;
    for (int i = 0; i < NI; i++) total += e[i];
    $display("fifo_tb: errors %0d %0d %0d %0d %0d %0d %0d", e[0], e[1], e[2], e[3], e[4], e[5], e[6]);
    $display("fifo_tb: u1: %0d words in, %0d out, %0d writes while full, %0d reads while empty, %0d resets, %0d checks",
             u1.words_in, u1.words_out, u1.w_while_full, u1.r_while_empty, u1.resets, u1.checks);
    $display("fifo_tb: u5 (64 x 128): %0d words in, %0d out, %0d resets", u5.words_in, u5.words_out, u5.resets);
    if (total == 0 && u1.words_out > 500 && u1.w_while_full > 0 && u1.r_while_empty > 0 && u1.resets > 0 &&
        u5.words_out > 500) $display("TB_RESULT: PASS");
    else                    $display("TB_RESULT: FAIL");
    $finish;
  end
  initial begin
    #400_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end
endmodule
