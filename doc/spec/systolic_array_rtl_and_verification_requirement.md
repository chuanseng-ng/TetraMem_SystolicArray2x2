# Systolic Array (systolic_array) RTL Design and Verification Requirements

Document style: ASD-STE100 (Simplified Technical English).
Purpose of the document: to give clear and testable requirements for the `systolic_array` module, for design (Part A) and for verification (Part B).
Companion documents: `sub_sys_spec_requirements.md` and `sub_sys_rtl_design_requirements.md`.

---

## 1. Scope and Meaning of "MxN"

The `systolic_array` module multiplies an N x M matrix A by an M x N matrix B. The result is an N x N matrix C. The module uses an N x N mesh of processing elements (PE). The module works on a stream of matrix pairs with no gap between them.

The term "MxN" can have more than one meaning. This document uses these meanings:

| Meaning | Treatment |
|---|---|
| Matrix sizes N x M and M x N, with M set at run time (M = 1 or more) | **Mandatory.** **[REVISED 2026-12-03, D14, D19]** The array works on one N x N tile of B at a time (one K tile). `sub_sys` splits M into ceil(M/N) tiles and zero-pads the last tile (D2). The array finds the tile boundary itself: it counts N cycles of `in_valid` (D19). There is no M port |
| A mesh with a different number of rows and columns (ROWS x COLS) | **Plan only** (Section 11). Phase 1 builds N x N. Phase 2 generalizes |

**Note:** Rules for IDs: `RA-` is a design requirement. `VA-` is a verification requirement.
The word **must** shows a mandatory requirement. The word **can** shows an option.
**[CONFIRM]** shows an item that the spec does not make clear. **[DECISION]** shows a design choice that the designer must record.
An item marked **[DEFERRED]** must be checked again after the initial RTL (or the initial testbench) is read. The listed default is used until then.
An item marked **[DECIDED]** is closed. The decision comes from the course owner.
An item marked **[REVISED 2026-12-03]** was changed by the weight-stationary decisions D1 to D5 in `../PRD.md`. See the Change log (Section 19).
An item marked **[OPEN Ox]** is not decided. Ox is the open item number in `../PRD.md` Section 7. Do not assume an answer. Ask the owner.

---

## 2. Terms and Abbreviations

| Term | Meaning |
|---|---|
| N | Number of PE rows and PE columns. Also the number of elements in one column of A and in one row of B |
| M | **[REVISED 2026-12-03, D13]** Inner dimension. A is N x M. B is M x N. M is the number of compute cycles that carry useful data for one matrix pair. M has no required relation to N. The array needs ceil(M/N) x N cycles for one pair. The extra cycles are zero-pad cycles |
| PE(r,c) | The processing element in row r and column c. Index 0 is top-left |
| Matrix pair | One matrix A and one matrix B. They give one matrix C |
| Skew | A delay that is different for each row or column |
| Period | The number of cycles between two matrix pairs. The period is M |
| T0 | The cycle when the first element of the first C matrix leaves the array. Cycle 0 is the cycle when the first data enters |

---

## 3. Architecture

### 3.1 Mesh

**[REVISED 2026-12-03]** The array is weight-stationary (D1). One N x N tile of B is held in the PEs: PE(r,c) holds B[r][c] of the tile. Each PE has two B registers (a double buffer). One register is used for compute. The other register receives the next B tile from the top, one row for each cycle. Data A moves from left to right. A partial sum moves from top to bottom. Each PE multiplies the A value by its held B value and adds the product to the partial sum from the PE above. The result of each PE column leaves at the bottom. The swap of the two B registers comes from an internal tile flag that moves with the data (D4). There is no `propagate` port.

```
                 b_din[0]          b_din[1]          b_din[N-1]
                    |                 |                  |
                    v                 v                  v
 a_din[0]   --> +--------+  a  +--------+  a        +--------+
                | PE 0,0 |---->| PE 0,1 |-----> ... | PE 0,N-1|
                +--------+     +--------+           +--------+
                    | b            | b                  | b
                    v              v                    v
 a_din[1]   --> +--------+  a  +--------+  a        +--------+
                | PE 1,0 |---->| PE 1,1 |-----> ... | PE 1,N-1|
                +--------+     +--------+           +--------+
                    :              :                    :
 a_din[N-1] --> +--------+  a  +--------+  a        +--------+
                |PE N-1,0|---->|PE N-1,1|-----> ... |PE N-1,N-1|
                +--------+     +--------+           +--------+
                    |              |                    |
                    v              v                    v
               c_dout[0]      c_dout[1]            c_dout[N-1]
 c_din[c] enters the top of column c (above PE 0,c)
```

### 3.2 Block view

```mermaid
flowchart LR
    AIN[/"a_din[N]<br/>(skewed)"/] --> MESH
    BIN[/"b_din[N]<br/>(skewed)"/] --> MESH
    CIN[/"c_din[N]"/] --> MESH
    VIN[/"in_valid"/] --> CTRL["Control flag<br/>propagation"]
    CTRL --> MESH["N x N PE mesh"]
    MESH --> COUT[/"c_dout[N]"/]
    CTRL --> OV["out_valid generation"]
    OV --> VOUT[/"out_valid"/]
```

### 3.3 PE data flow

**[REVISED 2026-12-03]** PE data flow (weight-stationary, double-buffered B):

```mermaid
flowchart TB
    A_IN["a_in (signed, DIN_WIDTH)"] --> MUL["Signed multiply<br/>a x b_active"]
    BA["B register A"] --> SEL{"select<br/>(tile flag state)"}
    BB["B register B"] --> SEL
    SEL -->|"b_active"| MUL
    B_IN["b_in (preload, from PE above)"] -->|"written into the<br/>inactive register"| BA
    B_IN --> BB
    BA -->|"b_out (preload shift down)"| B_OUT["b_out"]
    MUL --> ADD["Add"]
    C_IN["c_in (partial sum from above)"] --> ADD
    ADD --> C_OUT["c_out (registered)"]
    A_IN --> A_OUT["a_out (1 cycle delay)"]
    FLAG["tile flag in"] --> F_OUT["tile flag out (1 cycle delay)"]
```

