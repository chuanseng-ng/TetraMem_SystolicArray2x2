# Sub-System (sub_sys) RTL Design Requirements

Document style: ASD-STE100 (Simplified Technical English).
Purpose of the document: to give the RTL designer clear and testable requirements.
Companion document: `sub_sys_spec_requirements.md` (spec and verification requirements).

---

## 1. Scope

This document gives the requirements for the RTL design of `sub_sys`.
`sub_sys` multiplies matrices from a stream of data.
It uses an N x N systolic array.

Each requirement has an ID.
The ID format is `RD-<area>-<number>`.
The word **must** shows a mandatory requirement.
The word **can** shows an option.

**Note:** An item marked **[DECISION]** is a design choice. The spec does not give it. The designer must record the choice in the design report.
An item marked **[CONFIRM]** is not clear in the spec. Ask the course staff.
An item marked **[DEFERRED]** must be checked again after the initial RTL (or the initial testbench) is read. The listed default is used until then.
An item marked **[DECIDED]** is closed. The decision comes from the course owner.
An item marked **[KNOWN LIMITATION]** is a limit of this design. It is not a defect.
An item marked **[REVISED 2026-12-03]** was changed by the weight-stationary decisions D1 to D5 in `../PRD.md`. See the Change log (Section 15).
An item marked **[OPEN Ox]** is not decided. Ox is the open item number in `../PRD.md` Section 7. Do not assume an answer. Ask the owner.

---

## 2. Terms and Abbreviations

| Term | Meaning |
|---|---|
| N | Number of PE rows and PE columns |
| M | **[REVISED 2026-12-03, D13]** Inner dimension and number of words of one pair. A is N x M. B is M x N. M is the number of compute cycles with useful data. M has no required relation to N. The array needs ceil(M/N) x N cycles for one pair (zero-pad fills the rest) |
| PE | Processing element |
| CDC | Clock domain crossing |
| Launch | The cycle when the controller reads the first word of a matrix pair |
| In flight | A matrix pair that was launched and has not yet been written to the output FIFO |
| LAT | Number of `sr_clk` cycles from the last input word to the last output word. The designer measures this value |
| Credit | The right to launch one more matrix pair |

---

## 3. Architecture

### 3.1 Module hierarchy

```
sub_sys
 |-- async_fifo  u_in_fifo        (write: sys_clk, read: sr_clk)
 |-- rst_sync    u_rst_sys        (reset synchronizer, sys_clk)
 |-- rst_sync    u_rst_sr         (reset synchronizer, sr_clk)
 |-- sa_controller u_ctrl         (sr_clk)
 |-- data_align  u_align          (sr_clk)  K-tile buffer, A transpose, zero-pad, input skew
 |-- (mux)       c_din select     (sr_clk)  LOOPBACK_EN: 0 = zero, 1 = loop-back of partial sums
 |-- systolic_array u_sa          (sr_clk)  N x N WS PEs, double-buffered B
 |     `-- pe  [N][N]
 |-- out_deskew  u_deskew         (sr_clk)  output de-skew
 |-- out_acc     u_acc            (sr_clk)  tile accumulator, used when LOOPBACK_EN = 0
 `-- async_fifo  u_out_fifo       (write: sr_clk, read: sys_clk)
```

**[REVISED 2026-12-03]** The hierarchy above has `out_acc`, the `c_din` mux, and a larger `data_align` (D2, D3, D5).

**Note:** The names are examples. The designer can change them.
If a module from an earlier assignment part exists, the designer must reuse it.

### 3.2 Data path

```mermaid
flowchart LR
    DIN[/"din"/] --> IF["Input FIFO<br/>wr: sys_clk / rd: sr_clk"]
    IF -->|"word"| SPLIT["Split<br/>A part / B part"]
    SPLIT -->|"a_din[N], b_din[N]"| AL["Data Alignment Unit<br/>(K-tile buffer, A transpose,<br/>zero-pad, input skew)"]
    AL --> SA["WS Systolic Array<br/>N x N PEs, double-buffered B"]
    ZERO["0"] --> MX{"c_din mux<br/>LOOPBACK_EN (REVISED)"}
    LB["loop-back of<br/>partial sums"] --> MX
    MX --> SA
    SA -->|"c_dout[N]"| DS["Output De-skew"]
    DS -.->|"LOOPBACK_EN = 1"| LB
    DS -->|"one row per cycle"| ACC["out_acc<br/>(LOOPBACK_EN = 0)"]
    ACC --> PK["Pack to BUS_WIDTH<br/>(saturate on final tile)"]
    PK --> OF["Output FIFO<br/>wr: sr_clk / rd: sys_clk"]
    OF --> DOUT[/"dout"/]
    CT["Controller"] -. "read enable, in_valid" .-> IF
    CT -. "in_valid" .-> SA
    SA -. "out_valid" .-> CT
    CT -. "write enable" .-> OF
```

