# src/ - AI reference implementation

Written by the AI assistant (PRD D23). Do not edit it to match your own RTL.
Filelists: `../etc/src_pe.f`, `../etc/src_sa.f`. Run: `make -C sim SIM=vcs TARGET=pe` or `TARGET=sa` (`IMPL=src` is the default).

| File | Milestone | Role |
|---|---|---|
| `pe.sv` | M1 (done, v2) | PE with load strobe and double-buffered B. Contract: RA-PE-11 and RA-PE-12. Micro-architecture: RA-PE-10 |
| `systolic_array.sv` | M2 (done) | N x N array. Contract: RA-AR-01. Control: counter, strobes, valid pipelines |

Your own RTL goes in `../rtl/` (filelists `../etc/rtl_pe.f`, `../etc/rtl_sa.f`). Both run the same testbench.