**Note:** The PE port list is decided at M1 (the array gives the PE a swap flag, D19). The assignment (`../ref/tetramem_systolic_array_assignment.pdf`) says: three data inputs (a, b preload, partial sum), three data outputs (a, b, partial sum), and any extra control the designer needs. The functions in Section 6 must be true for any PE structure. The double-buffered B storage element is mandatory (D1).

---

# PART A: RTL DESIGN REQUIREMENTS

## 4. Interface

### 4.1 Parameters

| Parameter | Default | Meaning |
|---|---|---|
| `DIN_WIDTH` | 8 | Width of one input element, in bits |
| `N` | 4 | Number of PE rows and columns |
| `M_MAX` | 256 | Largest M that the array must support. It sets the guard bits of the accumulator. The ports do not change |

### 4.2 Ports

| Port | Dir | Width | Description |
|---|---|---|---|
| `rst_n` | in | 1 | Reset. Active low |
| `clk` | in | 1 | Clock |
| `c_din[0:N-1]` | in | ACC_WIDTH | **[REVISED 2026-12-04, D15]** Partial sum added at the top of column c, for the slot C[i][c] (RA-AR-01). Signed. Zero for the first tile pass of a pair |
| `a_din[0:N-1]` | in | DIN_WIDTH | Elements of A, one for each PE row. Signed |
| `b_din[0:N-1]` | in | DIN_WIDTH | **[REVISED 2026-12-03]** Elements of B for the preload of the next tile, one for each PE column. Signed. The bottom row of the tile enters first (see RA-FN-02). Column c is delayed by c cycles |
| `in_valid` | in | 1 | **[REVISED 2026-12-04, D25]** Level signal. High from the first B preload row of a burst to the last A row of the burst, with no gap. The array counts the cycles of `in_valid` modulo N to make the load and swap strobes. Low for at least one cycle between two bursts. Data on the other ports in the other cycles is ignored |
| `c_dout[N-1:0]` | out | ACC_WIDTH | **[REVISED 2026-12-04, D26]** Exact result of column c. Signed. Not saturated. Zero in every cycle that has no valid C element |
| `out_valid` | out | 1 | **[REVISED 2026-12-04]** High in the cycle of C[N-1][N-1] of each tile pass |

**RA-IF-01 [REVISED 2026-12-04, D15, D19, D25, D26]:** The module must have the ports in the table above. The names must be the same. Parameters: `DIN_WIDTH`, `N`, `M_MAX`, and `ACC_WIDTH` = 2 x DIN_WIDTH + clog2(`M_MAX`) + 1 (do not override). No tile-flag port and no `tile_done` port (D19, D20). `c_din` and `c_dout` are ACC_WIDTH wide. The array does not saturate (D26): the `sub_sys` output stage saturates the final tile (RA-FN-04).
**RA-IF-02:** The code must use `module` and `parameter`. (The assignment text has typing errors.)
**RA-IF-03:** The module must use `N` and `DIN_WIDTH` everywhere. It must not use a fixed number like 4 or 8.
**RA-IF-04:** `c_dout` is declared `[N-1:0]`. `a_din`, `b_din` and `c_din` are declared `[0:N-1]`. Element 0 must belong to PE column 0 (or PE row 0) for all of these ports. The designer must not reverse the order by mistake.
**RA-IF-05:** `sub_sys` must set the parameter `M_MAX` of the array to its own M_MAX, which is min(256, `IN_FIFO_DEPTH`). At the default depth of 128, M_MAX is 128 (known limitation of `sub_sys`).

## 5. Function

### 5.1 Calculation

**RA-FN-01:** For each matrix pair, the module must calculate:

```
C[r][c] = SUM over k = 0 .. M-1 of ( A[r][k] * B[k][c] )
```

**RA-FN-02 [REVISED 2026-12-04]:** For K tile t (t = 0 .. ceil(M/N) - 1), PE(r,c) holds B[t*N + r][c]. At compute time step i of the tile, `a_din[r]` carries A[i][t*N + r]. Elements with an index of M or more are zero (zero-pad of the last tile, D2). The B tile enters through `b_din` while the previous tile computes (the first tile: in the N cycles after `in_valid` rises, D25). The bottom row of the tile (row N - 1) enters first, then row N - 2, up to row 0, one row for each cycle. Column c is delayed by c cycles (source: assignment Figure 5 and Figure 6). RA-AR-01 gives the exact cycle of each element. A PE column captures its B rows with the load strobe (RA-PE-12): all PEs of a column capture in the same cycle, each its own row.
**RA-FN-03:** All elements are signed two's-complement numbers.
**RA-FN-04 [DECIDED] [REVISED 2026-12-04, D26]:** Each C element that reaches the user has 2 x DIN_WIDTH bits. The sum inside the array is exact (ACC_WIDTH, RA-PE-02) and `c_dout` is exact. The array does not know which tile is the final tile of a pair (D19, D20), so the array does not saturate. The `sub_sys` output stage saturates the final tile to the signed range of 2 x DIN_WIDTH bits. Wrap must not occur.

### 5.2 Input timing

