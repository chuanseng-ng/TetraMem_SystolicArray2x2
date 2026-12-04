//=============================================================================
// pe_tb.sv -- self-checking unit test of the PE (VA-PE-01..04, VA-RS-*)
// Same testbench for both implementations: src/pe.sv (IMPL=src) and rtl/pe.sv (IMPL=rtl).
// Contract under test: RA-PE-11 (ports) and RA-PE-12 (behaviour), PRD D24 (v2).
//-----------------------------------------------------------------------------
// Runs the same test for three width pairs (assignment 4/9, default 8/24, 16/40).
// Inputs are driven at the falling clock edge. The DUT samples at the rising
// edge. The checker compares at the next falling edge.
//
// Reference model (independent of the RTL structure): I is the inactive weight,
// W is the weight. At each rising edge: if swap_i then W = I (old I);
// c = c_i + a_i * W; then if ld_i then I = b_i.
//
// Result line for the Makefile: "TB_RESULT: PASS" or "TB_RESULT: FAIL".
// No timescale directive: the tool option sets it (sim/Makefile).
//=============================================================================
module pe_unit_tb #(
    parameter int unsigned DIN_WIDTH = 8,
    parameter int unsigned ACC_WIDTH = 24,
    parameter int unsigned N_RANDOM  = 20000,
    parameter int unsigned SEED      = 1
) (
    output logic        done,
    output int unsigned err_count
);

  logic                        clk;
  logic                        rst_n;
  logic                        ld_i;
  logic                        swap_i;
  logic signed [DIN_WIDTH-1:0] a_i;
  logic signed [DIN_WIDTH-1:0] b_i;
  logic signed [ACC_WIDTH-1:0] c_i;
  wire                         ld_q_o;
  wire                         swap_q_o;
  wire  signed [DIN_WIDTH-1:0] a_q_o;
  wire  signed [DIN_WIDTH-1:0] b_q_o;
  wire  signed [ACC_WIDTH-1:0] c_q_o;

  pe #(
      .DIN_WIDTH(DIN_WIDTH),
      .ACC_WIDTH(ACC_WIDTH)
  ) dut (
      .clk     (clk),
      .rst_n   (rst_n),
      .ld_i    (ld_i),
      .swap_i  (swap_i),
      .a_i     (a_i),
      .b_i     (b_i),
      .c_i     (c_i),
      .ld_q_o  (ld_q_o),
      .swap_q_o(swap_q_o),
      .a_q_o   (a_q_o),
      .b_q_o   (b_q_o),
      .c_q_o   (c_q_o)
  );

  localparam int MIN_V = -(1 << (DIN_WIDTH - 1));
  localparam int MAX_V = (1 << (DIN_WIDTH - 1)) - 1;

  // ---------------------------------------------------------------- clock
  initial begin
    clk = 1'b0;
    forever #5 clk = ~clk;
  end

  // ------------------------------------------------------- reference model
  logic signed [DIN_WIDTH-1:0] i_m;
  logic signed [DIN_WIDTH-1:0] w_m;
  logic signed [DIN_WIDTH-1:0] exp_a;
  logic signed [DIN_WIDTH-1:0] exp_b;
  logic signed [ACC_WIDTH-1:0] exp_c;
  logic                        exp_swap;
  logic                        exp_ld;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      i_m      = '0;
      w_m      = '0;
      exp_a    = '0;
      exp_b    = '0;
      exp_c    = '0;
      exp_swap = 1'b0;
      exp_ld   = 1'b0;
    end else begin
      if (swap_i) begin
        w_m = i_m;
      end
      exp_c    = c_i + a_i * w_m;
      exp_a    = a_i;
      exp_b    = b_i;
      exp_swap = swap_i;
      exp_ld   = ld_i;
      if (ld_i) begin
        i_m = b_i;
      end
    end
  end

  // ---------------------------------------------------------------- checker
  bit chk_en;
  int unsigned checks;

  task automatic report(input string what);
    err_count++;
    if (err_count <= 10) begin
      $display("[%m] ERROR t=%0t %s: a=%0d b=%0d c=%0d swap=%0b ld=%0b exp a=%0d b=%0d c=%0d swap=%0b ld=%0b",
               $time, what, a_q_o, b_q_o, c_q_o, swap_q_o, ld_q_o, exp_a, exp_b, exp_c, exp_swap, exp_ld);
    end
  endtask

  task automatic check_now(input string what);
    checks++;
    if (a_q_o !== exp_a)       report({what, " a_q_o"});
    if (b_q_o !== exp_b)       report({what, " b_q_o"});
    if (c_q_o !== exp_c)       report({what, " c_q_o"});
    if (swap_q_o !== exp_swap) report({what, " swap_q_o"});
    if (ld_q_o !== exp_ld)     report({what, " ld_q_o"});
  endtask

  always @(negedge clk) begin
    if (chk_en) begin
      check_now("model");
    end
  end

  // ---------------------------------------------------------------- helpers
  // One clock cycle: drive at the falling edge, wait for the next falling edge.
  task automatic step(input logic ld, input logic swap, input logic signed [DIN_WIDTH-1:0] a,
                      input logic signed [DIN_WIDTH-1:0] b, input logic signed [ACC_WIDTH-1:0] c);
    ld_i   = ld;
    swap_i = swap;
    a_i    = a;
    b_i    = b;
    c_i    = c;
    @(negedge clk);
  endtask

  // Hand-computed value check of c_q_o (independent of the model).
  task automatic expect_c(input string what, input longint value);
    checks++;
    if (c_q_o !== ACC_WIDTH'(value)) begin
      err_count++;
      $display("[%m] ERROR t=%0t %s: c_q_o=%0d expected %0d", $time, what, c_q_o, value);
    end
  endtask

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

  // c_i range +-2**(ACC_WIDTH-2): the sum with one product stays inside ACC_WIDTH.
  function automatic logic signed [ACC_WIDTH-1:0] rnd_acc();
    logic [63:0] r;
    r = {$urandom, $urandom};
    return {r[ACC_WIDTH-2], r[ACC_WIDTH-2:0]};
  endfunction

  // ------------------------------------------------------------------ tests
  initial begin
    done      = 1'b0;
    err_count = 0;
    checks    = 0;
    chk_en    = 1'b0;
    rst_n     = 1'b1;
    ld_i      = 1'b0;
    swap_i    = 1'b0;
    a_i       = '0;
    b_i       = '0;
    c_i       = '0;
    void'($urandom(SEED));

    // ---- T1 (VA-RS-01): reset state. All outputs 0, no X.
    #1 rst_n = 1'b0;
    @(negedge clk);
    chk_en = 1'b1;
    check_now("T1 reset");
    @(negedge clk);
    rst_n = 1'b1;
    @(negedge clk);
    check_now("T1 after release");

    // ---- T2 (VA-PE-01): load 3, swap with a=5, c=7 -> 7 + 15 = 22 in the swap cycle.
    step(1'b1, 1'b0, 0, 3, 0);     // ld: inactive takes 3
    step(1'b0, 1'b1, 5, 0, 7);     // swap cycle: 3 is used at once
    expect_c("T2 swap cycle", 22);
    step(1'b0, 1'b0, 5, 0, 7);     // no swap: active weight 3 stays
    expect_c("T2 after swap", 22);
    step(1'b0, 1'b0, -4, 0, 100);  // -4 * 3 + 100 = 88
    expect_c("T2 signed a", 88);

    // ---- T3 (VA-PE-02): old weight until swap, new weight in the swap cycle. Active is 3.
    step(1'b1, 1'b0, 1, 6, 0);     // ld 6. Active stays 3
    expect_c("T3 old weight", 3);
    step(1'b0, 1'b0, 1, 0, 0);
    expect_c("T3 still old", 3);
    step(1'b0, 1'b1, 1, 0, 0);     // swap: inactive (6) used at once
    expect_c("T3 new weight in swap cycle", 6);
    step(1'b0, 1'b0, 1, 0, 0);
    expect_c("T3 new weight after swap", 6);

    // ---- T3b: ld and swap in the same cycle. The swap uses the OLD inactive value.
    step(1'b1, 1'b0, 1, 4, 0);     // ld 4. Active stays 6
    expect_c("T3b load 4", 6);
    step(1'b1, 1'b1, 1, 5, 0);     // swap uses old inactive (4). Inactive takes 5
    expect_c("T3b ld+swap uses old", 4);
    step(1'b0, 1'b1, 1, 0, 0);     // swap again: inactive is 5
    expect_c("T3b inactive took b_i", 5);

    // ---- T4 (VA-PE-04): the active weight does not change without a swap, whatever b_i does.
    for (int i = 0; i < 30; i++) begin
      step(1'b0, 1'b0, 1, rnd_din(), 0);
      expect_c("T4 hold (no ld)", 5);
    end
    for (int i = 0; i < 30; i++) begin
      step(1'b1, 1'b0, 1, rnd_din(), 0);
      expect_c("T4 hold (ld, no swap)", 5);
    end

    // ---- T5: a weight of 0 loads. Active -> 0.
    step(1'b1, 1'b0, 0, 0, 0);
    step(1'b0, 1'b1, 7, 0, 5);     // product 0, sum = c
    expect_c("T5 zero weight", 5);

    // ---- T6 (VA-PE-03): a, b, ld and swap leave one cycle later.
    step(1'b1, 1'b1, 3, 4, 0);
    check_now("T6 sample 1");
    if (a_q_o !== 3 || b_q_o !== 4 || swap_q_o !== 1'b1 || ld_q_o !== 1'b1) begin
      err_count++;
      $display("[%m] ERROR T6 forward: a=%0d b=%0d swap=%0b ld=%0b", a_q_o, b_q_o, swap_q_o, ld_q_o);
    end
    step(1'b0, 1'b0, 0, 0, 0);
    if (swap_q_o !== 1'b0 || ld_q_o !== 1'b0) begin
      err_count++;
      $display("[%m] ERROR T6 strobes did not fall");
    end

    // ---- T7 (VA-PE-01): signed corners. For DIN_WIDTH = 8 the values are
    //      16384, -16256 and 128 (hand-checked). Other widths use the same formula.
    step(1'b1, 1'b0, 0, MIN_V, 0);
    step(1'b0, 1'b1, MIN_V, 0, 0);
    expect_c("T7 MIN*MIN", longint'(MIN_V) * MIN_V);
    step(1'b0, 1'b0, MAX_V, 0, 0);
    expect_c("T7 MAX*MIN", longint'(MAX_V) * MIN_V);
    step(1'b0, 1'b0, -1, 0, 0);
    expect_c("T7 (-1)*MIN", -longint'(MIN_V));

    // ---- T8 (VA-RS-02/06): reset between clock edges clears at once, no clock needed.
    step(1'b1, 1'b0, 5, 6, 3);
    #2 rst_n = 1'b0;           // 2 ns after the falling edge, before the rising edge
    #1;
    checks++;
    if (a_q_o !== 0 || b_q_o !== 0 || c_q_o !== 0 || swap_q_o !== 1'b0 || ld_q_o !== 1'b0) begin
      err_count++;
      $display("[%m] ERROR T8 async reset did not clear outputs");
    end
    @(negedge clk);
    check_now("T8 held in reset");
    rst_n = 1'b1;
    // Active and inactive weights were cleared: products after reset use weight 0.
    step(1'b0, 1'b0, 7, 0, 11);
    expect_c("T8 weight 0 after reset", 11);
    step(1'b0, 1'b1, 7, 0, 11);   // swap: inactive was cleared too
    expect_c("T8 inactive cleared", 11);

    // ---- T9: random stream, all checks by the model. Occasional reset mid-cycle.
    for (int i = 0; i < N_RANDOM; i++) begin
      ld_i   = ($urandom_range(0, 3) == 0);
      swap_i = ($urandom_range(0, 3) == 0);
      a_i    = rnd_din();
      b_i    = rnd_din();
      c_i    = rnd_acc();
      if ($urandom_range(0, 399) == 0) begin
        #($urandom_range(1, 8)) rst_n = 1'b0;
        repeat ($urandom_range(1, 3)) @(negedge clk);
        rst_n = 1'b1;
      end
      @(negedge clk);
    end

    chk_en = 1'b0;
    @(negedge clk);
    done = 1'b1;
  end

endmodule

module pe_tb;

  logic        done_4, done_8, done_16;
  int unsigned err_4, err_8, err_16;

  pe_unit_tb #(.DIN_WIDTH(4),  .ACC_WIDTH(9),  .SEED(11)) u_w4  (.done(done_4),  .err_count(err_4));
  pe_unit_tb #(.DIN_WIDTH(8),  .ACC_WIDTH(24), .SEED(22)) u_w8  (.done(done_8),  .err_count(err_8));
  pe_unit_tb #(.DIN_WIDTH(16), .ACC_WIDTH(40), .SEED(33)) u_w16 (.done(done_16), .err_count(err_16));

  initial begin
    $dumpfile("pe_tb.vcd");
    $dumpvars(0, pe_tb);
    wait (done_4 && done_8 && done_16);
    #20;
    $display("pe_tb: errors w4=%0d w8=%0d w16=%0d checks w4=%0d w8=%0d w16=%0d",
             err_4, err_8, err_16, u_w4.checks, u_w8.checks, u_w16.checks);
    if (err_4 == 0 && err_8 == 0 && err_16 == 0) begin
      $display("TB_RESULT: PASS");
    end else begin
      $display("TB_RESULT: FAIL");
    end
    $finish;
  end

  // Watchdog
  initial begin
    #50_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end

endmodule
