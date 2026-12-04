//=============================================================================
// sub_sys.sv -- matrix multiplication sub-system (top level)
//-----------------------------------------------------------------------------
// Purpose        : C = A x B from a stream of data. A is N x M, B is M x N, C is N x N, M from
//                  1 to M_MAX. One input word holds column k of A and row k of B. One output
//                  word holds one row of C (element 0 at the LSB). Results come in the order of
//                  the input pairs (RD-IF-01 .. RD-QA-09).
// Spec           : doc/spec/sub_sys_spec_requirements.md, sub_sys_rtl_design_requirements.md
//                  (PRD D29)
// Clocks / reset : sys_clk (bus side) and sr_clk (array side) are independent. rst_n is active
//                  low, asynchronous assert. It is released synchronously in each domain by a
//                  reset synchroniser (RD-RST-01).
// Data           : din[N*DIN_WIDTH-1:0] = A column (element i at [i*DIN_WIDTH +: DIN_WIDTH]),
//                  din[BUS_WIDTH-1:N*DIN_WIDTH] = B row (element c at [N*DIN_WIDTH + c*DIN_WIDTH +: ..]).
//                  dout element c at [c*2*DIN_WIDTH +: 2*DIN_WIDTH], signed, saturated.
//                  dout is valid one sys_clk cycle after rd_fifo (REQ-RD-01).
// M_minus_one    : quasi-static. Synchronised into sr_clk and copied at launch. Keep it stable
//                  until the first output word of the pair (Rule A, RD-M-03).
// Throughput     : one pair every ceil(M/N) x N sr_clk cycles in a steady stream (RD-THR-01).
// Latency        : from the cycle the controller reads the last word to the cycle the last row
//                  is written to the output FIFO: 4N + 1 cycles of sr_clk (RD-LAT-01).
//=============================================================================
`default_nettype none

module sub_sys #(
    parameter int unsigned DIN_WIDTH      = 8,
    parameter int unsigned N              = 4,
    parameter int unsigned BUS_WIDTH      = 2 * DIN_WIDTH * N,
    parameter int unsigned IN_FIFO_DEPTH  = 128,
    // MAX_INFLIGHT >= ceil((4N + 1) / N) + 1 = 6 (RD-LAT-04).
    parameter int unsigned MAX_INFLIGHT   = 8,
    parameter int unsigned OUT_FIFO_DEPTH = 1 << $clog2(N * MAX_INFLIGHT),
    parameter bit          LOOPBACK_EN    = 1'b1
) (
    input  wire                  rst_n,
    input  wire                  sys_clk,
    input  wire                  sr_clk,
    input  wire [7:0]            M_minus_one,
    input  wire [BUS_WIDTH-1:0]  din,
    input  wire                  wr_fifo,
    input  wire                  rd_fifo,
    output logic                 in_fifo_full,
    output logic [BUS_WIDTH-1:0] dout,
    output logic                 out_fifo_empty
);

  localparam int unsigned M_MAX  = (IN_FIFO_DEPTH < 256) ? IN_FIFO_DEPTH : 256;
  localparam int unsigned IN_CW  = $clog2(IN_FIFO_DEPTH) + 1;
  localparam int unsigned OUT_CW = $clog2(OUT_FIFO_DEPTH) + 1;
  localparam int unsigned OW     = 2 * DIN_WIDTH;
  localparam int unsigned LW     = $clog2(N);

  // synthesis translate_off
  initial begin
    if (BUS_WIDTH != 2 * DIN_WIDTH * N) begin
      $fatal(1, "sub_sys: BUS_WIDTH must be 2*DIN_WIDTH*N (got %0d)", BUS_WIDTH);
    end
    if (OUT_FIFO_DEPTH < N * MAX_INFLIGHT) begin
      $fatal(1, "sub_sys: OUT_FIFO_DEPTH must be at least N*MAX_INFLIGHT (got %0d)", OUT_FIFO_DEPTH);
    end
  end
  // synthesis translate_on

  // ---------------------------------------------------------------- resets
  logic sys_rst_n;
  logic sr_rst_n;

  rst_sync #(.STAGES(2)) u_rst_sys (.clk(sys_clk), .arst_n_i(rst_n), .rst_n_o(sys_rst_n));
  rst_sync #(.STAGES(2)) u_rst_sr  (.clk(sr_clk),  .arst_n_i(rst_n), .rst_n_o(sr_rst_n));

  // ---------------------------------------------------------------- M_minus_one into sr_clk
  // Quasi-static input: a 2-flop synchroniser for each bit (RD-M-05). The controller uses the
  // value only at launch, and the testbench keeps it stable (Rule A).
  (* ASYNC_REG = "TRUE" *) logic [7:0] m_sync1_q;
  (* ASYNC_REG = "TRUE" *) logic [7:0] m_sync_q;

  always_ff @(posedge sr_clk or negedge sr_rst_n) begin
    if (!sr_rst_n) begin
      m_sync1_q <= '0;
      m_sync_q  <= '0;
    end else begin
      m_sync1_q <= M_minus_one;
      m_sync_q  <= m_sync1_q;
    end
  end

  // ---------------------------------------------------------------- input FIFO
  logic [BUS_WIDTH-1:0] in_rdata_w;
  logic [IN_CW-1:0]     in_count_w;
  logic                 ctl_rd_en_w;

  async_fifo #(.WIDTH(BUS_WIDTH), .DEPTH(IN_FIFO_DEPTH)) u_in_fifo (
      .wr_clk    (sys_clk),
      .wr_rst_n  (sys_rst_n),
      .wr_en_i   (wr_fifo),
      .wr_data_i (din),
      .wr_full_o (in_fifo_full),
      .wr_free_o (),
      .rd_clk    (sr_clk),
      .rd_rst_n  (sr_rst_n),
      .rd_en_i   (ctl_rd_en_w),
      .rd_data_o (in_rdata_w),
      .rd_empty_o(),
      .rd_count_o(in_count_w)
  );

  // ---------------------------------------------------------------- controller
  logic              sv_w, pad_w, first_w, lastt_w;
  logic [LW-1:0]     lane_w;
  logic [OUT_CW-1:0] out_free_w;
  logic              pair_done_w;

  sa_controller #(
      .N           (N),
      .IN_CW       (IN_CW),
      .OUT_CW      (OUT_CW),
      .MAX_INFLIGHT(MAX_INFLIGHT)
  ) u_ctrl (
      .clk          (sr_clk),
      .rst_n        (sr_rst_n),
      .m_minus_one_i(m_sync_q),
      .in_count_i   (in_count_w),
      .out_free_i   (out_free_w),
      .pair_done_i  (pair_done_w),
      .rd_en_o      (ctl_rd_en_w),
      .sv_o         (sv_w),
      .pad_o        (pad_w),
      .lane_o       (lane_w),
      .first_o      (first_w),
      .lastt_o      (lastt_w)
  );

  // ---------------------------------------------------------------- alignment and core
  logic [BUS_WIDTH-1:0]        word_w;
  logic                        iv_w, tf_w, tl_w;
  logic signed [DIN_WIDTH-1:0] a_w [0:N-1];
  logic signed [DIN_WIDTH-1:0] b_w [0:N-1];
  logic signed [OW-1:0]        row_w [0:N-1];
  logic                        row_valid_w;

  // Zero-pad words are forced to 0 (RD-DAT-04).
  assign word_w = pad_w ? '0 : in_rdata_w;

  data_align #(.DIN_WIDTH(DIN_WIDTH), .N(N), .BUS_WIDTH(BUS_WIDTH)) u_align (
      .clk         (sr_clk),
      .rst_n       (sr_rst_n),
      .sv_i        (sv_w),
      .word_i      (word_w),
      .lane_i      (lane_w),
      .first_i     (first_w),
      .lastt_i     (lastt_w),
      .in_valid_o  (iv_w),
      .a_dout      (a_w),
      .b_dout      (b_w),
      .tile_first_o(tf_w),
      .tile_last_o (tl_w)
  );

  sa_core #(
      .DIN_WIDTH  (DIN_WIDTH),
      .N          (N),
      .M_MAX      (M_MAX),
      .LOOPBACK_EN(LOOPBACK_EN)
  ) u_core (
      .clk         (sr_clk),
      .rst_n       (sr_rst_n),
      .in_valid    (iv_w),
      .tile_first_i(tf_w),
      .tile_last_i (tl_w),
      .a_din       (a_w),
      .b_din       (b_w),
      .row_o       (row_w),
      .row_valid_o (row_valid_w)
  );

  // ---------------------------------------------------------------- output
  logic [BUS_WIDTH-1:0]  row_word_w;
  logic [LW:0]           rowcnt_q;

  for (genvar c = 0; c < N; c++) begin : g_pack
    assign row_word_w[c*OW +: OW] = $unsigned(row_w[c]);
  end

  assign pair_done_w = row_valid_w & (rowcnt_q == (LW + 1)'(N - 1));

  always_ff @(posedge sr_clk or negedge sr_rst_n) begin
    if (!sr_rst_n) begin
      rowcnt_q <= '0;
    end else if (row_valid_w) begin
      rowcnt_q <= (rowcnt_q == (LW + 1)'(N - 1)) ? '0 : rowcnt_q + 1'b1;
    end
  end

  async_fifo #(.WIDTH(BUS_WIDTH), .DEPTH(OUT_FIFO_DEPTH)) u_out_fifo (
      .wr_clk    (sr_clk),
      .wr_rst_n  (sr_rst_n),
      .wr_en_i   (row_valid_w),
      .wr_data_i (row_word_w),
      .wr_full_o (),
      .wr_free_o (out_free_w),
      .rd_clk    (sys_clk),
      .rd_rst_n  (sys_rst_n),
      .rd_en_i   (rd_fifo),
      .rd_data_o (dout),
      .rd_empty_o(out_fifo_empty),
      .rd_count_o()
  );

endmodule

`default_nettype wire