**RA-FN-10:** The module expects skewed inputs. Row r of A and column c of B arrive later than row 0 and column 0 by r cycles and c cycles. The module does not skew the inputs (the data alignment unit does).
**RA-FN-11 [CONFIRMED 2026-12-05]:** The array expects one cycle of delay for each row of A and for each column of B (RA-AR-01). `tb/systolic_array/sa_tb.sv` checks this for N = 2, 3, 4 and 8.
**RA-FN-12 [REVISED 2026-12-04, D25 (replaces D21)]:** The array must make the load and swap strobes from `in_valid`. `in_valid` rises in the cycle T of the first B preload row. A counter counts the cycles in which `in_valid` is high, modulo N, from T (value 0). The load strobe is high in the cycle with the counter at N - 1 (cycle T + N - 1, and every N cycles after). The swap strobe is high in the cycle with the counter at 0 after the first N cycles (cycle T + N, the first A row, and every N cycles after). The counter returns to 0 when `in_valid` is low. A gap of `in_valid` inside a burst is not allowed (the pipeline has no stall). Between two bursts `in_valid` must be low for at least one cycle. The strobes can be made one cycle early from registers. Only the ports are checked (RA-AR-01).
**RA-FN-13 [REVISED 2026-12-03]:** The array works on one N x N tile for each pass. `sub_sys` makes ceil(M/N) passes for one matrix pair. The array must not need M as a port. A pair of tiles can follow with no idle cycle.
**RA-FN-14 [REVISED 2026-12-03, D14]:** M of 1 or more is supported (REQ-M-04). The array sees only tiles. The zero-pad of the last tile is done by `sub_sys` (RD-DAT-04), so the array has no limit on M.

### 5.3 Output timing

**RA-FN-20:** The result of one matrix pair must leave through the bottom of the columns. Each column must give N elements, one for each cycle.
**RA-FN-21:** Column c must start one cycle after column c - 1. (Figure 6: the diagonal pattern.)
**RA-FN-22:** `c_dout` must be zero in each cycle when there is no valid C element.
**RA-FN-23 [REVISED 2026-12-04]:** `out_valid` must be high for one cycle for each tile pass. It must be high in the cycle of the last C element of the tile pass (C[N-1][N-1], the element in column N - 1 that leaves last).
**RA-FN-24 [CONFIRMED 2026-12-05]:** Row 0 of a tile leaves first. Column c gives C[i][c] in cycle T + 2N + p*N + i + c, for i = 0 .. N - 1 (RA-AR-01, PRD D17).

### 5.4 c_din

**RA-FN-30:** When `c_din` is zero, C must be equal to the product sum of RA-FN-01.
**RA-FN-31 [DECIDED] [REVISED 2026-12-03]:** `c_din` must be added to the sum. The result is C[i][c] = (sum of the products of this tile) + `c_din` for that element. Saturation to 2 x DIN_WIDTH bits is done only for the final tile of a pair (RA-FN-04). `sub_sys` connects `c_din` to zero, or to the loop-back of the partial sums, through a mux selected by the parameter `LOOPBACK_EN` (D5).
**RA-FN-33 [REVISED 2026-12-03]:** Timing of `c_din` (derived from RA-TM-03, 2026-12-03). The element C[i][j] of tile pass p leaves the bottom of column j at cycle p x N + i + j + N. Tile pass p + 1 starts N cycles later, so A[i] reaches PE(0,j) at cycle (p + 1) x N + i + j. This is the same cycle. Therefore, for tiles that follow each other with a period of N, the loop-back needs **no delay buffer**: the registered output of the bottom of column j connects directly to `c_din[j]`. The first tile pass of a pair must see zero on `c_din`. The `c_din` mux in `sub_sys` selects zero for that pass. The width of the loop-back path and `c_din` is ACC_WIDTH (D15). Only the final tile saturates. **[CONFIRMED 2026-12-05]** `tb/sa_core/core_tb.sv` confirms this for N = 2, 3, 4 and 8 with the tile passes back to back. The loop-back is valid only when the tiles of one pair are back to back: a stall inside a pair is not allowed (RD-CTL-02, RD-CTL-03). The legacy design (`../../legacy/systolic2x2`) has a Part 2 loop-back, but it is a fixed 2x2 design. It does not answer this for N, M in general.
**RA-FN-32:** The default is to drive `c_din` with zero at all times. The module must give a correct result for this case.

## 6. PE Requirements

**[REVISED 2026-12-03]** Section 6 follows D1 and D4. RA-PE-05 and RA-PE-07 are replaced. The numbers stay the same.

