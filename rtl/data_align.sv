//=============================================================================
// data_align.sv -- [SHELL] ports are final, behaviour is NOT written
//-----------------------------------------------------------------------------
// All outputs are tied to 0, so the testbench compiles and FAILS until you write the design.
// Spec : doc/spec/sub_sys_rtl_design_requirements.md, RD-ALN-01..04, RD-AL-01 (PRD D29)
// Test : make -C sim SIM=vcs TARGET=sys IMPL=rtl   (tb/sub_sys/sys_tb.sv, whole sub-system)
//        All modules of etc/rtl_sys.f must exist. Use the reference in src/ for the others
//        by editing etc/rtl_sys.f while you work on one module.
// Contract: See src/data_align.sv header for the timing contract (RD-AL-01): U = first word cycle, T = U+N. b_dout[c] at T+p*N+(N-1-k)+c, a_dout[k] at T+N+p*N+i+k, tile strobes at T+N+p*N, in_valid_o high T..T+N+W-1. sv_i low for N+1 cycles or more between bursts.
//           The full port description is in the header of src/data_align.sv.
//=============================================================================
`default_nettype none

module data_align #(
    parameter int unsigned DIN_WIDTH = 8,
    parameter int unsigned N         = 4,
    parameter int unsigned BUS_WIDTH = 2 * DIN_WIDTH * N
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         sv_i,
    input  wire [BUS_WIDTH-1:0]         word_i,
    input  wire [$clog2(N)-1:0]         lane_i,
    input  wire                         first_i,
    input  wire                         lastt_i,
    output logic                        in_valid_o,
    output logic signed [DIN_WIDTH-1:0] a_dout [0:N-1],
    output logic signed [DIN_WIDTH-1:0] b_dout [0:N-1],
    output logic                        tile_first_o,
    output logic                        tile_last_o
);

  // TODO: write the design here. Remove the tie-offs below when done.
  assign in_valid_o = '0;
  for (genvar g = 0; g < $size(a_dout); g++) begin : g_a_dout
    assign a_dout[g] = '0;
  end
  for (genvar g = 0; g < $size(b_dout); g++) begin : g_b_dout
    assign b_dout[g] = '0;
  end
  assign tile_first_o = '0;
  assign tile_last_o = '0;

endmodule

`default_nettype wire
