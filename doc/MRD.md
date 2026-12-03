# Market Requirements Document (MRD)

Project: TetraMem_SystolicArray2x2 -> parameterised weight-stationary systolic sub-system (`sub_sys`)
Status: v1.0, 2026-12-03. Owner: project owner. Next document: `PRD.md`.

## 1. Purpose

A portfolio / learning project. It starts from a TetraMem interview task (a 2x2 weight-stationary
systolic array with double-buffered weights) and grows it into a reusable, parameterised
matrix-multiply sub-system with clock-domain-safe streaming I/O. The aim is to show a complete
digital block flow: spec, RTL, verification, lint and CDC sign-off.

There is no commercial market. "Market" here means the audience and the need.

## 2. Audience

| Audience | What they need from the repo |
|---|---|
| Reviewers / interviewers | A clear spec-to-RTL-to-test story. Evidence the design is correct (self-checking tests, lint/CDC reports) |
| The project owner (future sessions) | A plan that can be resumed cold: decisions, open items, milestones (`PRD.md`) |
| AI coding agents (any tool) | One cross-tool instruction file (`AGENTS.md`) and stable requirement IDs |

## 3. Needs

| ID | Need | Why |
|---|---|---|
| MR-01 | Keep the original 2x2 design and its tests as a reference | Shows the starting point and gives a regression baseline |
| MR-02 | A parameterised N x N weight-stationary array. The PE keeps a **double-buffered B** storage element | Weight preload overlaps compute, so throughput is not halved (the core idea of the original task) |
| MR-03 | Matrices N x M and M x N with M >= N, giving an N x N result | The original task only covers 2x2 (Part 1) and 2x3 by 3x2 (Part 2) |
| MR-04 | A streaming sub-system: bus-width input, two independent clocks, FIFO decoupling | Realistic use of the array as a block in a chip |
| MR-05 | Signed arithmetic, no silent wrap (guard bits, saturate at the output) | Correct ML-style data handling |
| MR-06 | Self-checking verification with a reference model, coverage and corner cases | Evidence of correctness |
| MR-07 | Lint-clean RTL and CDC/RDC-clean clock crossings | Evidence of design quality |
| MR-08 | A path to a rectangular ROWS x COLS mesh | Future growth. Code must not block it (RA-PL-01..05) |

## 4. Success criteria

1. Every requirement ID in `doc/spec/` is either implemented and verified, or listed as a known limitation.
2. Reference-model scoreboard passes for N = 2, 3, 4, 8 and DIN_WIDTH = 8, 16, for the M range and clock ratios in the spec.
3. Steady-state throughput = one matrix pair per ceil(M/N)*N `sr_clk` cycles (PRD decision D2).
4. SpyGlass lint: no error. SpyGlass CDC/RDC: no unresolved path (RD-QA-07). Remaining warnings are listed with a reason.
5. The legacy 2x2 test data gives the same C as the new design when N=2 is configured (cross-check, milestone M2).
6. A new reader can find the plan, the decisions and the open items in two files (`PRD.md`, `AGENTS.md`).

## 5. Scope

In scope: `process element`, `systolic_array`, `out_acc`, dual-clock FIFOs, reset synchronisers,
controller, data alignment, output de-skew, `sub_sys`, testbenches, lint/CDC setup.

Out of scope (for now):

- Gemmini / Chipyard integration. The Berkeley lab (`doc/ref/berkeley_ee290_lab2_systolic.pdf`) is background only.
- A Gemmini-style `propagate` signal and weight reuse across matrix pairs (PRD D4).
- Output-stationary dataflow.
- Physical design, synthesis constraints, FPGA.
- ROWS x COLS mesh: planned as Phase 2 after Phase 1 passes.

## 6. Constraints

| Constraint | Detail |
|---|---|
| Language | Synthesisable SystemVerilog (RD-QA-01..06) |
| Simulators | Synopsys VCS and Cadence xrun. Both supported, no default |
| Static tools | `slang` for quick checks. SpyGlass for lint/CDC/RDC |
| Environment | ADI CAD Linux hosts. Tool paths and ADI-specific scripts are kept out of the published repo (`.gitignore`) |
| Confidentiality | `doc/ref/tetramem_systolic_array_assignment.pdf` is marked "TetraMem Confidential". See PRD open item O6 |

## 7. Risks

| Risk | Mitigation |
|---|---|
| The md specs were written for accumulating PEs, not weight-stationary | Specs revised 2026-12-03 and tracked in the PRD spec-delta table |
| Tiling, loop-back and the output accumulator interact with the skew/latency rules | Resolve open items O1-O3 before M3. Measure LAT in simulation |
| Legacy RTL is unsigned, fixed-size, and has no scoreboard | Treated as reference only. New RTL is written from the spec |
| A confidential file is already in git history | Owner decision (O6) |