### 3.3 Control path

```mermaid
flowchart TB
    MM[/"M_minus_one"/] --> CAP["Capture register<br/>(sr_clk)"]
    CAP --> CNT["Word counter"]
    IFC["Input FIFO<br/>word count (sr_clk side)"] --> CHK{"Launch<br/>check"}
    OFC["Output FIFO<br/>free space (sr_clk side)"] --> CHK
    IFLT["In-flight counter"] --> CHK
    CHK -->|"go"| FSM["Controller FSM"]
    CNT --> FSM
    FSM -->|"rd_en"| IFO["Input FIFO read"]
    FSM -->|"in_valid"| SAO["Array"]
```

---

## 4. Top-Level Interface

**RD-IF-01:** The module must have the ports and widths below.

| Port | Dir | Width | Clock |
|---|---|---|---|
| `rst_n` | in | 1 | async |
| `sys_clk` | in | 1 | - |
| `sr_clk` | in | 1 | - |
| `M_minus_one` | in | 8 | quasi-static (see Section 9) |
| `din` | in | BUS_WIDTH | sys_clk |
| `wr_fifo` | in | 1 | sys_clk |
| `rd_fifo` | in | 1 | sys_clk |
| `in_fifo_full` | out | 1 | sys_clk |
| `dout` | out | BUS_WIDTH | sys_clk |
| `out_fifo_empty` | out | 1 | sys_clk |

**RD-IF-02 [REVISED 2026-12-03]:** The parameters must be `DIN_WIDTH` (default 8), `N` (default 4) and `BUS_WIDTH` (default 2 x DIN_WIDTH x N). The design must also have `LOOPBACK_EN` (select of the `c_din` mux, D5). The default value of `LOOPBACK_EN` is 1 (D16). The top-level port list does not change (RD-IF-01).

**RD-IF-03:** The design must give an elaboration error if `BUS_WIDTH` is not equal to 2 x DIN_WIDTH x N.

**RD-IF-04:** The design must not use a fixed value of 4 or 8 in the code. Use `N` and `DIN_WIDTH` and `generate` loops.

**RD-IF-05:** The code must use `module` and `parameter` (the assignment text has typing errors).

---

## 5. Clock and Reset

### 5.1 Clock domains

```
   sys_clk domain                              sr_clk domain
 +---------------------+                     +----------------------------+
 | input FIFO: write   |-- Gray wptr ------->| input FIFO: read           |
 |   in_fifo_full      |<-- Gray rptr -------|   controller               |
 |                     |                     |   alignment, array         |
 | output FIFO: read   |<-- Gray wptr -------| output FIFO: write         |
 |   out_fifo_empty    |-- Gray rptr ------->|                            |
 +---------------------+                     +----------------------------+
          Only Gray-coded pointers cross between the domains.
```

**RD-CLK-01:** The design must work for each ratio of `sys_clk` to `sr_clk`. The design must not assume a fixed ratio or a fixed phase.

**RD-CLK-02:** A signal that goes from one clock domain to the other must pass through a synchronizer. The only exceptions are the items in RD-CLK-04.

**RD-CLK-03:** A multi-bit value must not cross a domain directly. Use Gray code with a 2-flop synchronizer, or a handshake.

**RD-CLK-04:** `M_minus_one` belongs to the `sys_clk` domain (decided). It has no clock in the interface, so the design must treat it as a quasi-static input. The design must pass it through a 2-flop synchronizer into the `sr_clk` domain (see RD-M-05).

### 5.2 Reset

**RD-RST-01 [DECIDED]:** `rst_n` is active low. The reset must assert asynchronously. Use `always_ff @(posedge clk or negedge rst_n)` style for the reset of registers. Each clock domain must release the reset synchronously with a 2-flop reset synchronizer (asynchronous assert, synchronous release). This keeps the SpyGlass reset check clean.

**RD-RST-02:** The assert of the reset must work with a stopped clock. The release needs clock edges in the domain. The testbench must keep both clocks running for some cycles after `rst_n` goes high.

**RD-RST-03:** After reset, `out_fifo_empty` must be high and `in_fifo_full` must be low.

**RD-RST-04:** A reset in the middle of operation must clear all of these:
1. Both FIFOs (all pointers and synchronizers).
2. The controller state and all counters.
3. The alignment unit and de-skew registers.
4. The array accumulators.

**RD-RST-05:** After reset, the first matrix pair must give a correct result. Data from before the reset must not appear in the result.

**RD-RST-06:** There is no requirement that the input FIFO and the output FIFO come out of reset at the same time. The requirement is inside each FIFO: its write side and its read side must reset to the same empty state, so that the pointers are equal. After reset, no stale data may remain. The controller state and the in-flight counter must be clear. The testbench must wait for some cycles of both clocks after `rst_n` goes high before it drives the DUT.

