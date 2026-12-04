//=============================================================================
// pe.sv -- weight-stationary processing element, double-buffered B   [SHELL v2]
//-----------------------------------------------------------------------------
// This file is a shell: the ports are final (PRD D24), the behaviour is NOT
// written yet. All outputs are tied to 0, so the testbench compiles and FAILS
// until you write the design. Replace the body between the TODO markers.
//
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-PE-01..12 (contract: RA-PE-11 ports, RA-PE-12 behaviour)
// Test           : make -C sim SIM=vcs TARGET=pe IMPL=rtl   (tb/pe/pe_tb.sv)
// Clock / reset  : clk. rst_n is active low. Asynchronous assert.
//                  The release is synchronous to clk (done outside the PE).
// Latency        : 1 cycle on every output.
//
// Ports
//   ld_i      load strobe. When high, the INACTIVE weight register takes b_i.
//   swap_i    swap strobe, high in the cycle of the FIRST A element of a new
//             tile at this PE. The multiply of that cycle already uses the
//             inactive weight, and the active register takes it.
//   a_i       A element from the left (signed).
//   b_i       B preload element from the PE above (signed).
//   c_i       partial sum from the PE above (signed, ACC_WIDTH bits).
//   ld_q_o    ld_i one cycle later    (to the PE on the right).
//   swap_q_o  swap_i one cycle later  (to the PE on the right).
//   a_q_o     a_i one cycle later     (to the PE on the right).
//   b_q_o     b_i one cycle later     (to the PE below). Forward stage, always
//             loads (no enable).
//   c_q_o     c_i + a_i * W, one cycle later (to the PE below).
//
// Behaviour (RA-PE-12). Three B registers: forward (b_q_o), inactive (I),
// active (W). At each rising edge of clk with rst_n high:
//   1. a_q_o, b_q_o, swap_q_o and ld_q_o take a_i, b_i, swap_i and ld_i.
//   2. The weight W of this cycle:
//        swap_i high -> W is the value of I in this cycle (before the edge).
//        swap_i low  -> W is the weight of the previous cycle.
//   3. c_q_o takes c_i + a_i * W. Exact and signed. No saturation.
//   4. If ld_i is high, I takes b_i. (If ld_i and swap_i are both high, step 2
//      uses the OLD I, then I takes b_i.)
//   With rst_n low: all outputs are 0 at once (no clock edge). I is 0. W is 0.
//   A weight of 0 must load like any other weight. The PE has no valid input.
//
// Parameters
//   DIN_WIDTH  width of a, b (testbench uses 4, 8 and 16).
//   ACC_WIDTH  width of c. ACC_WIDTH = 2*DIN_WIDTH + clog2(M_MAX) + 1. The
//              testbench uses 9, 24 and 40. The sum must not wrap for legal
//              inputs.
//
// Rules: AGENTS.md "RTL conventions" (always_ff, non-blocking, logic signed,
//        default_nettype none, named ports).
//=============================================================================
`default_nettype none

module pe #(
    parameter int unsigned DIN_WIDTH = 8,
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

  // TODO: parameter checks (translate_off / $fatal), internal signals.

  // TODO: write the design here. Remove the tie-offs below when done.
  assign ld_q_o   = 1'b0;
  assign swap_q_o = 1'b0;
  assign a_q_o    = '0;
  assign b_q_o    = '0;
  assign c_q_o    = '0;

endmodule

`default_nettype wire