**RA-PE-01:** Each PE must multiply two signed DIN_WIDTH values. The product has 2 x DIN_WIDTH bits.
**RA-PE-02:** Each PE must add the product to the partial sum from the PE above in a signal of ACC_WIDTH bits. ACC_WIDTH = 2 x DIN_WIDTH + clog2(`M_MAX`) + 1. The sum must be exact inside the array. The PE does not saturate. The `sub_sys` output stage saturates the final tile (RA-FN-04, D26).
**RA-PE-03:** Each PE must pass `a` to the right with a delay of one cycle. Each PE must pass the B preload value to the bottom with a delay of one cycle.
**RA-PE-04:** Each PE must pass the tile flag with the same delay as the A data.
**RA-PE-05 [REVISED 2026-12-04, D24] (double-buffered B):** Each PE must have an inactive weight register and an active weight register (a double buffer), and a forward stage for the B preload value. The inactive register loads the B preload value when the load strobe is high. The active register gives the weight for the multiply. When the swap strobe is high, the multiply uses the inactive register in the same cycle and the active register takes it. The swap must not stop the multiply and must not need an idle cycle.
**RA-PE-10 [REVISED 2026-12-04, D24] (reference implementation, `src/pe.sv`. Other implementations are allowed if they follow RA-PE-12):** Three registers: `b_q_o` (forward stage, loads `b_i` in every cycle), `b_inact_q` (loads `b_i` only when `ld_i` is high) and `b_act_q` (active). In the swap cycle the multiplier uses `b_inact_q`. **Why a load strobe:** all PEs of a column see their B row in the same cycle (the rows shift down together), but A reaches the lower rows later (diagonal skew), so each PE swaps at a different cycle (T + N + p*N + r + c). The inactive register keeps the row between its load and its swap. The first PE version (M1, PRD D22: no load strobe, the forward stage was the inactive register) gives wrong results in an array: a cycle-accurate model gave 4 of 12 correct results at N = 2 and 0 of 48 at N = 4. With the strobe the model gave 100 % for N = 2, 3 and 4. The load strobe of PE(r,c) is high in cycle T + N - 1 + p*N + c (the same cycle for all rows).
**RA-PE-11 [REVISED 2026-12-04, D24] (PE interface):** Parameters `DIN_WIDTH`, `ACC_WIDTH`. Inputs `clk`, `rst_n`, `ld_i`, `swap_i`, `a_i`, `b_i` (signed DIN_WIDTH), `c_i` (signed ACC_WIDTH). Outputs `ld_q_o`, `swap_q_o`, `a_q_o`, `b_q_o`, `c_q_o`, all registered (latency 1 cycle). `c_q_o = c_i + a_i x weight`. The PE has no valid input and no saturation.
**RA-PE-12 [REVISED 2026-12-04, D24] (PE cycle-accurate contract):** The PE testbench `tb/pe/pe_tb.sv` checks this contract. Any implementation that follows it passes the testbench. The PE has three B registers: the forward stage (`b_q_o`), the inactive register I and the active register W. At each rising edge of `clk` with `rst_n` high:
1. `a_q_o`, `b_q_o`, `swap_q_o` and `ld_q_o` take `a_i`, `b_i`, `swap_i` and `ld_i`.
2. The weight W of this cycle is defined as follows. If `swap_i` is high, W is the value of I in this cycle (before the edge). If `swap_i` is low, W is the weight of the previous cycle.
3. `c_q_o` takes `c_i + a_i x W`. The result is exact and signed. The PE does not saturate.
4. If `ld_i` is high, I takes `b_i`. If `ld_i` and `swap_i` are both high, step 2 uses the old value of I.
With `rst_n` low, the reset acts at once, with no clock edge. All outputs are 0. I is 0. W is 0. A weight of 0 must load like any other weight. The PE has no valid input.
**RA-PE-06:** The PE must not need an idle cycle between two tiles or between two matrix pairs.
**RA-PE-07 [REVISED 2026-12-03]:** The preload of the next tile must not change the active B register. A new B value must not overwrite an active value before the tile flag arrives.
**RA-PE-08 [DECIDED]:** The multiplier must have no pipeline stage. The multiply and the add must be done in one cycle.
**RA-PE-09:** All registers must clear on reset.

## 7. Control Flag Propagation

**RA-CT-01 [REVISED 2026-12-04, D25]:** The swap strobe of PE(r,c) is high in cycle T + N + p*N + r + c (the first A element of tile pass p at this PE). The load strobe of PE(r,c) is high in cycle T + N - 1 + p*N + c (the same cycle for all rows). Both strobes pass through registers (RA-PE-04, RA-CT-02).
**RA-CT-02:** The flag must go through the PE registers (see RA-PE-04). The design must not use one long combinational path from `in_valid` to all PEs.
**RA-CT-03 [REVISED 2026-12-04]:** `out_valid` must be high in cycle T + 4N - 2 + p*N. The valid window of column c (`c_dout` not forced to zero) is the cycles T + 2N + c to T + 2N + c + P*N - 1 for a burst of P tile passes.

```
 Flag timing for N = 3 (relative cycle after in_valid at PE 0,0):

            col 0   col 1   col 2
   row 0      +0      +1      +2
   row 1      +1      +2      +3
   row 2      +2      +3      +4        (= r + c)
```

## 8. Timing

### 8.1 Example from the assignment: N = 2, M = 2

```
 Cycle:           0   1   2   3   4   5   6   7   8
 Matrix 1 (alpha x beta = gamma), Matrix 2 (A x B = C)

 c_dout[0]:                           g11 g21 C11 C21  .
 c_dout[1]:                               g12 g22 C12 C22
 out_valid:                                    1       1
                                              ^       ^
                                       first C ready  second C ready
                                       (cycle 6)      (cycle 8 = 6 + M)
```

**RA-TM-01 [REVISED 2026-12-04]:** For N = 2 and a burst of two tile passes with T = 0 (cycle 0 = the cycle `in_valid` rises with the first B preload row), the first `out_valid` comes at cycle 6 and the second at cycle 8. This matches Figure 6 of the assignment.
**RA-TM-02 [REVISED 2026-12-03]:** In a continuous stream, the distance between two tile passes must be N cycles. The distance between two matrix pairs must be ceil(M/N) x N cycles (D2). For M = N this is M cycles, as before. `out_valid` is high for the last C element of each tile pass (the array does not know the pair end, D19). `sub_sys` decides which tile pass is the final one of a pair.
**RA-TM-03 [REVISED 2026-12-04]:** The element C[i][c] of tile pass p leaves at cycle T + 2N + p*N + i + c. This is N cycles after the first A row. `tb/systolic_array/sa_tb.sv` checks this in simulation for N = 2, 3, 4 and 8 (RA-AR-01).
**RA-TM-04:** The designer must measure T0 and the latency from `in_valid` to `out_valid` for N = 2, 3, 4 and 8, and for M = N, N + 1, 16 and 256 (M must be N or more). The design report must give the formula.
**RA-TM-05 [REVISED 2026-12-03, D14]:** M of 1 or more is supported. Old rule (M of N or more): one output column needs N cycles for one matrix pair, and a new pair arrived every M cycles. With tiles, each pass takes N cycles and the zero-pad fills the last tile, so M less than N no longer makes two outputs conflict in one column. The old rule is removed.

### 8.1b Cycle-accurate contract of the array (RA-AR-01)

**RA-AR-01 [NEW 2026-12-04, D25, D26]:** `tb/systolic_array/sa_tb.sv` checks this contract. Any implementation that follows it passes the testbench. T is the first cycle of a burst (`in_valid` rises). A burst has P tile passes. In the formulas, p = 0 .. P - 1 and i, k, c = 0 .. N - 1.