---

## 6. Dual-Clock FIFO

### 6.1 Common requirements

**RD-FIFO-01:** Each FIFO must be a dual-clock FIFO with Gray-code pointers.

**RD-FIFO-02:** The depth must be a power of 2.

**RD-FIFO-03:** Each pointer must have one more bit than the address. This bit separates full from empty.

**RD-FIFO-04:** Each pointer must pass through a 2-flop synchronizer into the other domain.

**RD-FIFO-05:** The full flag must be generated in the write domain. The empty flag must be generated in the read domain.

**RD-FIFO-06:** The flags can be pessimistic (full early, empty late). The flags must never be optimistic. No overflow or underflow can occur.

**RD-FIFO-07:** A write while full must have no effect. A read while empty must have no effect.

### 6.2 Input FIFO

**RD-FIFO-10:** Width: `BUS_WIDTH`.

**RD-FIFO-11:** Write side: `sys_clk`. Write enable = `wr_fifo` and not full. Output `in_fifo_full`.

**RD-FIFO-12:** Read side: `sr_clk`. The controller reads.

**RD-FIFO-13 [DECIDED]:** The input FIFO depth must be the parameter `IN_FIFO_DEPTH`. The default is 128 words. The value must be a power of 2.
**RD-FIFO-15:** The largest M that the design supports is M_MAX = min(256, `IN_FIFO_DEPTH`).
**RD-FIFO-16 [KNOWN LIMITATION]:** With the default depth of 128, M_MAX is 128. M from 129 to 256 is not supported. Reason: the controller launches a matrix pair only when all M words are present (see RD-CTL-03). If M is more than the depth, the FIFO stays full, the controller waits for more words, and the system stops (deadlock). For M up to 256, set `IN_FIFO_DEPTH` to 256 or more. The design report must state this limit.

**RD-FIFO-14:** The read side must give the count of available words to the controller. The count is conservative (see RD-FIFO-06).

### 6.3 Output FIFO

**RD-FIFO-20:** Width: `BUS_WIDTH`.

**RD-FIFO-21:** Write side: `sr_clk`. The output capture logic writes.

**RD-FIFO-22:** Read side: `sys_clk`. Read enable = `rd_fifo` and not empty. Output `out_fifo_empty`.

**RD-FIFO-23:** The write side must give the free space to the controller. The value is conservative.

**RD-FIFO-24:** The depth must be at least N x MAX_INFLIGHT words, rounded up to a power of 2. The value is set after LAT is known (see RD-LAT-04). The output FIFO depth must also be a parameter (`OUT_FIFO_DEPTH`).

**RD-FIFO-25:** The output FIFO write must never occur when the FIFO is full. The credit rule in RD-CTL-06 gives this.

**RD-FIFO-26 [DECIDED]:** `dout` must be valid one `sys_clk` cycle after `rd_fifo` (registered read). A read when `out_fifo_empty` is high must have no effect.

### 6.4 Cycle-accurate contracts of milestone M4

**RD-AF-01 [NEW 2026-12-05, D28] (`async_fifo`, checked by `tb/async_fifo/fifo_tb.sv`):** Parameters `WIDTH` and `DEPTH` (a power of two, 4 or more). Write domain: `wr_clk`, `wr_rst_n`, `wr_en_i`, `wr_data_i`, `wr_full_o`, `wr_free_o` (`$clog2(DEPTH)+1` bits). Read domain: `rd_clk`, `rd_rst_n`, `rd_en_i`, `rd_data_o`, `rd_empty_o`, `rd_count_o` (`$clog2(DEPTH)+1` bits). The same module is the input FIFO and the output FIFO.
1. Write: at a rising edge of `wr_clk` with `wr_rst_n` high, if `wr_en_i` is high and `wr_full_o` is low, `wr_data_i` is stored. If `wr_full_o` is high, the write has no effect (RD-FIFO-07).
2. Read: at a rising edge of `rd_clk` with `rd_rst_n` high, if `rd_en_i` is high and `rd_empty_o` is low, the oldest word is taken. It is on `rd_data_o` in the next cycle (RD-FIFO-26). `rd_data_o` has any value in the other cycles. If `rd_empty_o` is high, the read has no effect.
3. The words come out in the order they went in. No word is lost or repeated (RD-FIFO-05).
4. The flags are never optimistic (RD-FIFO-06): `wr_full_o` low means there is space for one word. `rd_empty_o` low means there is at least one word. They can be late by a few cycles.
5. `wr_free_o` is never more than the true number of free words (RD-FIFO-23). `rd_count_o` is never more than the true number of stored words (RD-FIFO-14). `wr_free_o` = 0 forces `wr_full_o` high. `rd_count_o` = 0 forces `rd_empty_o` high.
6. After 8 cycles of each clock with no write and no read, the flags and the counts are exact.
7. Reset: with `wr_rst_n` low, `wr_full_o` is low and `wr_free_o` = DEPTH at once. With `rd_rst_n` low, `rd_empty_o` is high and `rd_count_o` = 0 at once. Each reset is held for at least one clock edge of its clock. The two resets can release at different times (RD-RST-06). After both are released, the FIFO is empty. The user starts traffic after both are released and some cycles have passed (the testbench waits 6 cycles of each clock).
8. CDC (RD-FIFO-01..04): only the two Gray-coded pointers cross, each through a 2-flop synchroniser with no logic between the flops. `wr_full_o` is made in the write domain and `rd_empty_o` in the read domain.

