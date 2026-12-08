# Product Requirements Document (PRD)

Project: weight-stationary systolic sub-system (`sub_sys`)
Status: v1.0, 2026-12-03 (milestone M0 done). Input: `MRD.md`. Requirement text: `spec/`.

This file is the entry point for a new session. Read it first, then `../AGENTS.md`.
It does not copy the requirements. It points to the IDs in `spec/` and records what is decided,
what is open, and what to build next.

## 1. Product definition

`sub_sys` multiplies matrices from a stream. A is N x M and B is M x N. C = A x B is N x N.
Default N = 4, DIN_WIDTH = 8 (signed), 16-bit signed result per element, saturated.

```
 sys_clk                       sr_clk                               sys_clk
 din,wr_fifo --> IN FIFO --> controller --> data_align --> N x N WS array --> de-skew
                                                   (c_din mux: 0 | loop-back)     |
                                                                            out_acc (LOOPBACK_EN=0 only)
                                                                                  |
 dout,rd_fifo <-- OUT FIFO <------------------------------------------------------+
```

- Array PE: signed multiply-accumulate with a **double-buffered B** element. One buffer is used for
  compute while the other receives the next B tile (RA-PE-*).
- A flows left to right. B tiles are preloaded top to bottom. Partial sums flow top to bottom.
- M > N: B is split into ceil(M/N) tiles of N x N (K tiling). The last tile is zero-padded.
- Tile sums are added either by a loop-back through `c_din` (`LOOPBACK_EN=1`) or by `out_acc` after de-skew (`LOOPBACK_EN=0`).
  Either way the final output is N x N.

### Block diagram (sub_sys)

```mermaid
flowchart LR
  subgraph SYS["sys_clk domain"]
    din["din / wr_fifo"] --> INF
    OUTF --> dout["dout / rd_fifo"]
  end
  subgraph SR["sr_clk domain"]
    INF["async_fifo (in)"] --> CTL["sa_controller"]
    CTL -->|"rd_en, pad, lane, first, lastt"| INF
    INF -->|"word"| AL["data_align"]
    AL -->|"a_dout, b_dout, in_valid, tile strobes"| CORE
    subgraph CORE["sa_core"]
      ARR["systolic_array<br/>N x N PE, double-buffered B"] --> DS["out_deskew"] --> ACC["out_acc / loop-back<br/>(LOOPBACK_EN)"] --> SAT["sat_out"]
    end
    SAT -->|"C rows"| OUTF["async_fifo (out)"]
    OUTF -. "wr_free (credits)" .-> CTL
    CORE -. "pair_done" .-> CTL
  end
  M["M_minus_one"] -->|"2-flop sync"| CTL
  RST["rst_n"] --> RS1["rst_sync (sys)"]
  RST --> RS2["rst_sync (sr)"]
```

ASCII view:

```
 sys_clk                     |                  sr_clk
 din,wr_fifo -> [in FIFO] ---+--> sa_controller --(tags)--> data_align -> [ sa_core:
                                  ^  credits                     array -> deskew -> acc -> sat ]
 dout,rd_fifo <- [out FIFO] <-+------------------------------------------------ C rows
 rst_n -> rst_sync per domain.  M_minus_one -> 2-flop sync into sr_clk.
```

## 2. Source documents

| Order of authority | File |
|---|---|
| 1 | This file, section 4 (decision log) |
| 2 | `spec/systolic_array_rtl_and_verification_requirement.md` (array, `RA-*`, `VA-*`) |
| 3 | `spec/sub_sys_rtl_design_requirements.md` (sub-system RTL, `RD-*`) |
| 4 | `spec/sub_sys_spec_requirements.md` (sub-system spec + verification, `REQ-*`, `VR-*`) |
| 5 | `../legacy/systolic2x2/` (original design, reference only) |
| 6 | `ref/` (assignment PDF, Berkeley lab PDF, legacy design report) |

If two sources disagree, the lower number wins. Then fix the lower document and list it in section 5.

## 3. Requirement map

