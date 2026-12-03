# TetraMem_SystolicArray2x2

A parameterised weight-stationary systolic matrix-multiply sub-system (`sub_sys`), grown from a
2x2 interview design. The PE keeps a double-buffered B (weight) element.

Status: restructured (milestone M0). New RTL starts at M1. See `doc/PRD.md` for the plan.

## Where to look

| Need | File |
|---|---|
| Why and for whom | `doc/MRD.md` |
| Decisions, open items, roadmap | `doc/PRD.md` |
| Requirements (REQ/RD/RA/VR/VA IDs) | `doc/spec/` |
| Original assignment, lab, design report | `doc/ref/` |
| Original 2x2 design and tests | `legacy/systolic2x2/` (see its README for known issues) |
| New design / testbenches | `rtl/`, `tb/` (empty until M1) |
| Agent / contributor rules | `AGENTS.md` |

## Quick start

```sh
make -C sim SIM=vcs  TB=1     # run the legacy 2x2 testbench 1 (TB=1|2|3)
make -C sim SIM=xrun TB=1
make -C sim lint TB=1         # slang
```

`SIM` has no default. Outputs go to `sim/work/` (git-ignored).