**RD-RS-01 [NEW 2026-12-05, D28] (`rst_sync`, checked by `tb/rst_sync/rsync_tb.sv`):** Parameter `STAGES` (2 or more). Ports `clk`, `arst_n_i`, `rst_n_o`. With `arst_n_i` low, `rst_n_o` is low at once. A clock is not necessary (RD-RST-02). With `arst_n_i` high, `rst_n_o` goes high at the STAGES-th rising edge of `clk` after `arst_n_i` went high, and not before (RD-RST-01). `sub_sys` uses one `rst_sync` for each clock domain.

---

## 7. Data Format

### 7.1 Input word

```
 BUS_WIDTH-1                                        0
 +----------------------------+----------------------------+
 |     N elements (part X)    |     N elements (part Y)    |
 +----------------------------+----------------------------+
   each element = DIN_WIDTH bits, signed
```

**RD-DAT-01:** The design must split the word into N elements of A and N elements of B.
**RD-DAT-02 [DECIDED]:** The upper half of `din` holds B: `din[BUS_WIDTH-1 : N*DIN_WIDTH]`. The lower half holds A: `din[N*DIN_WIDTH-1 : 0]`. In each half, element i is at `[i*DIN_WIDTH +: DIN_WIDTH]` (element 0 at the LSB). Put the rule in one function or one `localparam`.
**RD-DAT-03:** All elements must be signed. Declare them `logic signed`. Do not use unsigned arithmetic in the PE.
**RD-DAT-04 [REVISED 2026-12-03] (new):** The input format does not change (D3). Word k holds A column k and B row k. The alignment unit must collect the N words of one K tile (words t x N to t x N + N - 1). It must use the B parts, in order, as the N rows of the B tile for the preload. It must transpose the A parts: element i of word t x N + r goes to array row r at compute time step i. For words with an index of M or more (last tile), it must use zero for both A and B (D2).

### 7.2 Output word

**RD-DAT-10:** The design must pack N elements of 2 x DIN_WIDTH bits into one word of `BUS_WIDTH` bits.
**RD-DAT-11 [DECIDED]:** Each output word is one row of C. Column j of C is at `dout[j*2*DIN_WIDTH +: 2*DIN_WIDTH]`. **[REVISED 2026-12-03, D17]** The words of one pair come in the order row 0 first. Put the rule in one place in the code.
**RD-DAT-12:** The element order in `dout` must be the same rule as the element order in `din`.
**RD-DAT-13:** The design must give N output words for each matrix pair.

### 7.3 Array port ordering

**Note:** The array port `c_dout` is declared `[N-1:0]`. The ports `a_din` and `b_din` are declared `[0:N-1]`.

**RD-DAT-20:** Element index 0 must map to the same bit slice everywhere. The designer must not reverse the order by mistake when connecting `c_dout`.

---

## 8. Systolic Array and PE

### 8.1 Array

**RD-SA-01:** The array must have N x N PEs, built with `generate` loops.
**RD-SA-02:** The array interface must follow the assignment. It has `rst_n`, `clk`, `c_din[N]`, `a_din[N]`, `b_din[N]`, `in_valid`, `c_dout[N]` and `out_valid`.
**RD-SA-03:** `clk` must connect to `sr_clk`.
**RD-SA-04 [REVISED 2026-12-03]:** One matrix pair must need ceil(M/N) x N compute cycles (ceil(M/N) tile passes of N cycles, D2). Back-to-back pairs must give one result every ceil(M/N) x N cycles. For M = N this is M cycles.
**RD-SA-05:** `c_dout` must be zero when the data is not ready.
**RD-SA-06 [REVISED 2026-12-03] (was [DECIDED]: `c_din` tied to zero):** In `sub_sys`, `c_din` must come from a mux selected by the parameter `LOOPBACK_EN` (D5). With `LOOPBACK_EN` = 0, `c_din` must be zero at all times and `out_acc` must add the tile results. With `LOOPBACK_EN` = 1, `c_din` must carry the partial sums of the previous tile, and the first tile of each pair must see zero. In both modes the final output is N x N for inputs N x M and M x N. Timing (2026-12-03): the loop-back is a direct registered connection from the bottom of column j to `c_din[j]`, with no delay buffer, when the tiles of one pair are back-to-back (see RA-FN-33 in the array document). **[OPEN O3]** The path width is ACC_WIDTH (D15).