| Area | IDs | Notes |
|---|---|---|
| Ports, parameters | REQ-PAR, RD-IF, RA-IF | `BUS_WIDTH` = 2 x DIN_WIDTH x N. New parameter `LOOPBACK_EN` |
| Data format | REQ-DAT, RD-DAT | din: B upper half, A lower half. dout: one row of C |
| Arithmetic | REQ-ARITH, RD-PE-03, RA-FN-04, RA-PE-02 | Guard bits inside, saturate at the output |
| M handling | REQ-M, RD-M, RA-FN-13/14 | M = `M_minus_one`+1. Range: see O2 |
| Throughput | REQ-THR, RD-THR-01 | D2: one pair per ceil(M/N)*N cycles |
| FIFOs, CDC, reset | REQ-FIFO, RD-FIFO, RD-CLK, RD-RST | Gray pointers, 2-flop sync, async assert / sync release |
| Controller, flow control | RD-CTL, RD-LAT, RD-OUT | Credit rule, MAX_INFLIGHT |
| Array, PE, timing | RA-FN, RA-PE, RA-CT, RA-TM | Figure 6 data point: N=2, M=2, first `out_valid` cycle 6, second cycle 8 |
| Verification | VR-01..21, VA-* | Self-checking, coverage tables in the spec docs |
| Quality | RD-QA, RA-QA | SpyGlass lint and CDC |

## 4. Decision log

