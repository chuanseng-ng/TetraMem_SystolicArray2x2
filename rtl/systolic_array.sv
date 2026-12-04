//=============================================================================
// systolic_array.sv -- N x N weight-stationary systolic array        [SHELL]
//-----------------------------------------------------------------------------
// This file is a shell: the ports are final, the behaviour is NOT written yet.
// All outputs are tied to 0, so the testbench compiles and FAILS until you
// write the design. Replace the body between the TODO markers. Use your own
// rtl/pe.sv (PE contract RA-PE-11, RA-PE-12) for the mesh.
//
// Spec           : doc/spec/systolic_array_rtl_and_verification_requirement.md
//                  RA-IF-01, RA-FN-12, RA-CT-01..03, RA-AR-01 (cycle-accurate
//                  contract, checked by tb/systolic_array/sa_tb.sv)
// Test           : make -C sim SIM=vcs TARGET=sa IMPL=rtl
// Clock / reset  : clk. rst_n is active low, asynchronous assert. The release
//                  is synchronous to clk (done outside).
//
// Ports
//   in_valid  level. High from the first B preload row of a burst to the last
//             A row of the burst. No gap inside a burst. It must be low for at
//             least one cycle between two bursts.
//   a_din[r]  A element for PE row r, already skewed by r cycles (signed).
//   b_din[c]  B preload element for PE column c, already skewed by c cycles
//             (signed). The bottom row of a tile enters first.
//   c_din[c]  partial sum added at the top of column c (signed, ACC_WIDTH).
//   c_dout[c] exact result of column c (signed, ACC_WIDTH). It is 0 in every
//             cycle that has no valid C element. No saturation here (PRD D26).
//   out_valid high in the cycle of C[N-1][N-1] of each tile pass.
//
// Timing (RA-AR-01). T = the first cycle of a burst (in_valid rises).
// For tile pass p = 0, 1, ... and i, k, c in 0 .. N-1:
//   B_p[k][c]  is on b_din[c]  at cycle T + p*N + (N-1-k) + c
//   A_p[i][k]  is on a_din[k]  at cycle T + N + p*N + i + k
//   X_p[i][c]  is on c_din[c]  at cycle T + N + p*N + i + c   (added to the sum)
//   c_dout[c] = X_p[i][c] + sum over k of A_p[i][k] * B_p[k][c]
//                              at cycle T + 2N + p*N + i + c
//   out_valid  is high at cycle T + 4N - 2 + p*N
//   Every other cycle: c_dout[c] = 0 and out_valid = 0.
//   in_valid is high for N + P*N cycles (P tile passes), starting at T.
//   Data on a_din, b_din and c_din in other cycles is ignored (any value).
//   Check: N = 2, T = 0: out_valid at cycles 6 and 8 (RA-TM-01).
//
// Hints (not required): count the cycles of in_valid modulo N. A load strobe
// for the PE column capture at phase N-1, a swap strobe at phase 0 after the
// first N cycles. The swap strobe for row r is the row-0 strobe delayed by r
// cycles. The valid window of column c is N + c cycles after the A rows.
//
// Parameters
//   DIN_WIDTH  width of a, b.        N      PE rows and columns (2 or more).
//   M_MAX      largest M. Sets ACC_WIDTH. ACC_WIDTH = 2*DIN_WIDTH + clog2(M_MAX) + 1.
//
// Rules: AGENTS.md "RTL conventions".
//=============================================================================
`default_nettype none

module systolic_array #(
    parameter int unsigned DIN_WIDTH = 8,
    parameter int unsigned N         = 4,
    parameter int unsigned M_MAX     = 256,
    // Do not override ACC_WIDTH.
    parameter int unsigned ACC_WIDTH = 2 * DIN_WIDTH + $unsigned($clog2(M_MAX)) + 1
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         in_valid,
    input  wire signed [DIN_WIDTH-1:0]  a_din  [0:N-1],
    input  wire signed [DIN_WIDTH-1:0]  b_din  [0:N-1],
    input  wire signed [ACC_WIDTH-1:0]  c_din  [0:N-1],
    output logic signed [ACC_WIDTH-1:0] c_dout [N-1:0],
    output logic                        out_valid
);

  // TODO: control (counter, strobes, valid pipelines), the N x N mesh of your
  //       pe, and the output gating.

  // TODO: remove the tie-offs below when done.
  for (genvar c = 0; c < N; c++) begin : g_tie
    assign c_dout[c] = '0;
  end
  assign out_valid = 1'b0;

endmodule

`default_nettype wire