### 8.2 PE

**[REVISED 2026-12-03]** The PE is weight-stationary with a double-buffered B storage element (D1, D4). Full text: `systolic_array_rtl_and_verification_requirement.md` Section 6 (RA-PE-*).

**RD-PE-01 [REVISED]:** Each PE must multiply two signed DIN_WIDTH values (A and the active B) and add the product to the partial sum from the PE above.
**RD-PE-02 [REVISED]:** The product has 2 x DIN_WIDTH bits. The partial sum has ACC_WIDTH bits (RD-PE-03). The array output of the final tile has 2 x DIN_WIDTH bits.
**RD-PE-03 [DECIDED]:** ACC_WIDTH = 2 x DIN_WIDTH + clog2(M_MAX) + 1. The sum must be exact inside the array. The output must saturate to the signed range of 2 x DIN_WIDTH bits for the final tile. Wrap must not occur.
**RD-PE-04 [REVISED 2026-12-04, D24]:** Each PE must have an inactive and an active weight register (double buffer) and a forward stage for B. The load strobe loads the inactive register. The swap strobe makes the multiply use it, with no extra cycle between tiles or pairs. The preload of the next tile must not change the active register. Details: RA-PE-05 and RA-PE-12 of the array document.
**RD-PE-05:** The PE must pass `a` to the PE on the right and the B preload value to the PE below, each with a delay of one cycle.

```
            b[0]        b[1]
             |           |
   a[0] --> PE00 ----> PE01
             |           |
   a[1] --> PE10 ----> PE11
             |           |
          c_dout[0]  c_dout[1]       (example: N = 2)
```

---

## 9. Controller

### 9.1 Function

The controller:
1. decides when to start a matrix pair;
2. reads M words from the input FIFO, one for each cycle;
3. gives `in_valid` with the last word;
4. watches `out_valid` and controls the output write;
5. keeps the matrix pairs inside the safe limits of the FIFOs.

### 9.2 M_minus_one

**RD-M-01 [REVISED 2026-12-03, D14]:** M = `M_minus_one` + 1. M must be 1 or more, and not more than M_MAX (RD-FIFO-15). The range of M is 1 to M_MAX.
**RD-M-02:** The controller must copy `M_minus_one` into an `sr_clk` register at launch. The controller must use only the copy during the matrix pair.
**RD-M-03 [DECIDED] (Rule A):** `M_minus_one` has no FIFO. The testbench must keep the value stable until the controller has read all words of the matrix pair. A change of M therefore needs a gap in the stream (see REQ-M-07 in the spec document). Pairs with the same M can run with no gap.
**RD-M-05:** The design must pass `M_minus_one` through a 2-flop synchronizer per bit into the `sr_clk` domain. The design must use the synchronized value only at launch (RD-M-02). The testbench holds the value for at least 3 `sr_clk` cycles before the first word of the pair is written.

**RD-M-04 [REVISED 2026-12-03, D14]:** The design supports M from 1 to M_MAX, including M less than N. The zero-pad of the last tile (RD-DAT-04) gives this.

### 9.3 State machine

```mermaid
stateDiagram-v2
    [*] --> IDLE : reset
    IDLE --> FEED : launch_ok
    FEED --> FEED : word_count != M-1
    FEED --> FEED : last word AND launch_ok (back-to-back)
    FEED --> IDLE : last word AND NOT launch_ok
```

| State | Action |
|---|---|
| IDLE | Wait. Do not read the input FIFO. Array inputs are zero. |
| FEED | Read one word each cycle. Increment the word counter. At the last word, set `in_valid`. |

**Note:** A drain state is not necessary in the controller. The array and the output capture logic work independently after the last word (see Section 10).

### 9.4 Requirements

**RD-CTL-01:** The controller must read at most one word from the input FIFO in each `sr_clk` cycle.

**RD-CTL-02:** The controller must not stall inside a matrix pair. After launch, a word must be available in each cycle until the last word.
Reason: the array has no enable input. A bubble in the stream moves the data out of alignment.

**RD-CTL-03:** The controller must launch a matrix pair only when the input FIFO has at least M words. The count must be a conservative value.

**RD-CTL-04 [REVISED 2026-12-03, D19, D20]:** The controller must hold the array `in_valid` high for each cycle of the matrix pair, including the preload cycles and the zero-pad cycles, with no gap (RD-CTL-02). The array makes the tile boundary itself. The controller must mark the last tile of the pair for `sub_sys` (the `c_din` mux and the choice of the result window). It must find the final tile by counting the `out_valid` pulses of the array (one for each tile pass, D20). It knows the number of tiles, ceil(M/N), from M. The latency from launch to the first `out_valid` is LAT (measured, RD-LAT-01). The words for the zero-pad of the last tile are made in `data_align`. They are not read from the input FIFO.