| Signal | Cycle | Content |
|---|---|---|
| `in_valid` | T .. T + N + P x N - 1 | High. Low in all other cycles of the test, and low for at least one cycle between bursts |
| `b_din[c]` | T + p x N + (N - 1 - k) + c | B_p[k][c] |
| `a_din[k]` | T + N + p x N + i + k | A_p[i][k] |
| `c_din[c]` | T + N + p x N + i + c | X_p[i][c], added to the sum |
| `c_dout[c]` | T + 2N + p x N + i + c | X_p[i][c] + sum over k of A_p[i][k] x B_p[k][c], exact |
| `out_valid` | T + 4N - 2 + p x N | 1 |

In every other cycle `c_dout[c]` = 0 and `out_valid` = 0. The data on `a_din`, `b_din` and `c_din` in the cycles that the table does not list is ignored (the testbench drives random values). With `rst_n` low the reset acts at once: `c_dout` and `out_valid` are 0, and a burst in flight is lost. The first burst after the reset must work.

### 8.1c Blocks of milestone M3 (RA-DS-01, RA-SAT-01, RA-ACC-01, RA-CORE-01)

**[NEW 2026-12-05, D27]** The M3 blocks add the tile passes of a matrix pair and give the final rows. Each block has its own testbench. The same testbench tests `src/` and `rtl/`.

**RA-DS-01 (`out_deskew`, `tb/out_deskew/ds_tb.sv`):** `row_o[c](t) = col_i[c](t - (N-1-c))`. Column N-1 is a wire. Column 0 has N-1 registers. Reset clears the registers at once. Signed, W bits. No valid signal. (RD-OUT-01, RD-OUT-02)

**RA-SAT-01 (`sat_out`, `tb/sat_out/sat_tb.sv`):** Combinational. `y_o[i]` = `MAX_OUT` if `x_i[i]` > `MAX_OUT`; `MIN_OUT` if `x_i[i]` < `MIN_OUT`; else `x_i[i]` (low OUT_W bits). `MAX_OUT` = 2^(OUT_W-1) - 1. `MIN_OUT` = -2^(OUT_W-1). IN_W is greater than OUT_W. No wrap. (RA-FN-04, RD-OUT-07, VA-DT-05)

**RA-ACC-01 (`out_acc`, `tb/out_acc/acc_tb.sv`):** Adds the result rows of the tile passes of one pair (used when `LOOPBACK_EN` = 0). A pass has N rows, one row in each cycle (`valid_i` high). `first_i` and `last_i` are constant for the N rows of a pass. At each rising edge with `valid_i` high: `i` = the number of `valid_i` cycles since `valid_i` went high, modulo N. `s` = (`first_i` ? 0 : acc[i]) + `row_i`, exact, for each column. acc[i] = `s`. If `last_i` is high, `sum_o` = `s` and `valid_o` = 1 in the next cycle. In every other cycle `sum_o` = 0 and `valid_o` = 0. Latency: 1 cycle. A burst of `valid_i` is a multiple of N cycles. Reset clears all.

**RA-CORE-01 (`sa_core`, `tb/sa_core/core_tb.sv`):** The core has the array (RA-AR-01), the `c_din` loop-back mux (`LOOPBACK_EN`), `out_deskew`, `out_acc` or a register stage, and `sat_out`. Ports: `in_valid`, `a_din[]`, `b_din[]` as the array. The array `c_din` is made inside. `tile_first_i`: one-cycle strobe in the cycle of the first A row at PE(0,0) of the first tile pass of a pair (cycle T + N + p x N). `tile_last_i`: the same, for the last tile pass of a pair. A pair with one pass has both strobes in the same cycle. Outputs: `row_o[c]` (signed, 2 x DIN_WIDTH, saturated) and `row_valid_o`. Let S be the cycle of the first A row of the last pass of a pair. Row i of C is on `row_o` at cycle S + 2N + i, with `row_valid_o` high, for i = 0 .. N - 1. C[i][c] = saturate( sum over the passes of the pair and over k of A_t[i][k] x B_t[k][c] ). In every other cycle `row_o` = 0 and `row_valid_o` = 0. `LOOPBACK_EN` = 0 and 1 give the same output. With `LOOPBACK_EN` = 1, `c_din[c]` is 0 in the first pass of a pair (window delayed by c), and the array output of the same cycle in the other passes (no delay buffer, RA-FN-33).


### 8.2 Back-to-back operation

**RA-TM-10:** The module must accept one matrix pair after another with no idle cycle.
**RA-TM-11:** The data of one matrix pair must not change the result of the next pair.
**RA-TM-12 [DECIDED]:** Idle cycles between matrix pairs are not expected. If they occur, the PE shifts zero in as data. A zero adds nothing to the sum. The result of the pairs must stay correct.

## 9. Reset

**RA-RS-01 [DECIDED]:** `rst_n` is active low. The reset must assert asynchronously. Use `always_ff @(posedge clk or negedge rst_n)` style. In `sub_sys`, the release of `rst_n` comes from the reset synchronizer of the `sr_clk` domain. In a stand-alone test, the testbench must release `rst_n` away from the active clock edge (just after an edge).
**RA-RS-02:** After reset, `c_dout` must be zero and `out_valid` must be low.
**RA-RS-03:** A reset in the middle of operation must clear the accumulators, the result buffers, the data registers and the flags.
**RA-RS-04:** After reset, the first matrix pair must give a correct result.

## 10. Coding Quality

**RA-QA-01:** Use synthesizable SystemVerilog.
**RA-QA-02:** Use `always_ff` and `always_comb`. Use non-blocking assignments in `always_ff`.
**RA-QA-03:** Declare data as `logic signed`. Do not mix signed and unsigned values in one expression.
**RA-QA-04:** Use `generate` loops for the mesh. The design must work for N = 2, 3, 4 and 8, and for DIN_WIDTH = 8 and 16.
**RA-QA-05:** The design must have no latch and no combinational loop.
**RA-QA-06 [DECIDED]:** The SpyGlass lint run must give no error.
**RA-QA-07:** Each module must have a header comment with the function, the ports and the latency.

