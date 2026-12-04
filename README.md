# TetraMem_SystolicArray2x2

A parameterised weight-stationary systolic matrix-multiply sub-system (`sub_sys`), grown from a
2x2 interview design. The PE keeps a double-buffered B (weight) element.

Status: M0 (restructure) merged. M1 (PE with double-buffered B) done on branch `m1/pe-double-buffer`. See `doc/PRD.md` for the plan.

## Block diagram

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
