//=============================================================================
// pe.sv -- weight-stationary processing element, double-buffered B  (v2)
//-----------------------------------------------------------------------------
// Purpose        : One PE of the N x N systolic array. Multiplies the A value
//                  that arrives from the left by the ACTIVE B weight and adds
//                  the partial sum from the PE above. A, the B preload value,
//                  and the two strobes (ld, swap) are forwarded one cycle
//                  later.
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-PE-01..12 (PRD D22, D24)
// Clock / reset  : clk. rst_n is active low. Asynchronous assert. The release
//                  must be synchronous to clk (done outside the PE, RD-RST-01).
// Latency        : 1 cycle on every output (a, b, ld, swap, c).
// Interface      : ld_i      load strobe: the inactive register takes b_i.
//                  swap_i    swap strobe: in this cycle the multiply uses the
//                            inactive register and the active register takes it.
//                  a_i       A element from the left (signed).
//                  b_i       B preload element from the PE above (signed).
//                  c_i       partial sum from the PE above (signed, ACC_WIDTH).
//                  ld_q_o, swap_q_o, a_q_o, b_q_o   the inputs, one cycle later.
//                  c_q_o     c_i + a_i * weight, registered.
//
// B storage (PRD D24): three registers.
//   b_q_o        forward stage. Loads b_i in EVERY cycle (no enable). The B rows
//                shift down the column through it.
//   b_inact_q    inactive (next) weight. Loads b_i only when ld_i is high. All
//                PEs of a column load in the same cycle, so each keeps its own
//                row, then hold it until its own swap (rows swap at different
//                cycles because A arrives with a diagonal skew).
//   b_act_q      active weight, used by the multiplier.
//   In the swap cycle the multiplier uses b_inact_q at once (no idle cycle).
//   A weight of zero loads like any other value.
//
// Review focus   : Sequential Logic (all state in ONE always_ff), Reset (every
//                  register clears), Width / Signedness (signed x signed ->
//                  2*DIN_WIDTH, sign-extended into ACC_WIDTH), Arithmetic (no
//                  saturation here: the sub-system saturates the final tile).
// Common mistakes: 1. Using b_act_q in the swap cycle (first A element of the
//                     new tile would multiply by the OLD weight).
//                  2. Gating the forward stage with ld_i (the rows would not
//                     shift down).
//                  3. Letting ld_i and swap_i in the same cycle load the new b_i
//                     into the multiply (swap must use the OLD inactive value).
//=============================================================================
`default_nettype none

module pe #(
    parameter int unsigned DIN_WIDTH = 8,
    // ACC_WIDTH = 2*DIN_WIDTH + clog2(M_MAX) + 1 (RA-PE-02, PRD D15). The
    // array computes it from M_MAX and passes it down.
    parameter int unsigned ACC_WIDTH = 24
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         ld_i,
    input  wire                         swap_i,
    input  wire signed [DIN_WIDTH-1:0]  a_i,
    input  wire signed [DIN_WIDTH-1:0]  b_i,
    input  wire signed [ACC_WIDTH-1:0]  c_i,
    output logic                        ld_q_o,
    output logic                        swap_q_o,
    output logic signed [DIN_WIDTH-1:0] a_q_o,
    output logic signed [DIN_WIDTH-1:0] b_q_o,
    output logic signed [ACC_WIDTH-1:0] c_q_o
);

  // synthesis translate_off
  initial begin
    if (DIN_WIDTH < 2) begin
      $fatal(1, "pe: DIN_WIDTH must be 2 or more (got %0d)", DIN_WIDTH);
    end
    if (ACC_WIDTH < 2 * DIN_WIDTH + 1) begin
      $fatal(1, "pe: ACC_WIDTH must be at least 2*DIN_WIDTH+1 (got %0d, DIN_WIDTH %0d)",
             ACC_WIDTH, DIN_WIDTH);
    end
  end
  // synthesis translate_on

  logic signed [DIN_WIDTH-1:0]   b_inact_q;   // inactive (next) weight
  logic signed [DIN_WIDTH-1:0]   b_act_q;     // active weight
  logic signed [DIN_WIDTH-1:0]   b_use_w;     // weight used by the multiplier now
  logic signed [2*DIN_WIDTH-1:0] prod_w;
  logic signed [ACC_WIDTH-1:0]   prod_ext_w;  // product sign-extended to ACC_WIDTH
  logic signed [ACC_WIDTH-1:0]   sum_w;

  // In the swap cycle the inactive weight is used at once (old value, even when
  // ld_i is also high: the load only takes effect at the clock edge).
  assign b_use_w    = swap_i ? b_inact_q : b_act_q;
  assign prod_w     = a_i * b_use_w;
  // Size cast of a signed value sign-extends (widening only, no bits are lost).
  assign prod_ext_w = ACC_WIDTH'(prod_w);
  assign sum_w      = c_i + prod_ext_w;

  // One always_ff for all state: data, strobes and the three B registers.
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      a_q_o     <= '0;
      b_q_o     <= '0;
      c_q_o     <= '0;
      ld_q_o    <= 1'b0;
      swap_q_o  <= 1'b0;
      b_inact_q <= '0;
      b_act_q   <= '0;
    end else begin
      a_q_o    <= a_i;
      b_q_o    <= b_i;
      c_q_o    <= sum_w;
      ld_q_o   <= ld_i;
      swap_q_o <= swap_i;
      b_act_q  <= b_use_w;
      if (ld_i) begin
        b_inact_q <= b_i;
      end
    end
  end

endmodule

`default_nettype wire
