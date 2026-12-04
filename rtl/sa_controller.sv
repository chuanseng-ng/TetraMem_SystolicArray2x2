//=============================================================================
// sa_controller.sv -- [SHELL] ports are final, behaviour is NOT written
//-----------------------------------------------------------------------------
// All outputs are tied to 0, so the testbench compiles and FAILS until you write the design.
// Spec : doc/spec/sub_sys_rtl_design_requirements.md, RD-CTL-01..09, RD-THR-01, RD-CTC-01 (PRD D29)
// Test : make -C sim SIM=vcs TARGET=sys IMPL=rtl   (tb/sub_sys/sys_tb.sv, whole sub-system)
//        All modules of etc/rtl_sys.f must exist. Use the reference in src/ for the others
//        by editing etc/rtl_sys.f while you work on one module.
// Contract: Launch rule: words available >= M, in-flight < MAX_INFLIGHT, out_free >= N*(in-flight+1). No gap inside a pair. Pair = ceil(M/N)*N words (zero pad). Tags aligned one cycle after the read. Back to back only in the cycle of the last word, else wait N cycles.
//           The full port description is in the header of src/sa_controller.sv.
//=============================================================================
`default_nettype none

module sa_controller #(
    parameter int unsigned N            = 4,
    parameter int unsigned IN_CW        = 8,
    parameter int unsigned OUT_CW       = 6,
    parameter int unsigned MAX_INFLIGHT = 8
) (
    input  wire                      clk,
    input  wire                      rst_n,
    input  wire [7:0]                m_minus_one_i,
    input  wire [IN_CW-1:0]          in_count_i,
    input  wire [OUT_CW-1:0]         out_free_i,
    input  wire                      pair_done_i,
    output logic                     rd_en_o,
    output logic                     sv_o,
    output logic                     pad_o,
    output logic [$clog2(N)-1:0]     lane_o,
    output logic                     first_o,
    output logic                     lastt_o
);

  // TODO: write the design here. Remove the tie-offs below when done.
  assign rd_en_o = '0;
  assign sv_o = '0;
  assign pad_o = '0;
  assign lane_o = '0;
  assign first_o = '0;
  assign lastt_o = '0;

endmodule

`default_nettype wire
