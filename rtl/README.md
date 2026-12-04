# rtl/ - your RTL

This directory is for your own implementation of the design. It holds one shell for each stage.
A shell has the final ports. The outputs are tied to 0, so the testbench compiles and fails until you write the body.
The AI reference implementation is in `../src/` (PRD D23). Do not read it first if you want a blind attempt.

| Shell | Stage | Filelist | Test command | Contract |
|---|---|---|---|---|
| `pe.sv` | M1, PE (v2, PRD D24) | `../etc/rtl_pe.f` | `make -C sim SIM=vcs TARGET=pe IMPL=rtl` | RA-PE-11 (ports), RA-PE-12 (behaviour) |
| `systolic_array.sv` | M2, N x N array | `../etc/rtl_sa.f` | `make -C sim SIM=vcs TARGET=sa IMPL=rtl` | RA-IF-01 (ports), RA-AR-01 (timing) |
| `out_deskew.sv` | M3, column de-skew | `../etc/rtl_ds.f` | `make -C sim SIM=vcs TARGET=ds IMPL=rtl` | RA-DS-01 |
| `sat_out.sv` | M3, saturation | `../etc/rtl_sat.f` | `make -C sim SIM=vcs TARGET=sat IMPL=rtl` | RA-SAT-01 |
| `out_acc.sv` | M3, tile accumulator | `../etc/rtl_acc.f` | `make -C sim SIM=vcs TARGET=acc IMPL=rtl` | RA-ACC-01 |
| `async_fifo.sv` | M4, dual-clock FIFO | `../etc/rtl_fifo.f` | `make -C sim SIM=vcs TARGET=fifo IMPL=rtl` | RD-AF-01 |
| `rst_sync.sv` | M4, reset synchroniser | `../etc/rtl_rsync.f` | `make -C sim SIM=vcs TARGET=rsync IMPL=rtl` | RD-RS-01 |
| `sa_core.sv` | M3, tiled core | `../etc/rtl_core.f` | `make -C sim SIM=vcs TARGET=core IMPL=rtl` | RA-CORE-01 |
| `systolic_array.sv` | M2, N x N array | `../etc/rtl_sa.f` | `make -C sim SIM=vcs TARGET=sa IMPL=rtl` | RA-IF-01 (ports), RA-AR-01 (timing) |

Rules for a fair comparison:
- The testbenches are the same for both implementations (`tb/*/`). Do not change them for your RTL.
- Good order: `sat_out`, `out_deskew`, `out_acc` (small, one clear contract each), then `pe`, `systolic_array`, then `sa_core`. `rtl_core.f` lists all files.
- Add new files to the filelist of the stage (leaf modules first). `rtl_sa.f` already lists `rtl/pe.sv` and `rtl/systolic_array.sv`.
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

## Array contract (M2)

See the header of `systolic_array.sv` and RA-AR-01. Short form: T is the cycle `in_valid` rises (first B row).
B_p[k][c] on `b_din[c]` at T + p*N + (N-1-k) + c. A_p[i][k] on `a_din[k]` at T + N + p*N + i + k.
`c_dout[c]` of C[i][c] at T + 2N + p*N + i + c. `out_valid` at T + 4N - 2 + p*N.

Style and quality rules: `../AGENTS.md`, section "RTL conventions".
