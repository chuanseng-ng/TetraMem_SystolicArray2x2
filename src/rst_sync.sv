//=============================================================================
// rst_sync.sv -- reset synchroniser: asynchronous assert, synchronous release
//-----------------------------------------------------------------------------
// Purpose        : Make a clean reset for one clock domain from an asynchronous reset
//                  input. The reset asserts at once. It releases only on a clock edge,
//                  so the logic in the domain leaves reset in a safe way (RD-RST-01).
// Spec           : doc/spec/sub_sys_rtl_design_requirements.md
//                  RD-RST-01, RD-RS-01 (PRD D28)
// Contract       : arst_n_i low  -> rst_n_o low at once (no clock needed).
//                  arst_n_i high -> rst_n_o goes high at the STAGES-th rising edge of
//                  clk after arst_n_i went high, and not before.
// Review focus   : Reset / CDC (STAGES 2 or more, nothing between the flops).
//=============================================================================
`default_nettype none

module rst_sync #(
    parameter int unsigned STAGES = 2
) (
    input  wire  clk,
    input  wire  arst_n_i,
    output logic rst_n_o
);

  // synthesis translate_off
  initial begin
    if (STAGES < 2) begin
      $fatal(1, "rst_sync: STAGES must be 2 or more (got %0d)", STAGES);
    end
  end
  // synthesis translate_on

  (* ASYNC_REG = "TRUE" *) logic [STAGES-1:0] sync_q;

  always_ff @(posedge clk or negedge arst_n_i) begin
    if (!arst_n_i) begin
      sync_q <= '0;
    end else begin
      sync_q <= {sync_q[STAGES-2:0], 1'b1};
    end
  end

  assign rst_n_o = sync_q[STAGES-1];

endmodule

`default_nettype wire
