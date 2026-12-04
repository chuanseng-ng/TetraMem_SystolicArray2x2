//=============================================================================
// sat_tb.sv -- self-checking test of sat_out (contract RA-SAT-01, VA-DT-05)
// Same testbench for src/ (IMPL=src) and rtl/ (IMPL=rtl).
//-----------------------------------------------------------------------------
// Combinational block: drive, wait 1 ns, compare. y = min(max(x, MIN_OUT), MAX_OUT).
// Tests: random values over the full input range, values near both limits, extreme values,
// and an exhaustive sweep of every input value for the small instance.
//=============================================================================
module sat_unit_tb #(
    parameter int unsigned N      = 4,
    parameter int unsigned IN_W   = 24,
    parameter int unsigned OUT_W  = 16,
    parameter int unsigned RANDOM = 20000,
    parameter int unsigned SEED   = 1
) (
    output logic        done,
    output int unsigned err_count
);

  logic signed [IN_W-1:0]  x_i [0:N-1];
  wire  signed [OUT_W-1:0] y_o [0:N-1];

  sat_out #(.N(N), .IN_W(IN_W), .OUT_W(OUT_W)) dut (.x_i(x_i), .y_o(y_o));

  localparam longint MAX_O = (64'sd1 << (OUT_W - 1)) - 1;
  localparam longint MIN_O = -(64'sd1 << (OUT_W - 1));
  localparam longint MAX_I = (64'sd1 << (IN_W - 1)) - 1;
  localparam longint MIN_I = -(64'sd1 << (IN_W - 1));

  int unsigned checks;
  int unsigned sat_hi, sat_lo, pass_through;

  task automatic check(input string what);
    longint e;
    #1;
    for (int i = 0; i < N; i++) begin
      longint x;
      x = x_i[i];
      if (x > MAX_O)      e = MAX_O;
      else if (x < MIN_O) e = MIN_O;
      else                e = x;
      checks++;
      if (x > MAX_O) sat_hi++; else if (x < MIN_O) sat_lo++; else pass_through++;
      if (y_o[i] !== OUT_W'(e)) begin
        err_count++;
        if (err_count <= 10) $display("[%m] ERROR %s x=%0d got=%0d expected=%0d", what, x, y_o[i], e);
      end
    end
  endtask

  function automatic longint rnd_in();
    logic [63:0] r;
    longint v;
    r = {$urandom, $urandom};
    case ($urandom_range(0, 9))
      0:       v = MAX_O + $urandom_range(0, 3);
      1:       v = MIN_O - $urandom_range(0, 3);
      2:       v = MAX_O - $urandom_range(0, 3);
      3:       v = MIN_O + $urandom_range(0, 3);
      4:       v = MAX_I;
      5:       v = MIN_I;
      6:       v = 0;
      default: v = longint'($signed(r[IN_W-1:0]));
    endcase
    if (v > MAX_I) v = MAX_I;
    if (v < MIN_I) v = MIN_I;
    return v;
  endfunction

  initial begin
    done = 1'b0;
    err_count = 0;
    checks = 0;
    sat_hi = 0; sat_lo = 0; pass_through = 0;
    for (int i = 0; i < N; i++) x_i[i] = '0;
    void'($urandom(SEED));
    // exhaustive sweep when the input is small
    if (IN_W <= 12) begin
      for (longint v = MIN_I; v <= MAX_I; v++) begin
        for (int i = 0; i < N; i++) begin
          longint w;
          w = v + i;
          if (w > MAX_I) w = MAX_I;
          x_i[i] = IN_W'(w);
        end
        check("sweep");
      end
    end
    for (int n = 0; n < RANDOM; n++) begin
      for (int i = 0; i < N; i++) x_i[i] = IN_W'(rnd_in());
      check("random");
    end
    done = 1'b1;
  end

endmodule

module sat_tb;
  logic d_a, d_b, d_c;
  int unsigned e_a, e_b, e_c;
  sat_unit_tb #(.N(4), .IN_W(24), .OUT_W(16), .SEED(1)) ua (.done(d_a), .err_count(e_a));
  sat_unit_tb #(.N(2), .IN_W(13), .OUT_W(8),  .SEED(2)) ub (.done(d_b), .err_count(e_b));
  sat_unit_tb #(.N(3), .IN_W(9),  .OUT_W(8),  .SEED(3)) uc (.done(d_c), .err_count(e_c));
  initial begin
    wait (d_a && d_b && d_c);
    #5;
    $display("sat_tb: errors a=%0d b=%0d c=%0d. a: %0d checks (%0d high, %0d low, %0d pass)", e_a, e_b, e_c,
             ua.checks, ua.sat_hi, ua.sat_lo, ua.pass_through);
    if (e_a == 0 && e_b == 0 && e_c == 0 && ua.sat_hi > 100 && ua.sat_lo > 100) $display("TB_RESULT: PASS");
    else                                                                       $display("TB_RESULT: FAIL");
    $finish;
  end
  initial begin
    #50_000_000;
    $display("TB_RESULT: FAIL (timeout)");
    $finish;
  end
endmodule
