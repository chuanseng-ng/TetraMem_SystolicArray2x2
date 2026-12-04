# TetraMem_SystolicArray2x2

A parameterised weight-stationary systolic matrix-multiply sub-system (`sub_sys`), grown from a
2x2 interview design. The PE keeps a double-buffered B (weight) element.

Status: M0 (restructure) merged. M1 (PE with double-buffered B) done on branch `m1/pe-double-buffer`. See `doc/PRD.md` for the plan.

## Where to look

| Need | File |
|---|---|
| Why and for whom | `doc/MRD.md` |
| Decisions, open items, roadmap | `doc/PRD.md` |
| Requirements (REQ/RD/RA/VR/VA IDs) | `doc/spec/` |
| Original assignment, lab, design report | `doc/ref/` |
| Original 2x2 design and tests | `legacy/systolic2x2/` (see its README for known issues) |
| New design | `src/` (AI reference RTL: `pe`, `systolic_array`, `out_deskew`, `sat_out`, `out_acc`, `sa_core`, `async_fifo`, `rst_sync`), `rtl/` (your RTL: shells), `tb/` (same tests for both) |
| Agent / contributor rules | `AGENTS.md` |

## Quick start

```sh
make -C sim SIM=vcs  TB=1     # run the legacy 2x2 testbench 1 (TB=1|2|3)
make -C sim SIM=xrun TB=1
make -C sim lint TB=1         # slang
make -C sim SIM=vcs TARGET=pe             # PE test on src/ (reference RTL)
make -C sim SIM=vcs TARGET=sa             # array test on src/
make -C sim SIM=vcs TARGET=core           # M3 core test on src/ (also TARGET=ds, sat, acc)
make -C sim SIM=vcs TARGET=fifo           # M4 FIFO test on src/ (also TARGET=rsync)
make -C sim SIM=vcs TARGET=sa IMPL=rtl    # same test on rtl/ (your RTL). Works for every TARGET
```

`SIM` has no default. Outputs go to `sim/work/` (git-ignored).
