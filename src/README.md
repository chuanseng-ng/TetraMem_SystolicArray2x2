# src/ - AI reference implementation

Written by the AI assistant (PRD D23). Do not edit it to match your own RTL.
Filelists: `../etc/src_pe.f`, `../etc/src_sa.f`. Run: `make -C sim SIM=vcs TARGET=pe` or `TARGET=sa` (`IMPL=src` is the default).

| File | Milestone | Role |
|---|---|---|
| `pe.sv` | M1 (done, v2) | PE with load strobe and double-buffered B. Contract: RA-PE-11 and RA-PE-12. Micro-architecture: RA-PE-10 |
| `async_fifo.sv`, `rst_sync.sv` | M4 (done) | Dual-clock FIFO (registered read, counts) and reset synchroniser. Contracts RD-AF-01, RD-RS-01 |
| `out_deskew.sv`, `sat_out.sv`, `out_acc.sv` | M3 (done) | Small blocks of the core. Contracts RA-DS-01, RA-SAT-01, RA-ACC-01 |
| `sa_core.sv` | M3 (done) | Array + loop-back mux + de-skew + sum + saturate. Contract RA-CORE-01 |
| `systolic_array.sv` | M2 (done) | N x N array. Contract: RA-AR-01. Control: counter, strobes, valid pipelines |

Your own RTL goes in `../rtl/` (filelists `../etc/rtl_pe.f`, `../etc/rtl_sa.f`). Both run the same testbench.