| # | Date | Decision |
|---|---|---|
| D1 | 2026-12-03 | Dataflow is **weight-stationary**. The final PE keeps a **double-buffered B storage element** |
| D2 | 2026-12-03 | M > N by **K tiling**: ceil(M/N) tiles of N x N B. Last tile **zero-padded**. Any M from N to M_MAX. Throughput = one pair per ceil(M/N)*N `sr_clk` cycles |
| D3 | 2026-12-03 | `din` format unchanged (word k = A column k + B row k). The data alignment unit buffers and transposes inside |
| D4 | 2026-12-03 | B-buffer swap is **internal**, from a tile-boundary flag that travels with the data. No `propagate` port. No weight reuse across pairs |
| D5 | 2026-12-03 | A mux on `c_din` at `sub_sys` level, selected by **parameter `LOOPBACK_EN`**. 1: partial sums loop back through `c_din`. 0: `c_din` = 0 and `out_acc` sums the tiles. Final output is N x N in both modes. Inputs may be N x M and M x N |
| D6 | 2026-12-03 | Signed data. DIN_WIDTH 8, N 4 defaults. Guard bits inside, saturation at the output (unchanged) |
| D7 | 2026-12-03 | Legacy design = commit `9623df1`. The lint commits `5d3230d`/`c024b91` are history only |
| D8 | 2026-12-03 | Simulators: VCS and xrun, **no default** (`SIM=` is required). `slang` for quick lint. SpyGlass for sign-off |
| D9 | 2026-12-03 | `sub_sys` is a self-defined extension. No external source document. The md specs are the source of truth |
| D10 | 2026-12-03 | MRD audience: portfolio / learning project |
| D11 | 2026-12-03 | Restructure done on branch `restructure/layout` with `git mv`. Not committed. Owner commits |
| D12 | 2026-12-03 | **N** = number of PE rows and PE columns (an N x N mesh, N^2 PEs). A 2x2 array has N = 2 |
| D13 | 2026-12-03 | **M** = number of words (A columns / B rows) of one pair = number of compute cycles that carry useful data. M has **no required relationship** to N (no multiple-of-N rule). D2 stays: zero-pad fills the last tile. The array needs ceil(M/N) x N cycles per pair. This equals M only when M is a multiple of N. The extra cycles are zero-pad cycles. The literal "one pair every M cycles" holds only for multiples of N |
| D14 | 2026-12-03 | **M >= 1** is supported (closes O2). The limit M >= N is removed. Zero-pad fills the tile. Tests must cover M < N, M = 1, M = N, M not a multiple of N, M = M_MAX |
| D15 | 2026-12-03 | Loop-back path and `c_din` are **ACC_WIDTH** wide (ACC_WIDTH = 2 x DIN_WIDTH + clog2(M_MAX) + 1). Only the final tile saturates to 2 x DIN_WIDTH (closes the width part of O3). The array ports `c_din` and the loop-back output are ACC_WIDTH. The `out_acc` width is also ACC_WIDTH |
| D16 | 2026-12-03 | Default `LOOPBACK_EN` = 1 |
| D17 | 2026-12-03 | The N output words of one pair are in **row 0 first** order (closes O5) |
| D19 | 2026-12-03 | O1 closed, **option 2**: `in_valid` stays a level (assignment meaning). The array counts the cycles of `in_valid` modulo N to make the tile boundary and the swap flag. No tile-flag port. `in_valid` must not go low inside a pair. `out_valid` marks the end of each tile pass. Cost accepted: tile length is tied to N (Phase 2 ROWS x COLS needs a parameter), and `sub_sys` needs the tile phase too (O8) |
| D20 | 2026-12-03 | O8 closed: the array has **no `tile_done` output**. `sub_sys` finds the final tile of a pair by counting the `out_valid` pulses (one for each tile pass). `out_valid` latency must be fixed and is measured (LAT) |
| D21 | 2026-12-03 | **Replaced by D25.** First `in_valid` cycle (RA-FN-12), from the legacy RTL and testbenches: `in_valid` rises with the first A row of the first tile (counter 0, first swap). The B preload for that tile runs in the N cycles before, with `in_valid` low. The preload is not gated by `in_valid` (rows shift every cycle). Exact swap cycle is confirmed in M2 |
| D22 | 2026-12-03 | **Replaced by D24.** PE micro-architecture (M1): two B registers = a **shadow** register that is also the forward-to-below stage (loads `b_i` every cycle, no enable) and an **active** register. In the swap cycle the multiplier uses the shadow value and the active register loads it. Equivalent to RA-PE-05 "exchange roles", but implemented as copy, not as a toggled pointer. A weight of 0 loads. Port list in RA-PE-11. `swap_i` is aligned with the first A element of the new tile |
| D23 | 2026-12-04 | **Two implementations, one testbench.** The AI reference RTL is in `src/` (filelists `etc/src_pe.f`, `etc/src_sa.f`). `rtl/` is for the owner's own RTL (filelist `etc/rtl.f`). Both run the same testbench with `IMPL=src` or `IMPL=rtl`. The contract is RA-PE-11 (ports) and RA-PE-12 (behaviour). The spec does not require the reference micro-architecture |
| D24 | 2026-12-04 | **PE v2 (M2, replaces D22).** The PE has a load strobe `ld_i` (and `ld_q_o`). Three B registers: forward stage, inactive (loads on `ld_i`), active (loads the inactive one on swap). Reason: a cycle-accurate model (`doc/spec` RA-PE-10) showed the M1 PE fails inside an array (4 of 12 correct at N = 2, 0 of 48 at N = 4), because the lower rows swap later than the B rows pass. With the strobe the model is 100 % at N = 2, 3 and 4. The owner's own `rtl/pe.sv` must change to the new ports |
| D25 | 2026-12-04 | **`in_valid` rises with the first B preload row (replaces D21).** The array counts N cycles from the rise: load strobe at counter N-1, swap strobe at counter 0 after the first N cycles. The assignment says `in_valid` covers A and B. First swap at T + N. First `out_valid` at T + 4N - 2 (N = 2: cycle 6, as in Figure 6) |
| D26 | 2026-12-04 | **The array does not saturate.** `c_dout` is exact (ACC_WIDTH). The `sub_sys` output stage saturates the final tile (RD-OUT-07). The array cannot know the final tile (D19, D20) and the loop-back needs the exact sum |
| D27 | 2026-12-05 | **M3 design.** Four blocks, each with its own testbench (`ds`, `sat`, `acc`, `core`): `out_deskew`, `sat_out`, `out_acc`, `sa_core`. The core learns the tile position from two one-cycle strobes `tile_first_i` and `tile_last_i` (cycle of the first A row, T + N + p*N). The core output is de-skewed saturated rows, row i at S + 2N + i (S = first A row of the last pass). `LOOPBACK_EN` = 0 and 1 give the same output. The `c_din` mux is inside `sa_core` (the array has no mux). The array `out_valid` is not used by the core |
| D28 | 2026-12-05 | **M4 design.** `async_fifo` (one module for the input and the output FIFO): registered read (`rd_data_o` valid one cycle after the read, RD-FIFO-26), two reset inputs (`wr_rst_n`, `rd_rst_n`), conservative counts `wr_free_o` (write domain, RD-FIFO-23) and `rd_count_o` (read domain, RD-FIFO-14), Gray pointers with 2-flop synchronisers, memory not reset, DEPTH a power of two and 4 or more. `rst_sync`: asynchronous assert, release after STAGES edges. Each reset is held for at least one clock edge. The memory is flops here (8192 bits for 64 x 128). A macro can replace it later |
| D29 | 2026-12-04 | **M5 design.** `data_align` (B window and tile register, A delay 2N-1 and per-lane shift registers, contract RD-AL-01), `sa_controller` (launch rule: words available >= M, in-flight < MAX_INFLIGHT, output credits >= N*(in-flight+1); no gap inside a pair; zero-pad up to a multiple of N; back to back only in the cycle of the last word, else N wait cycles), `sub_sys` (2 `rst_sync`, 2-flop sync of `M_minus_one`, `MAX_INFLIGHT` default 8, `OUT_FIFO_DEPTH` = pow2 >= N*MAX_INFLIGHT). One end-to-end testbench `sys` replaces separate unit tests for `data_align` and `sa_controller` (designer choice) |
| D30 | 2026-12-04 | **M8 added** (owner request): an implementation flow to check the design physically. Scripts stay local (`impl/`, `verdi/`, `static/` are git-ignored). A Verdi env (`verdi/run_verdi [target] [impl] [-tb]`) is available for schematic viewing |
| D31 | 2026-12-07 | **O11 closed (owner):** waive the 608 SpyGlass `Ar_resetcross01` hits on the FIFO memory (`async_fifo.sv:156`). Reason: the memory has no reset (D28) and stale words are never read after a reset, because both pointers reset. Applies to `sub_sys` RDC at M7. **M8 clock scenarios (owner):** run the implementation flow with sys slower than sr (100 / 200 MHz), equal (200 / 200 MHz) and sys faster (200 / 100 MHz). **Routed-netlist LEC (owner):** run it as the last M8 step (done, PASS with the flowgraph datapath solver) |
| D18 | 2026-12-03 | `systolic_array` has its **own verification suite**: Part B (VA-*) of its spec, testbenches in `tb/systolic_array/`. It drives and checks the array ports directly (including the tile flag, `in_valid`, `out_valid`, `c_din`) and does not depend on `sub_sys` or the VR-* suite. The PE has its own unit tests (VA-PE-*) in `tb/pe/` |
| (carried) | earlier | Spec decisions marked `[DECIDED]` in `spec/` (packing, `dout` timing, reset style, FIFO depth 128, Rule A for `M_minus_one`, MAX_INFLIGHT, SpyGlass) stay valid unless a `[REVISED]` tag says otherwise |