**RD-CTL-05 [REVISED 2026-12-03]:** For back-to-back pairs, the controller must start the next pair in the cycle after the last word. The condition is: (words available) minus (words not yet read in the current pair) is at least the next M. This gives no gap in the array input. The controller reads M words from the FIFO. The array needs ceil(M/N) x N time steps. The controller must not start the next pair before `data_align` can accept it. **[DEFERRED]** The exact hand-shake. Check in M5.

**RD-CTL-06:** The controller must launch a matrix pair only when there is a credit:
1. The in-flight counter is less than MAX_INFLIGHT.
2. The output FIFO free space is at least N words for each pair in flight, including the new pair.

The in-flight counter increases at launch. It decreases when the output capture logic writes the last word of a pair.
Reason: the array has no stall. The result must have a place to go.

**RD-CTL-07:** The array inputs `a_din` and `b_din` must be zero when no matrix pair is in the feed state.

**RD-CTL-08 [REVISED 2026-12-03] [OPEN O2]:** The output windows of two matrix pairs must not overlap. With tiling, a pair takes at least N cycles (one tile pass), so the minimum launch distance is ceil(M/N) x N cycles. **[DEFERRED]** Check in simulation (M3/M5).

**RD-CTL-09:** The controller must not use the value of the word counter after reset until the first launch.
**RD-THR-01 [DECIDED] [REVISED 2026-12-03]:** In a steady stream (same M, input FIFO has data, output FIFO is read fast), the controller must start one matrix pair every ceil(M/N) x N `sr_clk` cycles (D2). For M = N this is M cycles. The launch limits of RD-CTL-06 must not stop this rate.

---

## 10. Alignment, Output Capture and Timing

### 10.1 Input alignment

**RD-ALN-01 [REVISED 2026-12-03]:** The alignment unit must first build the K tiles (RD-DAT-04: buffer N words, transpose A, zero-pad). Then it must delay the A stream of row r by r cycles. It must delay the B preload stream of column c by c cycles, and it must send the bottom row of the B tile first (assignment Figures 5 and 6; RA-FN-02). The exact skew rule is **[DEFERRED]** until the array is simulated (M2). The rule is a function of `ROWS` and `COLS` (RA-PL-04).
**RD-ALN-02:** The delay lines must be built with `generate` loops. They must not have a fixed size.
**RD-ALN-03:** The delay registers must clear at reset.
**RD-ALN-04:** Data of one matrix pair must not enter the result of the next pair. The delay lines must contain only valid data or zero.

```
 Input skew, N = 3 (cycle numbers shown for one word):

 a[0] ----------------------------> array row 0
 a[1] ---[D]----------------------> array row 1
 a[2] ---[D]---[D]----------------> array row 2
 (same rule for b[j] and array column j)       [D] = 1 cycle delay
```

### 10.2 Output de-skew and capture

**Note:** The array outputs a diagonal pattern. Each column has a different delay. See Figure 6 in the assignment.

**RD-OUT-01:** The output de-skew must give complete rows (or complete columns, see RD-DAT-11) in one cycle. For N = 2 it delays column 0 by one cycle.
**RD-OUT-02:** In general, the de-skew must delay column j by (N - 1 - j) cycles.
**RD-OUT-03 [REVISED 2026-12-03]:** The output capture must write N words to the output FIFO for each matrix pair (the result of the final tile). With `LOOPBACK_EN` = 1, the words of the earlier tiles go back to `c_din` and must not be written to the FIFO. With `LOOPBACK_EN` = 0, `out_acc` holds them and gives the sum after the final tile. It must write one word in each cycle of the result window.
**RD-OUT-04:** The result window is N consecutive cycles. It ends with `out_valid`. **[DEFERRED]** Check the window against the array module in simulation.
**RD-OUT-05:** The capture logic must not write any word outside the result window.
**RD-OUT-06:** The capture logic must not drop a word. The credit rule in RD-CTL-06 gives a free place for each word.
**RD-OUT-07 [NEW 2026-12-04, D26]:** The output stage must saturate the final tile. The array gives the exact sum in ACC_WIDTH bits (`c_dout`). Before the words go to the output FIFO, the output stage must saturate each element to the signed range of 2 x DIN_WIDTH bits. It must not saturate the tiles that go back to `c_din` (loop-back) or into `out_acc`. The output stage finds the final tile by counting the `out_valid` pulses (RD-CTL-04).

```
 Example, N = 2, M = 2 (from Figure 6, cycle numbers from the figure):

 Cycle:            4      5      6      7      8
 c_dout[0]       g11    g21    C11    C21     .
 c_dout[1]         .    g12    g22    C12    C22
 after de-skew:
 row word          .   {g11,   {g21,  {C11,  {C21,
                        g12}   g22}   C12}   C22}
 out_valid                      ^                ^
                                |                |
                         last row of g     last row of C
```

