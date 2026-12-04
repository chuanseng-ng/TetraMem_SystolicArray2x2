//=============================================================================
// rsync_tb.sv -- self-checking test of rst_sync (contract RD-RS-01)
// Same testbench for src/ (IMPL=src) and rtl/ (IMPL=rtl).
//-----------------------------------------------------------------------------
// Contract: arst_n_i low -> rst_n_o low at once (also with a stopped clock).
//           arst_n_i high -> rst_n_o goes high at the STAGES-th rising clk edge after
//           arst_n_i went high, and not before. Reset events start at random times
//           (never exactly at a clock edge). The clock stops for some events.
//=============================================================================
module rsync_unit_tb #(
    parameter int unsigned STAGES = 2,
    parameter int          HALF   = 5,
    parameter int unsigned EVENTS = 3000,
    parameter int unsigned SEED   = 1
) (
    output logic        done,
    output int unsigned err_count
);

  logic clk, arst_n;
  wire  rst_n;
  bit   clk_en;
  int unsigned edges, checks, releases, stopped_asserts;

  rst_sync #(.STAGES(STAGES)) dut (.clk(clk), .arst_n_i(arst_n), .rst_n_o(rst_n));

  initial begin
    clk = 1'b0;
    forever begin
      #HALF;
      if (clk_en) clk = ~clk;
    end
  end

  // Edges since the release. Reset to 0 at the assertion.
  always @(negedge arst_n) edges = 0;
  always @(posedge clk) begin
    if (arst_n) begin
      if (edges < STAGES) edges++;
    end
  end

  task automatic fail(input string what);
    err_count++;
    if (err_count <= 10) $display("[%m] ERROR t=%0t %s: arst_n=%0b rst_n_o=%0b edges=%0d", $time, what, arst_n, rst_n, edges);
  endtask

  time last_ev;
  // All stimulus goes through this task: the time is recorded, and never on the clock grid.
  task automatic set_arst(input logic v);
    while (($time % HALF) == 0) #1;
    arst_n = v;
    last_ev = $time;
  endtask

  // Check in the middle of each half clock period (never at an edge). Skip a check in the time
  // step of a stimulus event: the outputs of the DUT change in that time step.
  always @(clk) begin
    #(HALF / 2);
    if ($time != last_ev) begin
      checks++;
      if (!arst_n && rst_n !== 1'b0)                   fail("reset output not low while arst_n_i is low");
      if (arst_n && edges < STAGES && rst_n !== 1'b0)  fail("reset output released before the STAGES-th edge");
      if (arst_n && edges >= STAGES && rst_n !== 1'b1) fail("reset output not released after the STAGES-th edge");
    end
  end

  initial begin
    done = 1'b0; err_count = 0; checks = 0; releases = 0; stopped_asserts = 0; edges = 0; clk_en = 1'b1;
    last_ev = 0;
    arst_n = 1'b0;
    void'($urandom(SEED));
    #(HALF * 7 + 1);
    for (int n = 0; n < EVENTS; n++) begin
      // release at a random time inside a cycle
      #($urandom_range(1, 2 * HALF - 1));
      set_arst(1'b1);
      releases++;
      #($urandom_range(1, 2 * HALF * (STAGES + 3)));
      // assert at a random time. In 1 of 4 events the clock is stopped first.
      if ($urandom_range(0, 3) == 0) begin
        clk_en = 1'b0;
        #(HALF + 1);
        set_arst(1'b0);
        stopped_asserts++;
        #1;
        checks++;
        if (rst_n !== 1'b0) fail("reset output not low with a stopped clock");
        #(HALF);
        clk_en = 1'b1;
      end else begin
        set_arst(1'b0);
      end
      #($urandom_range(1, 2 * HALF * 3));
    end
    #(HALF * 10);
    done = 1'b1;
  end

endmodule

module rsync_tb;
  logic d_2, d_3, d_4;
  int unsigned e_2, e_3, e_4;
  rsync_unit_tb #(.STAGES(2), .HALF(5), .SEED(1)) u2 (.done(d_2), .err_count(e_2));
  rsync_unit_tb #(.STAGES(3), .HALF(4), .SEED(2)) u3 (.done(d_3), .err_count(e_3));
  rsync_unit_tb #(.STAGES(4), .HALF(6), .SEED(3)) u4 (.done(d_4), .err_count(e_4));
  initial begin
    wait (d_2 && d_3 && d_4);
    #20;
    $display("rsync_tb: errors STAGES2=%0d STAGES3=%0d STAGES4=%0d, checks=%0d, releases=%0d, stopped-clock asserts=%0d",
             e_2, e_3, e_4, u2.checks, u2.releases, u2.stopped_asserts);
    if (e_2 == 0 && e_3 == 0 && e_4 == 0 && u2.releases > 1000 && u2.stopped_asserts > 100) $display("TB_RESULT: PASS");
    else                                                                                    $display("TB_RESULT: FAIL");
    $finish;
  end
  initial begin
    #200_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end
endmodule
