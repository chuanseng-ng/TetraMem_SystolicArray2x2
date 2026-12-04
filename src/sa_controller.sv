//=============================================================================
// sa_controller.sv -- pair launch control for sub_sys (sr_clk domain)
//-----------------------------------------------------------------------------
// Purpose        : Decides when to start a matrix pair, reads its M words from the input
//                  FIFO in consecutive cycles, adds zero-pad words up to a multiple of N,
//                  and keeps the pairs inside the limits of the FIFOs (RD-CTL-01..09).
// Spec           : doc/spec/sub_sys_rtl_design_requirements.md
//                  RD-CTL-01..09, RD-THR-01, RD-CTC-01 (PRD D29)
// Clock / reset  : clk (sr_clk). rst_n active low, asynchronous assert.
// Inputs         : m_minus_one_i  M - 1, already synchronised into this clock domain.
//                  in_count_i     words in the input FIFO (rd_count_o, never too high).
//                  out_free_i     free words of the output FIFO (wr_free_o, never too high).
//                  pair_done_i    one-cycle strobe: the last row of a pair was written.
// Outputs        : rd_en_o   read of the input FIFO (high for each REAL word, one cycle).
//                  The tags below are aligned with the data of the FIFO (registered read):
//                  they are valid in the cycle after the read, also for the pad words.
//                  sv_o      a word (real or pad) is presented.
//                  pad_o     the word is a zero-pad word. The data must be forced to 0.
//                  lane_o    word index modulo N.
//                  first_o   word 0 of a pair.
//                  lastt_o   first word of the last tile of the pair (lane 0).
// Rules          : launch only if (words available) >= M, in-flight pairs < MAX_INFLIGHT and
//                  out_free_i >= N x (in-flight + 1). No gap inside a pair. A pair has
//                  P x N words, P = ceil(M/N). Back to back: if the launch rule holds in the
//                  cycle of the last word, the next pair starts in the next cycle. Otherwise
//                  wait N cycles first (data_align needs in_valid low between bursts).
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

  localparam int unsigned MW = 9;                         // M is 1 .. 256
  localparam int unsigned WW = 10;                        // word index, up to 256 + N - 1
  localparam int unsigned LW = $clog2(N);
  localparam int unsigned CW = $clog2(N + 1);
  localparam int unsigned IW = $clog2(MAX_INFLIGHT + 1);
  localparam logic [WW-1:0] ONE_W = WW'(1'b1);

  // synthesis translate_off
  initial begin
    if (N < 2) begin
      $fatal(1, "sa_controller: N must be 2 or more (got %0d)", N);
    end
    if (MAX_INFLIGHT < 1) begin
      $fatal(1, "sa_controller: MAX_INFLIGHT must be 1 or more");
    end
  end
  // synthesis translate_on

  logic            busy_q;
  logic [WW-1:0]   widx_q;
  logic [LW-1:0]   lane_q;
  logic [MW-1:0]   m_q;
  logic [CW-1:0]   cd_q;
  logic [IW-1:0]   inflight_q;

  logic [MW-1:0]   m_new_w;
  logic            real_w;
  logic            last_w;
  logic            cond_w;
  logic            launch_w;
  logic [31:0]     avail_w;

  assign m_new_w = {1'b0, m_minus_one_i} + 9'd1;
  assign real_w  = busy_q & (widx_q < WW'(m_q));
  // Last word of the pair: index m-1 or later, and the last lane of the tile.
  assign last_w  = busy_q & (widx_q + ONE_W >= WW'(m_q)) & (lane_q == LW'(N - 1));
  assign avail_w = 32'(in_count_i) - (real_w ? 32'd1 : 32'd0);
  assign cond_w  = (avail_w >= 32'(m_new_w)) && (inflight_q < IW'(MAX_INFLIGHT)) &&
                   (32'(out_free_i) >= N * (32'(inflight_q) + 32'd1));
  assign launch_w = cond_w & ((~busy_q & (cd_q == '0)) | last_w);

  assign rd_en_o = real_w;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      busy_q     <= 1'b0;
      widx_q     <= '0;
      lane_q     <= '0;
      m_q        <= '0;
      cd_q       <= '0;
      inflight_q <= '0;
      sv_o       <= 1'b0;
      pad_o      <= 1'b0;
      lane_o     <= '0;
      first_o    <= 1'b0;
      lastt_o    <= 1'b0;
    end else begin
      // tags: one cycle after the issue, aligned with the registered FIFO read
      sv_o    <= busy_q;
      pad_o   <= busy_q & ~real_w;
      lane_o  <= lane_q;
      first_o <= busy_q & (widx_q == '0);
      lastt_o <= busy_q & (lane_q == '0) & (widx_q + WW'(N) >= WW'(m_q));

      inflight_q <= inflight_q + IW'(launch_w) - IW'(pair_done_i);

      if (launch_w) begin
        busy_q <= 1'b1;
        m_q    <= m_new_w;
        widx_q <= '0;
        lane_q <= '0;
      end else if (busy_q) begin
        if (last_w) begin
          busy_q <= 1'b0;
          cd_q   <= CW'(N);
        end else begin
          widx_q <= widx_q + ONE_W;
          lane_q <= (lane_q == LW'(N - 1)) ? '0 : lane_q + 1'b1;
        end
      end else if (cd_q != '0) begin
        cd_q <= cd_q - 1'b1;
      end
    end
  end

endmodule

`default_nettype wire