### 10.3 Latency

**RD-LAT-01:** The designer must measure LAT from simulation. LAT is the number of `sr_clk` cycles from the last word of a pair to `out_valid`.
**RD-LAT-02:** The design report must give LAT as a function of N and M.
**RD-LAT-03:** The design must match the assignment data point. For N = 2 and M = 2, the first result is ready at cycle 6, and the second at cycle 8.
**RD-LAT-04 [DECIDED] [REVISED 2026-12-03]:** MAX_INFLIGHT must be at least (LAT divided by the shortest pair period, rounded up) + 1. The shortest pair period is N cycles (M = N, one tile). Make MAX_INFLIGHT a parameter. LAT now depends on the number of tiles and on `LOOPBACK_EN`. Measure it for both modes (RD-LAT-01, 02).

**Note:** The value (LAT divided by M_min, rounded up) is the minimum for a correct result. The credit rule in RD-CTL-06 protects the output FIFO. The + 1 is needed for full throughput (RD-THR-01), because a pair is in flight for about M + LAT cycles.

### 10.4 Launch timing example

```
 sr_clk cycle:   0   1   2   3   4   5   6   7   8
 FSM state:     IDLE FEED FEED FEED FEED IDLE ...        (M = 4, no next pair)
 read word:      -   w0  w1  w2  w3   -
 in_valid:       0   0   0   0   1    0
                                     ^
                                     |
                           last word, one pulse for each pair
```

---

## 11. Flow Control Summary

```mermaid
flowchart TB
    S((Start)) --> A{"Input FIFO has<br/>>= M words?"}
    A -- no --> W1["Stay in IDLE"] --> A
    A -- yes --> B{"In-flight < MAX_INFLIGHT<br/>AND output space >=<br/>N x (in-flight + 1)?"}
    B -- no --> W2["Stay in IDLE"] --> B
    B -- yes --> L["Launch: copy M, read M words"]
    L --> C["in_valid with the last word"]
    C --> D["Array computes<br/>(cannot stop)"]
    D --> E["out_valid: write N words<br/>to output FIFO"]
    E --> F["In-flight counter - 1"]
    F --> S
```

| Condition | Result |
|---|---|
| Input FIFO full | `in_fifo_full` goes high. The testbench stops writing |
| Input FIFO has fewer than M words | Controller stays in IDLE |
| Output FIFO has no space for a new pair | Controller stays in IDLE |
| Output FIFO read is slow | Launches stop. No result is lost |

**Note:** No deadlock can occur if the input FIFO depth is at least M_max and the output FIFO depth is at least N words.

---

## 12. Coding and Quality Requirements

**RD-QA-01:** Use synthesizable SystemVerilog. Do not use delays (`#`) in the design.
**RD-QA-02:** Use `always_ff` for registers and `always_comb` for combinational logic.
**RD-QA-03:** Use non-blocking assignments in `always_ff`.
**RD-QA-04:** The design must have no latches and no combinational loops.
**RD-QA-05:** Each signal must have one driver and one clock domain.
**RD-QA-06:** Each state machine must have a defined default state.
**RD-QA-07 [DECIDED]:** The SpyGlass lint run must give no error. The SpyGlass CDC run must give no unresolved path.
**RD-QA-08:** The design must work for at least N = 2, 4 and 8, and DIN_WIDTH = 8 and 16 (with the elaboration check from RD-IF-03).
**RD-QA-09:** Each module must have a header comment. The comment must give the function, the ports, the clock and the latency.

---

## 13. Traceability to Verification Requirements

| Verification ID | Related design requirements |
|---|---|
| VR-01 Reset state | RD-RST-03 |
| VR-02 Correct result | RD-DAT-01..03, RD-PE-01..04, RD-OUT-01..03 |
| VR-03, VR-04, VR-05 M corners | RD-M-01, RD-CTL-03, RD-CTL-08 |
| VR-06 Back-to-back | RD-CTL-05, RD-PE-04 |
| VR-07 Different M | RD-M-02, RD-M-03 |
| VR-08 Word count | RD-DAT-13, RD-OUT-03, RD-OUT-05 |
| VR-09 Fast writer, slow reader | RD-CTL-06, RD-FIFO-24, RD-FIFO-25 |
| VR-10 Slow writer | RD-CTL-02, RD-CTL-03 |
| VR-11 Full flag | RD-FIFO-05, RD-FIFO-06 |
| VR-12, VR-13 Negative tests | RD-FIFO-07 |
| VR-14 Reset in operation | RD-RST-04, RD-RST-05 |
| VR-15, VR-16 Corners, overflow | RD-DAT-03, RD-PE-02, RD-PE-03 |
| VR-17 Clock ratios | RD-CLK-01..03, RD-FIFO-01..06 |
| VR-18 No X on `dout` | RD-RST-04, RD-ALN-03 |

