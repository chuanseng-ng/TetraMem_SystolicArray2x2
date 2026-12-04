# src/ - AI reference implementation

Written by the AI assistant (PRD D23). Do not edit it to match your own RTL.
Filelist: `../etc/src_pe.f`. Run: `make -C sim SIM=vcs TARGET=pe` (`IMPL=src` is the default).

| File | Milestone | Role |
|---|---|---|
| `pe.sv` | M1 (done, v2) | PE with load strobe and double-buffered B. Contract: RA-PE-11 and RA-PE-12. Micro-architecture: RA-PE-10 |

Your own RTL goes in `../rtl/` (filelist `../etc/rtl_pe.f`). Both run the same testbench.