## 5. Spec delta table (D1-D5 vs the md specs, all tagged `[REVISED 2026-12-03]` in the files)

| Document | IDs revised | Reason |
|---|---|---|
| `spec/systolic_array_rtl_and_verification_requirement.md` | Sec 1 table, 3.1, 3.3, 4.2 (`b_din`, `in_valid`), RA-IF-01, RA-FN-02, RA-FN-12..14, RA-FN-31/33, RA-PE-01..07, RA-CT-01, RA-TM-02/05, VA-PE-02, VA-TM-02, 11.1 plan, 18 | Accumulating PE replaced by WS PE with double-buffered B, tile flag, K tiling, loop-back. Part B (VA-*) otherwise not rewritten yet (see its change log) |
| `spec/sub_sys_rtl_design_requirements.md` | 3.1, 3.2, RD-IF-02, RD-DAT-04 (new), RD-SA-04/06, RD-PE-01..05, RD-CTL-04/05/08, RD-THR-01, RD-ALN-01, RD-OUT-03, RD-LAT-04, 14 | Hierarchy gains `out_acc` + `c_din` mux, `LOOPBACK_EN`, tiling, new throughput formula. RD-M-01/04 wait for O2 |
| `spec/sub_sys_spec_requirements.md` | REQ-THR-01/02, REQ-M-04, 10.1, VR-21, 12 | Throughput formula, WS background, M range open item |

Exact wording: search for `REVISED 2026-12-03` in each file. Each file also has a "Change log" section.

## 6. Roadmap