---

## 14. Decisions and Open Points

### 14.1 Closed decisions

| No. | Item | Decision | ID |
|---|---|---|---|
| 1 | Packing of `din` | B upper half, A lower half, element 0 at the LSB | RD-DAT-02 |
| 2 | `dout` word | One row of C, element 0 at the LSB | RD-DAT-11 |
| 3 | `dout` timing | Valid one `sys_clk` cycle after `rd_fifo` | RD-FIFO-26 |
| 4 | Overflow | Guard bits inside, saturate at the output | RD-PE-03 |
| 5 | `M_minus_one` clock | `sys_clk`, 2-flop synchronizer into `sr_clk` | RD-CLK-04, RD-M-05 |
| 6 | Rule for `M_minus_one` | Rule A | RD-M-03 |
| 7 | Input FIFO depth | `IN_FIFO_DEPTH`, default 128 | RD-FIFO-13 |
| 8 | MAX_INFLIGHT | At least (LAT / M_min, rounded up) + 1 | RD-LAT-04 |
| 9 | Throughput | One pair every M `sr_clk` cycles in a steady stream | RD-THR-01 |
| 10 | Coherence of the two FIFOs | No requirement between them. Each FIFO is consistent inside | RD-RST-06 |
| 11 | Reset | Asynchronous assert, synchronous release in each domain | RD-RST-01 |
| 12 | Multiplier | No pipeline stage | RD-PE-08 |
| 13 | Lint and CDC tool | SpyGlass | RD-QA-07 |
| 14 | `c_din` in `sub_sys` | **[REVISED 2026-12-03]** Mux selected by parameter `LOOPBACK_EN` (zero or loop-back). Was: tied to zero | RD-SA-06 |
| 15 | Dataflow (D1) | Weight-stationary, PE with double-buffered B | RD-PE-01..05 |
| 16 | M above N (D2, D3) | K tiling, zero-pad of the last tile. Input format unchanged, transpose in `data_align` | RD-DAT-04, RD-ALN-01, RD-THR-01 |
| 18 | M4 blocks (D28) | `async_fifo` (registered read, counts) and `rst_sync`. Contracts RD-AF-01 and RD-RS-01 | RD-AF-01, RD-RS-01 |
| 17 | B swap (D4) | Internal, from a tile flag. No `propagate` port | RD-PE-04 |

### 14.2 Known limitations

| No. | Limitation | ID |
|---|---|---|
| 1 | At the default depth of 128, M_MAX is 128. M from 129 to 256 is not supported | RD-FIFO-15, RD-FIFO-16 |
| 2 | A change of M needs a gap in the stream (Rule A) | RD-M-03 |
| 3 | (removed 2026-12-03, D14: M less than N is now supported) | RD-M-04 |

### 14.3 Deferred (check after the initial RTL or testbench is read)

| No. | Item | Reference |
|---|---|---|
| 1 | (closed 2026-12-03, D14) | RD-M-04, RD-CTL-08 |
| 2 | Skew rule, `in_valid` cycle, column order, result window | RD-OUT-04 |
| 3 | Value of LAT | RD-LAT-01..03 (initial testbench) |

### 14.4 Open points

| No. | Item | Effect |
|---|---|---|
| 1 | (closed 2026-12-03, D17: row 0 first) | RD-DAT-11 |
| 2 | Output FIFO depth value | After LAT is known |
| 3 | (closed 2026-12-03, D20: `sub_sys` counts `out_valid` pulses) | RD-CTL-04 |
| 4 | (closed 2026-12-03, D14) | RD-M-01, RD-M-04, RD-CTL-08 |
| 5 | (closed 2026-12-03: loop-back path and `out_acc` are ACC_WIDTH (D15). `LOOPBACK_EN` default 1 (D16). Timing: no delay buffer) | RD-SA-06, RD-IF-02 |

## 15. Change log

| Date | Change |
|---|---|
| 2026-12-05 | **M4.** New contracts RD-AF-01 (`async_fifo`) and RD-RS-01 (`rst_sync`), section 6.4. PRD D28 |
| 2026-12-03 | Weight-stationary revision (D1 to D5 in `../PRD.md`). Revised: 3.1, 3.2, RD-IF-02, RD-DAT-04 (new), RD-SA-04, RD-SA-06, RD-PE-01..05, RD-CTL-04, RD-CTL-05, RD-CTL-08, RD-THR-01, RD-ALN-01, RD-OUT-03, RD-LAT-04, 14.1, 14.4. Not yet revised: RD-M-01, RD-M-04 (pending O2), RD-FIFO-24 and MAX_INFLIGHT numbers (pending LAT), Section 11 flow chart and Section 13 traceability (still correct at the level of detail given) |