## 11. Plan for the MxN Design

### 11.1 Phases

```mermaid
flowchart LR
    P1["Phase 1<br/>N x N WS mesh<br/>K tiling + c_din loop-back<br/>(this document, REVISED)"] --> P2["Phase 2<br/>ROWS x COLS mesh<br/>(rectangular)"]
```

| Phase | Content | Entry condition |
|---|---|---|
| 1 | **[REVISED 2026-12-03]** N x N WS mesh. K tiling for M above N. The `c_din` loop-back is part of Phase 1 (D5). Ports: no tile-flag port (D19) | Start now |
| 2 | Parameters `ROWS` and `COLS` replace `N`. A column has ROWS elements. A row has COLS elements. C is ROWS x COLS | Phase 1 passes all tests |
| 3 | Merged into Phase 1 by D5 | - |

### 11.2 Rules for Phase 1 code (to make Phase 2 easy)

**RA-PL-01:** Use the names `ROWS` and `COLS` in the mesh code. Set `localparam ROWS = N` and `localparam COLS = N`.
**RA-PL-02:** Size the A-side ports and delays with `ROWS`. Size the B-side ports, the column logic and `c_dout` with `COLS`.
**RA-PL-03:** Do not use `N` for a loop that is only for rows or only for columns.
**RA-PL-04:** Write the output skew rule as a function of `COLS`. Write the input skew rule as a function of `ROWS` and `COLS`.
**RA-PL-05:** Do not put any assumption of `ROWS` = `COLS` in the PE code.

### 11.3 Effect of Phase 2 on the sub-system

In Phase 2, `BUS_WIDTH` is no longer 2 x DIN_WIDTH x N. One input word has ROWS + COLS elements. One output word has COLS elements of 2 x DIN_WIDTH bits. The designer must change the packing logic and the FIFO width in `sub_sys`. The assignment does not require this change.

---

# PART B: VERIFICATION REQUIREMENTS

## 12. Verification Environment

The verification engineer can see all the ports, including `in_valid` and `out_valid`. The testbench is cycle-accurate.

```mermaid
flowchart TB
    subgraph TB["Testbench"]
        GEN["Sequence generator<br/>(A, B, M, gaps)"]
        SK["Skew generator<br/>(a_din, b_din, in_valid)"]
        DRV["Input driver"]
        MODEL["Reference model<br/>C = A x B (16-bit signed)<br/>and expected timing"]
        MON["Output monitor<br/>(c_dout, out_valid every cycle)"]
        SB["Scoreboard"]
        AS["Assertions (SVA)"]
        COV["Coverage"]
    end
    DUT["systolic_array (DUT)"]
    GEN --> SK --> DRV --> DUT
    GEN --> MODEL
    DUT --> MON
    MON --> SB
    MODEL --> SB
    DUT -.-> AS
    DUT -.-> COV
```

**VA-ENV-01:** The skew generator must follow the rule of RA-FN-10. Put the rule in one function.
**VA-ENV-02:** The monitor must sample `c_dout` and `out_valid` in each cycle. It must not sample only when `out_valid` is high.
**VA-ENV-03:** The reference model must use signed arithmetic. It must saturate the exact sum (plus `c_din`) to the signed range of 2 x DIN_WIDTH bits.
**VA-ENV-04:** The reference model must also give the expected cycle of each C element (see RA-TM-03).
**VA-ENV-05:** The testbench must have the parameters `N`, `DIN_WIDTH`, `M` and the skew rule. They must be easy to change.

## 13. Verification Requirements

### 13.1 Function

| ID | Requirement | Method |
|---|---|---|
| VA-FN-01 | A single matrix pair gives the correct N x N result | Scoreboard |
| VA-FN-02 | The 2 x 2 case of Figure 6 (two matrix pairs, M = 2) gives the same cycle pattern as the figure | Directed test |
| VA-FN-03 | M = 1 and M = N give correct results (REVISED D14) | Directed test |
| VA-FN-04 | M = N, M = N + 1 and M = `M_MAX` give correct results | Directed test |
| VA-FN-05 | M less than N gives correct results (REVISED D14: not an optional negative test any more) | Directed test |
| VA-FN-06 | Each of N = 2, 3, 4 and 8, and DIN_WIDTH = 8 and 16, gives correct results | Regression |
| VA-FN-07 | Random data and random M give correct results for 1000 matrix pairs or more | Random test |

### 13.2 Timing

| ID | Requirement | Method |
|---|---|---|
| VA-TM-01 | For N = 2 and M = 2, `out_valid` is high at cycle 6 and cycle 8 | Directed test |
| VA-TM-02 | **[REVISED 2026-12-03, D19]** In a continuous stream, the distance between two tile passes is N cycles. The distance between two matrix pairs is ceil(M/N) x N cycles | Assertion |
| VA-TM-03 | Each C element leaves at the expected cycle (RA-TM-03) | Scoreboard |
| VA-TM-04 | Column c starts one cycle after column c - 1 | Assertion |
| VA-TM-05 | `out_valid` is high for one cycle only | Assertion |
| VA-TM-06 | The latency from `in_valid` to `out_valid` is the same for each matrix pair with the same N and M, and it matches the design report | Scoreboard |
| VA-TM-07 | `c_dout` is zero in each cycle outside of the output window | Assertion |

### 13.3 Back-to-back and stream

