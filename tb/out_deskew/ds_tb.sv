//=============================================================================
// ds_tb.sv -- self-checking test of out_deskew (contract RA-DS-01)
// Same testbench for src/ (IMPL=src) and rtl/ (IMPL=rtl).
//-----------------------------------------------------------------------------
// Contract: row_o[c](t) = col_i[c](t - (N-1-c)). Column N-1 is a wire. Reset clears the
// delay registers at once (outputs of delayed columns are 0). Inputs are driven at the
// falling edge. The outputs are checked 1 ns later in the same cycle (the wire column
// needs the new input). Random async resets start at any time inside a cycle.
//=============================================================================
module ds_unit_tb #(
    parameter int unsigned N      = 4,
    parameter int unsigned W      = 24,
    parameter int unsigned CYCLES = 5000,
    parameter int unsigned SEED   = 1
) (
    output logic        done,
    output int unsigned err_count
);

  logic                 clk;
  logic                 rst_n;
  logic signed [W-1:0]  col_i [0:N-1];
  wire  signed [W-1:0]  row_o [0:N-1];

  out_deskew #(.N(N), .W(W)) dut (.clk(clk), .rst_n(rst_n), .col_i(col_i), .row_o(row_o));

  initial begin
    clk = 1'b0;
    forever #5 clk = ~clk;
  end

  // Model: mdly[c][k] = value of column c that entered k+1 cycles ago (k = 0 .. N-2).
  logic signed [W-1:0] mdly [N][N];
  logic signed [W-1:0] prev_in [N];
  bit                  clear_model;
  bit                  rst_in_cycle;
  int unsigned         checks;
  int                  rst_cnt;

  function automatic logic signed [W-1:0] rnd_w();
    logic [63:0] r;
    r = {$urandom, $urandom};
    case ($urandom_range(0, 7))
      0:       return '0;
      1:       return {1'b0, {(W - 1){1'b1}}};
      2:       return {1'b1, {(W - 1){1'b0}}};
      default: return r[W-1:0];
    endcase
  endfunction

  task automatic check_outputs(input int t);
    logic signed [W-1:0] e;
    for (int c = 0; c < N; c++) begin
      int d;
      d = N - 1 - c;
      if (d == 0) e = col_i[c];
      else        e = mdly[c][d-1];
      checks++;
      if (row_o[c] !== e) begin
        err_count++;
        if (err_count <= 10) $display("[%m] ERROR cycle=%0d col=%0d got=%0d expected=%0d", t, c, row_o[c], e);
      end
    end
  endtask

  initial begin
    done      = 1'b0;
    err_count = 0;
    checks    = 0;
    rst_cnt   = 0;
    rst_n     = 1'b0;
    rst_in_cycle = 1'b1;
    for (int c = 0; c < N; c++) begin
      col_i[c]   = '0;
      prev_in[c] = '0;
      for (int k = 0; k < N; k++) mdly[c][k] = '0;
    end
    void'($urandom(SEED));
    @(negedge clk);
    rst_n = 1'b1;
    rst_in_cycle = 1'b0;
    for (int t = 0; t < CYCLES; t++) begin
      // The posedge that ended the previous cycle: shift the model, or clear it after a reset.
      if (rst_in_cycle) begin
        for (int c = 0; c < N; c++) for (int k = 0; k < N; k++) mdly[c][k] = '0;
      end else begin
        for (int c = 0; c < N; c++) begin
          for (int k = N - 1; k >= 1; k--) mdly[c][k] = mdly[c][k-1];
          mdly[c][0] = prev_in[c];
        end
      end
      rst_in_cycle = (rst_cnt > 0);
      for (int c = 0; c < N; c++) begin
        col_i[c]   = rnd_w();
        prev_in[c] = col_i[c];
      end
      if (rst_cnt == 0 && $urandom_range(0, 150) == 0) begin
        #($urandom_range(1, 8)) rst_n = 1'b0;
        rst_cnt = $urandom_range(1, 3);
        rst_in_cycle = 1'b1;
        for (int c = 0; c < N; c++) for (int k = 0; k < N; k++) mdly[c][k] = '0;
        #1;
      end else begin
        #1;
      end
      check_outputs(t);
      @(negedge clk);
      if (rst_cnt > 0) begin
        rst_cnt--;
        if (rst_cnt == 0) rst_n = 1'b1;
        else rst_in_cycle = 1'b1;
      end
    end
    @(negedge clk);
    done = 1'b1;
  end

endmodule

module ds_tb;
  logic d_2, d_3, d_4, d_8;
  int unsigned e_2, e_3, e_4, e_8;
  ds_unit_tb #(.N(2), .W(9),  .SEED(1)) u2 (.done(d_2), .err_count(e_2));
  ds_unit_tb #(.N(3), .W(16), .SEED(2)) u3 (.done(d_3), .err_count(e_3));
  ds_unit_tb #(.N(4), .W(24), .SEED(3)) u4 (.done(d_4), .err_count(e_4));
  ds_unit_tb #(.N(8), .W(24), .SEED(4)) u8 (.done(d_8), .err_count(e_8));
  initial begin
    wait (d_2 && d_3 && d_4 && d_8);
    #20;
    $display("ds_tb: errors N2=%0d N3=%0d N4=%0d N8=%0d checks N4=%0d", e_2, e_3, e_4, e_8, u4.checks);
    if (e_2 == 0 && e_3 == 0 && e_4 == 0 && e_8 == 0) $display("TB_RESULT: PASS");
    else                                              $display("TB_RESULT: FAIL");
    $finish;
  end
  initial begin
    #50_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end
endmodule
