//=============================================================================
// sa_core.sv -- tiled matrix core                                      [SHELL]
//-----------------------------------------------------------------------------
// Shell: the ports are final, the behaviour is NOT written. The outputs are tied
// to 0, so the testbench compiles and FAILS until you write the design. Use your own
// systolic_array, out_deskew, out_acc and sat_out inside.
//
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-CORE-01 (PRD D5, D26, D27)
// Test           : make -C sim SIM=vcs TARGET=core IMPL=rtl   (tb/sa_core/core_tb.sv)
// Clock / reset  : clk. rst_n active low, asynchronous assert.
//
// What it does: one matrix pair A x B for any M is a list of tile passes (each an N x N
// tile, RA-FN-13). The core adds the tile passes of a pair, de-skews the rows and
// saturates them to 2 x DIN_WIDTH.
//   LOOPBACK_EN = 1: the array output of a pass goes back to c_din for the next pass
//                    (no delay buffer: RA-FN-33). The first pass of a pair gets c_din = 0.
//   LOOPBACK_EN = 0: c_din is 0. out_acc adds the passes after the de-skew.
//   Both modes give the same output.
//
// Ports
//   in_valid, a_din[], b_din[]  as the array (RA-AR-01). The array c_din is made inside.
//   tile_first_i  one-cycle strobe in the cycle of the first A row at PE(0,0) of the FIRST
//                 tile pass of a pair. That cycle is T + N + p*N for pass p.
//   tile_last_i   same, for the LAST pass of a pair. A pair with one pass has both strobes
//                 in the same cycle.
//   row_o[c]      row of C, 2 x DIN_WIDTH bits, signed, saturated.
//   row_valid_o   high while row_o is a row of C.
//
// Contract (RA-CORE-01). S = cycle of the first A row of the LAST pass of a pair.
//   Row i of C is on row_o at cycle S + 2N + i, with row_valid_o high (N cycles in a row).
//   C[i][c] = saturate( sum over the passes of the pair, and over k, of A_t[i][k]*B_t[k][c] ).
//   Every other cycle: row_o = 0 and row_valid_o = 0.
//
// Hints (not required): tile strobes become N-cycle windows. For column c the loop-back
// select is the first-pass window delayed by c. The windows delayed by 2N-1 cycles meet the
// de-skewed rows. Do not saturate the passes that go back to c_din.
//
// Parameters: DIN_WIDTH, N, M_MAX (sets ACC_WIDTH), LOOPBACK_EN (default 1). Do not override ACC_WIDTH.
//=============================================================================
`default_nettype none

module sa_core #(
    parameter int unsigned DIN_WIDTH   = 8,
    parameter int unsigned N           = 4,
    parameter int unsigned M_MAX       = 256,
    parameter bit          LOOPBACK_EN = 1'b1,
    parameter int unsigned ACC_WIDTH   = 2 * DIN_WIDTH + $unsigned($clog2(M_MAX)) + 1
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         in_valid,
    input  wire                         tile_first_i,
    input  wire                         tile_last_i,
    input  wire signed [DIN_WIDTH-1:0]  a_din [0:N-1],
    input  wire signed [DIN_WIDTH-1:0]  b_din [0:N-1],
    output logic signed [2*DIN_WIDTH-1:0] row_o [0:N-1],
    output logic                        row_valid_o
);

  // TODO: write the design here. Remove the tie-offs below when done.
  for (genvar c = 0; c < N; c++) begin : g_tie
    assign row_o[c] = '0;
  end
  assign row_valid_o = 1'b0;

endmodule

`default_nettype wire