| ID | Requirement | Method |
|---|---|---|
| VA-ST-01 | Matrix pairs with no gap give correct results | Directed and random test |
| VA-ST-02 | The data of one pair does not affect the next pair (use a pair with large values, then a pair of zeros) | Directed test |
| VA-ST-03 | Different M values in a row give correct results | Random test |
| VA-ST-04 | Idle cycles (zero data) between pairs and inside a pair give correct results | Directed test |
| VA-ST-05 | The number of `out_valid` pulses equals the number of `in_valid` pulses at the end of the test | Scoreboard |

### 13.4 Data

| ID | Requirement | Method |
|---|---|---|
| VA-DT-01 | All zero values give zero output | Directed test |
| VA-DT-02 | All +127 and all -128 values give correct results | Directed test |
| VA-DT-03 | (-128) x (-128) products give correct results | Directed test |
| VA-DT-04 | Alternating sign data gives correct results | Directed test |
| VA-DT-05 | A sum outside the 16-bit range saturates as the model shows (large M, extreme values). Test both the positive and negative limit | Directed test |
| VA-DT-06 | Identity matrix for A or B gives the other matrix | Directed test |
| VA-DT-07 | Output has no X or Z after reset | Assertion |

### 13.5 Reset and c_din

| ID | Requirement | Method |
|---|---|---|
| VA-RS-01 | After reset, `c_dout` is zero and `out_valid` is low | Directed test, assertion |
| VA-RS-02 | A reset in the middle of a matrix pair clears all data. The next pair is correct | Directed test |
| VA-RS-03 | A reset at each stage (during input, during output, between pairs) is safe | Random test |
| VA-RS-06 | A reset can assert at any time, also between clock edges. The outputs clear without waiting for a clock edge. The release is done just after a clock edge | Directed test |
| VA-RS-04 | With `c_din` = 0, the result is correct | All tests |
| VA-RS-05 | With `c_din` not zero, C = sum + `c_din`. Use the timing of RA-FN-33 after it is checked | Directed test |

### 13.6 PE-level tests

| ID | Requirement | Method |
|---|---|---|
| VA-PE-01 | The PE multiplies and accumulates signed values correctly | Unit test |
| VA-PE-02 | **[REVISED 2026-12-03]** The tile flag exchanges the two B registers in the same cycle. The multiply uses the old B value before the exchange and the new B value after it, with no idle cycle | Unit test |
| VA-PE-03 | `a`, `b` and the flag leave the PE with a delay of one cycle | Unit test |
| VA-PE-04 | The result buffer does not lose data when a new pair arrives | Unit test |

## 14. Assertions

**VA-AS-01:** After the first `in_valid`, `out_valid` must come after the latency of the design report, and not before.
**VA-AS-02:** `out_valid` must not be high when no `in_valid` was given before it.
**VA-AS-03:** `c_dout` must not have X or Z when `rst_n` is high.
**VA-AS-04:** The testbench must not give `in_valid` two times in less than M cycles. (Protocol check on the testbench.)
**VA-AS-05:** `in_valid` is not X.
**VA-AS-06 [REVISED 2026-12-03, D19]:** `in_valid` must not go low inside a matrix pair. After `in_valid` falls, the next rise starts a new counter phase at zero. The testbench must follow this rule. A directed negative test (a gap inside a tile) must show the effect and is not a pass or fail test.
**VA-AS-07 [D19]:** The swap flag at PE(0,0) must be high exactly in each N-th cycle of `in_valid` and not otherwise.

## 15. Coverage

| Item | Bins |
|---|---|
| M | 1, 2 to N - 1, N, N + 1, multiple of N, not a multiple of N, M_MAX (REVISED D14) |
| N | 2, 3, 4, 8 |
| DIN_WIDTH | 8, 16 |
| Matrix spacing | back-to-back, with idle cycles |
| Data | zero, maximum positive, maximum negative, random |
| Sum | no saturation, positive saturation, negative saturation |
| Reset time | idle, during input, during output |
| Sequence | one pair, two pairs, long stream |
| PE position | each PE sees a non-zero product (use cross of N rows and N columns for N = 4) |

## 16. Test Order

1. Reset check (VA-RS-01).
2. The 2 x 2 test of Figure 6 (VA-FN-02, VA-TM-01).
3. M corners (VA-FN-03, VA-FN-04).
4. Data corners (VA-DT-01 to VA-DT-06).
5. Back-to-back stream (VA-ST-01 to VA-ST-03).
6. Random regression (VA-FN-07).
7. N and DIN_WIDTH sweep (VA-FN-06).
8. Reset during operation (VA-RS-02, VA-RS-03).
9. Open-point tests (VA-FN-05, VA-ST-04, VA-RS-05) after the open points are resolved.

## 17. Traceability

| Design requirement | Verification requirement |
|---|---|
| RA-FN-01..04 | VA-FN-01, VA-DT-01..06 |
| RA-FN-10..14 | VA-ENV-01, VA-FN-03..05 |
| RA-FN-20..24 | VA-TM-03..07 |
| RA-FN-30..32 | VA-RS-04, VA-RS-05 |
| RA-PE-01..09 | VA-PE-01..04, VA-ST-02 |
| RA-CT-01..03 | VA-TM-02, VA-TM-06, VA-AS-01, VA-AS-02 |
| RA-TM-01..05 | VA-TM-01, VA-TM-03, VA-FN-05 |
| RA-TM-10..12 | VA-ST-01..04 |
| RA-RS-01..04 | VA-RS-01..03, VA-DT-07 |
| RA-QA-04 | VA-FN-06 |
| RA-PL-01..05 | VA-FN-06 (Phase 2: repeat with ROWS not equal to COLS) |

## 18. Decisions and Open Points

### 18.1 Closed decisions

