# rtl/ - your RTL

This directory is for your own implementation of the design. It holds one shell for each stage.
A shell has the final ports. The outputs are tied to 0, so the testbench compiles and fails until you write the body.
The AI reference implementation is in `../src/` (PRD D23). Do not read it first if you want a blind attempt.

| Shell | Stage | Filelist | Test command | Contract |
|---|---|---|---|---|
| `pe.sv` | M1, PE (v2, PRD D24) | `../etc/rtl_pe.f` | `make -C sim SIM=vcs TARGET=pe IMPL=rtl` | RA-PE-11 (ports), RA-PE-12 (behaviour) |

Rules for a fair comparison:
- The testbench is the same for both implementations: `tb/pe/pe_tb.sv`. Do not change it for your RTL.
- Add new files to the filelist of the stage (leaf modules first).
- The module names, parameters and ports must match the spec.
- `SIM=xrun` also works.

## PE contract (M1, v2)

Source: `../doc/spec/systolic_array_rtl_and_verification_requirement.md`, RA-PE-05, RA-PE-11, RA-PE-12.

```
module pe #(parameter int unsigned DIN_WIDTH = 8, parameter int unsigned ACC_WIDTH = 24) (
  input  wire                         clk, rst_n,      // rst_n: async assert, active low
  input  wire                         ld_i, swap_i,
  input  wire signed [DIN_WIDTH-1:0]  a_i, b_i,
  input  wire signed [ACC_WIDTH-1:0]  c_i,
  output logic                        ld_q_o, swap_q_o,
  output logic signed [DIN_WIDTH-1:0] a_q_o, b_q_o,
  output logic signed [ACC_WIDTH-1:0] c_q_o
);
```

Behaviour: `a_q_o`, `b_q_o`, `swap_q_o`, `ld_q_o` are the inputs one cycle later.
The inactive register I takes `b_i` when `ld_i` is high.
The weight W is the old value of I when `swap_i` is high, and stays the same otherwise.
`c_q_o` is `c_i + a_i x W` one cycle later. Reset clears everything, including I and W, at once.

Style and quality rules: `../AGENTS.md`, section "RTL conventions".
