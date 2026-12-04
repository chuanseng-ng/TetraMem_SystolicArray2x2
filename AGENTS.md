# AGENTS.md

Instructions for any coding agent or contributor. `CLAUDE.md` imports this file.

## Project

Parameterised **weight-stationary** systolic matrix-multiply sub-system in SystemVerilog.
Origin: TetraMem 2x2 interview task (kept in `legacy/`). Goal: `sub_sys` with dual-clock FIFOs,
an N x N array of PEs with **double-buffered B**, K tiling for M > N, signed data, saturating output.

Start here, in this order: `doc/PRD.md` (decisions, open items, roadmap), then the spec file for the area you touch.

## Layout

```
doc/MRD.md  doc/PRD.md       why / what / plan / decisions / open items
doc/spec/                    requirement docs (IDs: REQ-, RD-, RA-, VR-, VA-)
doc/ref/                     original PDFs/docx (read-only reference)
src/  etc/src_<t>.f        AI reference RTL (pe, systolic_array, out_deskew, sat_out, out_acc, sa_core, async_fifo, rst_sync). Do not edit to match rtl/
rtl/  etc/rtl_<t>.f        the owner's own RTL (shells). Same testbench as src/ (PRD D23). <t> = pe, sa, ds, sat, acc, core, fifo or rsync
tb/                        tests, shared by src/ and rtl/ (tb/pe/pe_tb.sv)
legacy/systolic2x2/          frozen original 2x2 design + 3 testbenches (commit 9623df1)
sim/Makefile                 VCS / xrun driver
static/                      SpyGlass flow. LOCAL ONLY (git-ignored: ADI-internal paths)
```

## Rules for working here

1. **Ask. Do not assume.** If a requirement is unclear, missing, or two sources disagree, ask the
   owner. Do not pick a default silently. Items in `doc/PRD.md` section 7 are open on purpose.
2. **Record decisions.** New decision -> add a row to the PRD decision log (date, text) and update
   the affected spec ID. Mark the changed spec text `[REVISED <date>]` and add a line to that file's change log.
3. **Source of truth order:** PRD decision log > `doc/spec/` > `legacy/` > `doc/ref/`.
4. **Status tags in the specs:** `[DECIDED]` closed. `[DECISION]` designer choice, record it. `[CONFIRM]` ask.
   `[DEFERRED]` check after real RTL/sim exists. `[KNOWN LIMITATION]` not a bug. `[REVISED]` changed on that date. `[OPEN]` unresolved.
5. **Traceability:** put the requirement ID in a comment next to the RTL/test that implements it.
   Keep IDs stable. Never renumber.
6. **`rtl/` belongs to the owner** (PRD D23). Do not write or edit files in `rtl/`, `etc/rtl_*.f` or the testbench to help `rtl/` pass, unless the owner asks. AI-written RTL goes in `src/`.
7. **Do not edit `legacy/`** except its README. It is a reference. It is unsigned, fixed 2x2.
8. **Git:** work on a branch. Use `git mv` for moves. Do not commit or push unless the owner asks.
9. **Confidential / ADI material:** do not add ADI-internal paths, scripts, tool output or the
   confidential assignment text to tracked files. See `.gitignore`. Do not copy `static/` content into docs.

## RTL conventions (RD-QA-*, RA-QA-*)

- Synthesisable SystemVerilog. `always_ff` (non-blocking) / `always_comb`. No `#` delays in RTL.
- Data is `logic signed`. Do not mix signed and unsigned in one expression.
- Use `N`, `DIN_WIDTH`, `generate`. No literal 4 or 8 for sizes. Use `ROWS`/`COLS` names in mesh code (RA-PL-01..05).
- `parameter`, not `parameter constant` (that does not compile). Elaboration error if `BUS_WIDTH != 2*DIN_WIDTH*N`.
- Reset: `always_ff @(posedge clk or negedge rst_n)`. Asynchronous assert, 2-flop synchronous release per clock domain.
- Only Gray-coded pointers or 2-flop synchronisers cross clock domains. No multi-bit direct crossing.
- Every module has a header comment: function, ports, clock, latency.
- One driver and one clock domain per signal. No latches. No combinational loops.
- Keep the element order rule (element 0 at the LSB) in one function or one `localparam`.

## Commands

```sh
make -C sim SIM=vcs  TB=1          # legacy testbench 1..3. SIM is required (vcs or xrun). No default
make -C sim SIM=xrun TB=2
make -C sim SIM=vcs TARGET=pe      # PE unit test on src/ (self-checking, fails unless TB_RESULT: PASS)
make -C sim SIM=vcs TARGET=core    # M3 core test on src/. TARGET = pe, sa, ds, sat, acc, core, fifo, rsync or sys. Add IMPL=rtl for the owner's rtl/
make -C sim lint TB=1              # slang elaboration check (no SIM needed). TARGET=pe also works
make -C sim clean
make -C static lint                # SpyGlass lint. Also: cdc, rdc, adivcg. Local only. Prints the Total line. make exits 0 even on errors
slang --timescale 1ns/1ns -f <filelist> <tb.sv> --top <top>
```

Tool locations on the ADI hosts: `vcs`, `xrun`, `slang` are on PATH. SpyGlass: `/cad/adi/apps/atrenta/spyglass/2025.06-SP1-1/SPYGLASS_HOME`
(override with `SG_HOME`). `verilator`, `iverilog`, `verible` are not installed.

## Testing rules

- Each DUT (`pe`, `systolic_array`, `sub_sys`) has its own verification suite in `tb/<dut>/`. A suite must run stand-alone (PRD D18).
- Every testbench is self-checking (reference model, signed, saturating). It prints `PASS` or `FAIL`.
- Run each testbench on both VCS and xrun before reporting done.
- Report real tool output. If a step was not run, say so.

## Doc style

Specs use ASD-STE100 (Simplified Technical English): short sentences, `must` for mandatory, `can` for option.
Diagrams: ASCII or Mermaid. Keep tables narrow.