| No. | Item | Decision | ID |
|---|---|---|---|
| 1 | Overflow | Guard bits inside, saturate at the output | RA-FN-04, RA-PE-02 |
| 2 | Function of `c_din` | Added to the sum | RA-FN-31 |
| 3 | Idle cycles | Not expected. Zero data is shifted in if they occur | RA-TM-12 |
| 4 | Multiplier | No pipeline stage | RA-PE-08 |
| 5 | Reset | Asynchronous assert | RA-RS-01 |
| 6 | Lint tool | SpyGlass | RA-QA-06 |
| 7 | M | **[REVISED D14]** 1 or more | RA-FN-14, RA-TM-05 |
| 8 | `M_MAX` of the array | Set by `sub_sys`: min(256, `IN_FIFO_DEPTH`) | RA-IF-05 |
| 9 | Dataflow (D1) | Weight-stationary. PE has a double-buffered B storage element | RA-PE-05, 3.1, 3.3 |
| 10 | M above N (D2) | K tiling, last tile zero-padded. One pair every ceil(M/N) x N cycles | RA-FN-02, RA-TM-02 |
| 11 | B swap (D4) | Internal, from a tile flag. No `propagate` port, no weight reuse | RA-PE-05, RA-CT-01 |
| 12 | Tile sum (D5) | `c_din` loop-back or `out_acc`, selected by `LOOPBACK_EN` in `sub_sys` | RA-FN-31 |
| 13 | PE load strobe (D24) | PE has `ld_i`/`ld_q_o`. Inactive register loads on `ld_i`. Replaces D22 | RA-PE-05, 10..12 |
| 14 | `in_valid` (D25) | Rises with the first B preload row. Replaces D21 | RA-FN-12, RA-CT-01 |
| 16 | M3 blocks (D27) | `out_deskew`, `sat_out`, `out_acc`, `sa_core`. Tile position by strobes `tile_first_i`/`tile_last_i`. Core output: de-skewed, saturated rows | RA-DS-01, RA-SAT-01, RA-ACC-01, RA-CORE-01 |
| 15 | Saturation (D26) | The array does not saturate. `sub_sys` saturates the final tile | RA-FN-04, RA-IF-01 |

### 18.2 Deferred (check after the initial RTL or testbench is read)

| No. | Item | Reference |
|---|---|---|
| 1 | (closed 2026-12-03, D14: M of 1 or more) | RA-FN-14, RA-TM-05, VA-FN-05 |
| 2 | (closed 2026-12-04, D24: three B registers, load and swap strobes) | Section 3.3, RA-PE-10 |
| 3 | (closed 2026-12-05: one cycle for each row and column) | RA-FN-11 |
| 4 | (closed 2026-12-04, D25: `in_valid` rises with the first B row) | RA-FN-12 |
| 5 | (closed 2026-12-05: row 0 first) | RA-FN-24 |
| 6 | (closed 2026-12-05: `out_valid` at T + 4N - 2 + p*N, valid window of column c in RA-CT-03) | RA-FN-23 |
| 7 | (T0 closed 2026-12-05: C[i][c] at T + 2N + i + c, RA-TM-03. The latency of the whole sub-system is measured at M5) | RA-TM-03, RA-TM-04 |
| 8 | (closed 2026-12-05, M3: no delay buffer, tiles back to back) | RA-FN-33 |

### 18.3 Open points

None. O1, O2, O3 and O8 are closed (D14, D15, D19, D20 in `../PRD.md`). The items in 18.2 are deferred to simulation.

## 19. Change log

| Date | Change |
|---|---|
| 2026-12-05 | **M3.** New blocks and contracts: RA-DS-01, RA-SAT-01, RA-ACC-01, RA-CORE-01 (section 8.1c). PRD D27 |
| 2026-12-04 (b) | **M2.** PE v2 with load strobe (D24, replaces D22): RA-PE-05, 10, 11, 12. `in_valid` rises with the first B preload row (D25, replaces D21): RA-FN-12, RA-CT-01, RA-TM-01, RA-TM-03. The array is exact and does not saturate (D26): RA-IF-01, RA-FN-04, RA-PE-02, port table. New RA-AR-01 (array cycle-accurate contract). Reason: model showed the M1 PE fails in an array (RA-PE-10) |
| 2026-12-04 | Added RA-PE-12 (PE cycle-accurate contract) and marked RA-PE-10 as the reference implementation (`src/pe.sv`), D23 |
| 2026-12-03 (d) | O8 closed (D20: no `tile_done`, `sub_sys` counts `out_valid` pulses). RA-FN-12 first `in_valid` cycle decided from the legacy RTL (D21). Revised: RA-IF-01, RA-FN-12, 18.3 |
| 2026-12-03 (c) | O1 decided: option 2 (D19). `in_valid` stays a level, the array counts N valid cycles. Revised: Section 1 table, 3.3 note, `in_valid` row, RA-IF-01, RA-FN-12, RA-CT-01, RA-TM-02, 11.1 table, VA-TM-02, 18.3. Added VA-AS-06 (no gap inside a pair) and VA-AS-07 (swap flag every N-th valid cycle) in Section 14. New open item O8 |
| 2026-12-03 (b) | Assignment analysis (`../ref/tetramem_systolic_array_assignment.pdf`, pages 3 to 11): RA-FN-02 and `b_din` (bottom row first, column skew), RA-TM-03 (T0 = N), RA-FN-33 (loop-back needs no delay buffer). See PRD Section 8 |
| 2026-12-03 | Weight-stationary revision (D1 to D5 in `../PRD.md`). Revised: Section 1 table, 3.1, 3.3, 4.2 (`b_din`, `in_valid`), RA-IF-01, RA-FN-02, RA-FN-12..14, RA-FN-31, RA-FN-33, RA-PE-01..07, RA-CT-01, RA-TM-02, RA-TM-05, 11.1 plan, 18.1, 18.3. Not revised (still valid as written): RA-FN-01, RA-FN-04, RA-TM-01 (Figure 6 data point), RA-PE-08, RA-RS-*, Part B (VA-*) except that VA-PE-02 and VA-TM-02 / VA-TM-06 must be re-read with the tile flag and the new period. Part B has not been rewritten yet. Do this at milestone M1/M2 when O1 is closed |