| M | Deliverable | Entry | Exit (all must be true) | Main IDs |
|---|---|---|---|---|
| M0 | Restructure, MRD, PRD, AGENTS.md, spec revision, sim/static flows | - | Done 2026-12-03 (uncommitted on `restructure/layout`) | - |
| M1 | `pe` with double-buffered B, unit TB | PE swap flag defined (D19) | **Done 2026-12-03** for the reference RTL in `src/` (D23), on branch `m1/pe-double-buffer` (not merged). The owner's own RTL in `rtl/` is not written yet. `make -C sim SIM=vcs|xrun TARGET=pe`: TB_RESULT PASS, 3 widths (4/9, 8/24, 16/40), about 20000 checks each, 8 of 8 injected bugs caught. slang 0 findings. SpyGlass lint 0 errors, 1 warning (SYNTH_5143, initial block in translate_off) | RA-PE-*, VA-PE-* |
| M2 | N x N WS `systolic_array`, single tile (M = N) | M1 | **Reference RTL done 2026-12-04** (`src/systolic_array.sv`, branch `m1/pe-double-buffer`, not merged). `make -C sim SIM=vcs|xrun TARGET=sa`: TB_RESULT PASS for N = 2, 3, 4, 8 and a 4-bit case. 8 of 9 injected bugs caught (the 9th is equivalent under the protocol). Hand-checked N = 2 case (19, 22, 43, 50) and Figure 6 timing (`out_valid` at 6 and 8). slang 0 findings, SpyGlass lint 0 errors. T0 and the swap cycle confirmed for N = 2, 3, 4, 8. Owner's RTL: shell in `rtl/systolic_array.sv`, not written yet | RA-FN, RA-CT, RA-TM |
| M3 | K tiling, zero-pad, `c_din` loop-back mux, `out_acc` | M2 | **Reference RTL done 2026-12-05** (branch `m3/tiling`, stacked on M2): `out_deskew`, `sat_out`, `out_acc`, `sa_core`. Tests `ds`, `sat`, `acc`, `core`: TB_RESULT PASS on VCS and xrun. Core: both `LOOPBACK_EN` values, N = 2, 3, 4, 8 and a 4-bit case, many pairs per burst, both saturation limits, random async resets. 18 of 18 injected bugs caught. slang 0 findings. SpyGlass lint 0 errors. Zero-pad of the last tile and the K-tile buffer are done by `data_align` at M5 (the core takes tile streams). Owner's RTL: 4 shells in `rtl/`, not written yet | D2, D4, D5, D27 |
| M4 | `async_fifo`, `rst_sync` | - (parallel to M1-M3) | **Reference RTL done 2026-12-05** (branch `m4/fifo`). Tests `fifo` and `rsync`: TB_RESULT PASS on VCS and xrun. FIFO: 7 configurations (clock ratios 1:1, 2:1, 1:2, 3:2, 4:7 with phase offsets; depth 4 to 128; width 8 to 64), scoreboard, conservative flags and counts, exact when idle, writes while full and reads while empty, random async resets released at different times. 14 of 14 injected bugs caught. slang 0 findings. SpyGlass (local): lint 0 errors. CDC 0 errors, 5 warnings, all explained: 2 Ac_conv02 (the Gray pointer bits meet in the full and empty compare, the expected structure; the tool's Gray check is off by default), 2 Reset_sync04 (each pointer synchroniser uses the reset of its own domain, which `rst_sync` makes outside), 1 SYNTH_5143 (the `translate_off` check). All pointer crossings are reported as synchronised. Owner's RTL: 2 shells in `rtl/`, not written yet | RD-FIFO, RD-CLK, RD-RST |
| M5 | `sa_controller`, `data_align`, `sub_sys` | M3, M4 | **Reference RTL done 2026-12-04** (branch `m5/subsys`). Test `sys` (`tb/sub_sys/sys_tb.sv`): TB_RESULT PASS on VCS and xrun. Six configurations (N = 2, 3, 4, 8, 4-bit data, both `LOOPBACK_EN`, clock ratios 1:1, 1:2, 2:1, 3:2, offsets), hand-checked N = 2 case, M = 1, < N, = N, not a multiple of N, = M_MAX, both saturation limits, slow writer, slow reader, writes while full, reads while empty, random async resets in the middle of a pair, throughput check VR-21 (one pair per ceil(M/N)*N sr_clk cycles). 7 of 8 injected bugs caught. The survivor (in-flight limit off by one) is equivalent: the output-FIFO credit rule gives the same bound. slang 0 findings. SpyGlass (local): lint 0 errors. CDC 0 errors after the clocks and resets are constrained. The 4N+1 latency is by design, not measured separately. `out_deskew` was done at M3. `data_align` and `sa_controller` have no own testbench: they are checked through `sys` (D29). Owner's RTL: 3 shells in `rtl/` | D29, RD-CTL, RD-ALN, RD-OUT |
| M6 | Verification closure | M5 | **Done 2026-12-04** (branch `m6/closure`). All 9 tests PASS on VCS and xrun. Random regression: 1200 pairs (N = 4 config) plus 600 pairs (N = 8) with 35 random resets, 0 errors. VR-01..VR-18 and VR-20/21 are checked in `sys_tb` (VR-11 flag behaviour is exact in `fifo_tb`; `sys_tb` hits writes while full and reads while empty). Coverage bins are by construction (M list, data modes, ratios), no tool coverage run | VR-*, VA-* |
| M7 | Static sign-off | M5 | **Done 2026-12-04, RDC waived 2026-12-07 (O11, D31).** SpyGlass (local) on `sub_sys`: lint 0 errors (5 W287b warnings). CDC 0 errors (Reset_sync04 x2, SYNTH_5143 x9 explained as in M4). RDC: 608 Ar_resetcross01, all on one line (`async_fifo.sv:156`): a flop of one reset domain feeds the FIFO memory, which has no reset (D28). Stale memory is never read after a reset because the pointers reset. Waived by the owner (O11, D31) | RD-QA-07 |
| M8 | Implementation flow (physical check) | M5, M7 | **Done 2026-12-08** (branches `m8/impl`, `m8/closure`, `m8/scenarios`). Local scripts in `impl/` (git-ignored): `run_scen <name> <sys_ns> <sr_ns>` = synthesis, LEC, P&R, Tempus STA, export, Calibre LVS/DRC, LEC on the routed netlist. Reference `sub_sys` (N=4, DIN 8, FIFO 128), 180 nm library, MMMC SS 125C / FF -40C, 60 percent utilisation, 25,288 cells in synthesis. **Fixes found on the way:** flop merging off (`optimize_merge_flops false`, else the merged Gray/binary pointer flops give 483 LEC mismatches); Genus-generated LEC dofile and the flowgraph datapath solver (PE multipliers, else 212 aborts); end caps placed before well taps (IMPSP-5106); 50 ps post-route slack target; signal routing capped at met4 (216 lone vias on via4/via5 down to 7). **Scenarios (owner), all with the via ECO (below):** (a) sys slower, 100 / 200 MHz: STA wc setup +0.044, hold +0.158 ns, LVS CORRECT, Calibre DRC 0 (after the via ECO a single M3.S.1 metal-3 spacing hit was left, because the new 2-cut via pad grew toward a neighbour wire 0.28 um away; flipping that via to 2 columns fixed it, a manual step for this layout, `pnr/pnr_flip.tcl`); (b) equal, 200 / 200 MHz: setup +0.050, hold +0.240, DRC 0, LVS CORRECT; (c) sys faster, 200 / 100 MHz: setup +0.121, hold +0.225, DRC 0, LVS CORRECT. LEC on the synthesis netlist and on the routed netlist: PASS in all three, 0 non-equivalent, 0 aborts. Scenario (c) first failed hold by 0.102 ns on `din` into the FIFO memory because the sys_clk input min delay (0.5 ns, assumption) was shorter than the clock tree insertion (about 0.7 ns); it is now 1.0 ns (assumption, no spec); the larger value only relaxes hold. **Lone-via ECO (O10, owner choice):** `pnr/lone_vias.py` reads the Calibre results, `pnr/pnr_viaeco.tcl` swaps each reported single-cut via for the 2-cut via of the LEF (`VIAGEN12_2`, `VIAGEN34_2`, ...) with `edit_update_via`; `run_scen` repeats it up to 2 rounds, with STA, export and DRC/LVS after each. Hits per round: (a) 7 then 1, (b) 1 then 0, (c) 4 then 0. Innovus `check_drc` does not know the ADI via rule, so Calibre is the check. LEC on the routed netlist of (a) was re-run after the flip: PASS |
| P2 | ROWS x COLS mesh | M6, M7 | Rectangular tests pass | RA-PL-* |

Start of M1 checklist: pick the PE port list (swap flag from the array counter, D19), write the unit TB first.

## 7. Open items (do not resolve silently. Ask the owner)

| # | Item | Affects |
|---|---|---|
| O1 | **Closed 2026-12-03 (D19):** option 2. `in_valid` stays a level. The array counts N valid cycles for the tile boundary | - |
| O8 | **Closed 2026-12-03 (D20):** `sub_sys` counts `out_valid` pulses. No `tile_done` | - |
| O2 | **Closed 2026-12-03 (D14):** M >= 1 is supported | - |
| O3 | **Closed 2026-12-03.** Loop-back timing: no delay buffer (Section 8). Width: ACC_WIDTH (D15). `LOOPBACK_EN` default 1 (D16). Loop-back timing confirmed in simulation at M3 (D27). A stall inside a pair is not allowed | M3 |
| O4 | **Closed 2026-12-03:** left unchecked on purpose. Legacy is reference only. No hang was seen in VCS and xrun | - |
| O5 | **Closed 2026-12-03 (D17):** row 0 first | - |
| O6 | `doc/ref/tetramem_systolic_array_assignment.pdf` is marked "TetraMem Confidential" and is already tracked in git history. Untrack it, remove it from history, or keep it? | publishing |
| O7 | **Mostly closed 2026-12-05 (M2).** Skew rule, `in_valid` cycle, column order, result window and T0 are confirmed by simulation for N = 2, 3, 4 and 8 (RA-AR-01, `tb/systolic_array/sa_tb.sv`). Still open: the latency (LAT) of the whole `sub_sys`. Measure it at M5 | M5 |
| O10 | **Closed 2026-12-08 (M8).** Lone-via DRC hits fixed by a scripted 2-cut via ECO. In the sys-slower scenario one M3.S.1 spacing hit created by the ECO was fixed by flipping that via to 2 columns. All three clock scenarios: Calibre DRC 0, LVS CORRECT | M8 |
| O11 | **Closed 2026-12-07 (D31): waived.** Confirm the waiver of 608 SpyGlass Ar_resetcross01 on the unreset FIFO memory (`async_fifo.sv:156`). Alternative: reset the memory (more area), or gate the read data | M7 |

## 8. Analysis of the assignment design (2026-12-03)

Source: `ref/tetramem_systolic_array_assignment.pdf`, pages 3 to 11 (PE, 2x2 cycle diagrams, preload, Figure 6). Indices below are 0-based.

| Topic | Finding |
|---|---|
| PE | Weight register in the PE. `a` goes right, B preload goes down, `cout = a*b + cin`. Extra control IOs are allowed. No `propagate` needed |
| Mapping | PE(k,c) holds B[k][c]. Row k gets A[i][k], time = i. Row k is delayed by k cycles. Column c sees `a` c cycles later |
| Result timing | A[i][k] is at PE(k,c) at cycle i + k + c. One output register per PE. C[i][c] leaves the bottom at cycle i + c + N (N = 2: C11 at 2, C21 and C12 at 3, C22 at 4) |
| Preload | B enters the top, bottom row first, column c delayed by c cycles, and shifts down. Takes N cycles plus skew. In Figure 6 it overlaps the compute of the previous matrix (double buffer). Period = N for N = 2 |
| Interface | 4-bit in, 9-bit out (4 + 4 + 1 guard bit). `out_valid` high only when all C values are valid. The controller does skew and de-skew |
| Out of scope in the assignment | M > N, K tiling, FIFOs, clocks. These are the owner's extension (D2, D9) |
| Loop-back timing | Tile pass p gives C[i][c] at p*N + i + c + N. Pass p + 1 needs `cin` at PE(0,c) at (p + 1)*N + i + c. Same cycle. So the loop-back is a direct wire from the bottom of column c to `c_din[c]`, no delay buffer, if the tiles of a pair are back-to-back. First tile of a pair sees zero |

Consequences recorded in the specs: RA-FN-02 (preload order), RA-FN-33 (loop-back), RA-TM-03 (T0 = N), RD-ALN-01, RD-SA-06.
Caveat: derived from the slides, hand-checked for N = 2. Verify for N = 3, 4, 8 in M2.

## 9. Tooling summary

| Task | Command (details in `../AGENTS.md`) |
|---|---|
| Simulate | `make -C sim SIM=vcs TB=1` or `SIM=xrun` |
| Quick lint | `make -C sim lint TB=1` (slang) |
| SpyGlass | `make -C static lint` (local only, `static/` is git-ignored) |
