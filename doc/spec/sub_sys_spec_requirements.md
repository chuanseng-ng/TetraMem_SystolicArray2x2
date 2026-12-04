# Sub-System (sub_sys) Specification and Verification Requirements

Document style: ASD-STE100 (Simplified Technical English).
Purpose of the document: to show the spec requirements in a clear form for verification.

---

## 1. Scope

This document describes the `sub_sys` design under test (DUT).
The DUT multiplies matrices from a stream of data.
This document gives the spec requirements and the verification requirements.

The verification engineer treats the DUT as a black box.
Only the DUT ports are visible.
The internal signals `in_valid` and `out_valid` are not visible.

**Note:** Items marked **[CONFIRM]** are not clear in the spec. Ask the course staff or read the earlier parts of the assignment.
An item marked **[DEFERRED]** must be checked again after the initial RTL (or the initial testbench) is read. The listed default is used until then.
An item marked **[DECIDED]** is closed. The decision comes from the course owner.
An item marked **[KNOWN LIMITATION]** is a limit of this design. It is not a defect.
An item marked **[REVISED 2026-12-03]** was changed by the weight-stationary decisions D1 to D5 in `../PRD.md`. See the Change log (Section 13).
An item marked **[OPEN Ox]** is not decided. Ox is the open item number in `../PRD.md` Section 7. Do not assume an answer. Ask the owner.

---

## 2. Terms and Abbreviations

| Term | Meaning |
|---|---|
| DUT | Design under test (`sub_sys`) |
| N | **[REVISED 2026-12-03, D12]** Number of PE rows and PE columns (N x N mesh; a 2x2 array has N = 2). Also the number of elements in one column of A or one row of B |
| M | **[REVISED 2026-12-03, D13]** Inner dimension of the matrices and number of words of one pair. A is N x M. B is M x N. M is the number of compute cycles with useful data. M has no required relation to N. The array needs ceil(M/N) x N cycles for one pair (zero-pad fills the rest) |
| PE | Processing element |
| FIFO | First-in, first-out buffer |
| CDC | Clock domain crossing |
| Word | One value on the bus (`din` or `dout`) |
| Matrix pair | One matrix A and one matrix B. They give one matrix C |

---

## 3. System Overview

The DUT has four main blocks.
An input FIFO holds the data from the bus.
A controller, a data alignment unit and a systolic array do the computation.
An output FIFO holds the result for the bus.

### 3.1 Block diagram (ASCII)

```
        sys_clk domain                 sr_clk domain                sys_clk domain
      +----------------+      +----------------------------+      +----------------+
 din  |                |      |  Systolic Array Controller |      |                |
----->|   INPUT FIFO   |----->|              |             |      |  OUTPUT FIFO   |-----> dout
wr_fifo|  (write side)  |      |   Data Alignment Unit      |      |  (read side)   |
----->|                |      |              |             |      |                |<----- rd_fifo
      |                |      |   Systolic Array (N x N)   |----->|                |
in_fifo_full <---------|      +----------------------------+      |----------> out_fifo_empty
      +----------------+                                          +----------------+
             ^                                                           ^
             |                                                           |
        write: sys_clk | read: sr_clk              write: sr_clk | read: sys_clk
```

### 3.2 Block diagram (Mermaid)

```mermaid
flowchart LR
    subgraph SYS_IN["sys_clk domain"]
        DIN[/"din, wr_fifo"/]
        FULL[/"in_fifo_full"/]
    end
    subgraph SR["sr_clk domain"]
        IFIFO["Input FIFO"]
        CTRL["Systolic Array Controller"]
        ALIGN["Data Alignment Unit"]
        SA["Systolic Array N x N"]
        OFIFO["Output FIFO"]
    end
    subgraph SYS_OUT["sys_clk domain"]
        DOUT[/"dout, rd_fifo"/]
        EMPTY[/"out_fifo_empty"/]
    end
    DIN --> IFIFO
    IFIFO --> FULL
    IFIFO --> ALIGN
    CTRL -. controls .-> ALIGN
    CTRL -. controls .-> SA
    ALIGN --> SA
    SA --> OFIFO
    OFIFO --> DOUT
    OFIFO --> EMPTY
    MM[/"M_minus_one"/] --> CTRL
```

**Note:** Each FIFO has one write clock and one read clock.
The two clocks are different.
Therefore, each FIFO is a dual-clock FIFO.

---

## 4. Interface

### 4.1 Parameters

| Parameter | Default | Rule |
|---|---|---|
| `DIN_WIDTH` | 8 | Width of one matrix element, in bits |
| `N` | 4 | Number of PE rows and PE columns |
| `BUS_WIDTH` | 2 x DIN_WIDTH x N (= 64) | Must be equal to 2 x DIN_WIDTH x N |

**REQ-PAR-01:** The DUT must work for the default values (DIN_WIDTH = 8, N = 4).

### 4.2 Ports

| Port | Dir | Width | Clock | Description |
|---|---|---|---|---|
| `rst_n` | in | 1 | async | Reset. Active low. Asynchronous reset |
| `sys_clk` | in | 1 | - | Clock for data read and data write |
| `sr_clk` | in | 1 | - | Clock for the systolic array and the controller |
| `M_minus_one` | in | 8 | sys_clk (quasi-static) | Value of (M - 1) |
| `din` | in | BUS_WIDTH | sys_clk | Input data. One column of A and one row of B |
| `wr_fifo` | in | 1 | sys_clk | Write to input FIFO. Active high |
| `rd_fifo` | in | 1 | sys_clk | Read from output FIFO. Active high |
| `in_fifo_full` | out | 1 | sys_clk | Input FIFO is full. Active high |
| `dout` | out | BUS_WIDTH | sys_clk | Output data. N elements of matrix C |
| `out_fifo_empty` | out | 1 | sys_clk | Output FIFO is empty. Active high |

**Note:** The port list in the assignment has typing errors (`Module`, repeated `parameters`).
Use `module` and `parameter` in the code.

---

## 5. Clock Domains

```
 sys_clk domain                       sr_clk domain
+------------------------+          +--------------------------+
| write input FIFO       |  ======> | read input FIFO          |
| read  output FIFO      |  <====== | write output FIFO        |
| in_fifo_full           |          | controller               |
| out_fifo_empty         |          | data alignment unit      |
| din / dout             |          | systolic array           |
+------------------------+          +--------------------------+
          ====>  crosses through a dual-clock FIFO only
```

**REQ-CLK-01:** The two clocks must be independent.
**REQ-CLK-02:** The ratio of `sys_clk` to `sr_clk` can change at system level.
**REQ-CLK-03:** The DUT must give correct results for each clock ratio.

**Verification action:** Test the ratios listed in Section 11.

---

## 6. Data Format

### 6.1 Input word (`din`)

One input word has two parts.
One part has N elements of matrix A (one column).
The other part has N elements of matrix B (one row).
Each element is a signed number of DIN_WIDTH bits.

```
  BUS_WIDTH - 1                                                0
  +-------------------------------+-------------------------------+
  |   B: N elements (upper half)  |   A: N elements (lower half)  |
  |   (N x DIN_WIDTH bits)        |   (N x DIN_WIDTH bits)        |
  +-------------------------------+-------------------------------+
```

**REQ-DAT-01 [DECIDED]:** The upper half of `din` must hold the N elements of B: `din[BUS_WIDTH-1 : N*DIN_WIDTH]`.
**REQ-DAT-02 [DECIDED]:** The lower half of `din` must hold the N elements of A: `din[N*DIN_WIDTH-1 : 0]`.
**REQ-DAT-03 [DECIDED]:** In each half, element 0 is at the LSB side. Element i uses the bits `[i*DIN_WIDTH +: DIN_WIDTH]` of its half.

**Rule for the testbench:** Put the packing in one function. Then a change is easy to make.

### 6.2 Output word (`dout`)

One output word has N elements of matrix C.
Each element has 2 x DIN_WIDTH bits (16 bits by default).
Each element is a signed number.

```
  BUS_WIDTH - 1                                         0
  +-----------+-----------+-----------+-----------+
  | C elem N-1|    ...    | C elem 1  | C elem 0  |   (element 0 at the LSB)
  |  16 bits  |           |  16 bits  |  16 bits  |
  +-----------+-----------+-----------+-----------+
```

**REQ-DAT-10 [DECIDED]:** Each output word must hold one row of C.
**REQ-DAT-11 [DECIDED]:** Element j of the row (column j of C) must be at `dout[j*2*DIN_WIDTH +: 2*DIN_WIDTH]`. Element 0 is at the LSB.
**REQ-DAT-12 [DECIDED] [REVISED 2026-12-03, D17]:** The N words of one matrix pair come in the order row 0 first, then row 1, up to row N-1.

### 6.3 Arithmetic limit

**REQ-ARITH-01 [DECIDED]:** The DUT must try to prevent a wrap of the sum. It must keep the sum exact inside with extra (guard) bits.
**REQ-ARITH-02 [DECIDED]:** If the exact sum is outside the range of a signed number of 2 x DIN_WIDTH bits, the DUT must saturate. The output is then the nearest limit (-32768 or +32767 for 16 bits).

**Note:** Guard bits alone cannot prevent overflow at the output. The output element has only 2 x DIN_WIDTH bits. One product can be 16384 at most. Two such products give 32768. This is more than +32767, the largest signed 16-bit value. **[REVISED 2026-12-04]** (The earlier text said 128 products. That was wrong.) Saturation is the way to prevent a wrap.

---

## 7. Matrix Operation

### 7.1 Equation

The DUT calculates C = A x B.
A is an N x M matrix.
B is an M x N matrix.
C is an N x N matrix.

```
C[i][j] = SUM over k = 0 .. M-1 of ( A[i][k] * B[k][j] )
```

### 7.2 Input sequence

The DUT receives M input words for each matrix pair.
Word k holds column k of A and row k of B.

```
        Matrix A (N x M)                 Matrix B (M x N)
      k=0   k=1  ...  k=M-1            j=0 .. j=N-1
     +---+---+-----+---+            +---+-----+---+
 i=0 |   |   |     |   |      k=0   | row 0     |  <-- in word 0
 ..  |   |   |     |   |      k=1   | row 1     |  <-- in word 1
 i=N-1|  |   |     |   |      ...   |  ...      |
     +---+---+-----+---+      k=M-1 | row M-1   |  <-- in word M-1
       ^   ^         ^             +---+-----+---+
       |   |         |
    word0 word1   word M-1       (A column k and B row k share word k)
```

### 7.3 Example (N = 2, M = 2)

```
 Word 0 = { A column 0 : A00, A10 }  +  { B row 0 : B00, B01 }
 Word 1 = { A column 1 : A01, A11 }  +  { B row 1 : B10, B11 }

 C00 = A00*B00 + A01*B10        C01 = A00*B01 + A01*B11
 C10 = A10*B00 + A11*B10        C11 = A10*B01 + A11*B11
```

### 7.4 Output sequence

The DUT gives N output words for each matrix pair.

**REQ-OUT-01:** For one matrix pair, the DUT must give exactly N words on `dout`.
**REQ-OUT-02:** The DUT must give the results in the same order as the inputs.
**REQ-THR-01 [DECIDED] [REVISED 2026-12-03]:** In a steady stream (same M, fast writer, fast reader), the DUT must accept one matrix pair every ceil(M/N) x N `sr_clk` cycles (K tiling, D2). For M = N this is M cycles. For M that is a multiple of N this is M cycles. Launch limits from the output FIFO space must not reduce this rate.
**REQ-THR-02 [REVISED 2026-12-03]:** To meet REQ-THR-01, the number of pairs that can be in flight must be at least (LAT / P_min, rounded up) + 1. P_min is the shortest pair period, N cycles. The value (LAT / P_min, rounded up) is the minimum for a correct result. The + 1 is needed for full throughput. See RD-LAT-04 in the RTL document.

---

## 8. M_minus_one

**REQ-M-01:** `M_minus_one` must have the value (M - 1).
**REQ-M-02 **[REVISED 2026-12-03, D14]**:** M must be 1 or more (no relation to N, D14). M must not be more than M_MAX. M_MAX is the smaller of 256 and `IN_FIFO_DEPTH`. With the default depth of 128, M_MAX is 128.
**REQ-M-08 [KNOWN LIMITATION]:** With the default depth, M from 129 to 256 is not supported. The testbench must not use these values. The behavior of the DUT for `M_minus_one` more than M_MAX - 1 is not defined. To support M up to 256, set `IN_FIFO_DEPTH` to 256 or more.
Reason: the DUT starts a matrix pair only when all M words are in the input FIFO. If M is more than the depth, the FIFO is full and the DUT waits for more words. The system then stops (deadlock).
**REQ-M-05 [DECIDED]:** `M_minus_one` belongs to the `sys_clk` domain. The testbench must change it only at a `sys_clk` edge.
**REQ-M-06 [DECIDED] (Rule A):** The testbench must keep `M_minus_one` stable until the DUT has read all words of the matrix pair. The testbench knows this when it has received the first output word of that pair.
**REQ-M-07:** To change M, the testbench must do these steps in order:
1. Write all words of the current pair.
2. Wait until the first output word of the current pair is received.
3. Set the new `M_minus_one`.
4. Hold it for at least 3 `sr_clk` cycles.
5. Write the words of the next pair.

**Note:** A change of M gives a gap in the stream. Pairs with the same M can follow each other with no gap.
**REQ-M-04 [DECIDED] [REVISED 2026-12-03, D14]:** M less than N is supported. With zero-pad (D2) it fits in one tile. The testbench must test M = 1, M less than N, M = N, M not a multiple of N, and M = M_MAX.
**REQ-M-03:** The DUT uses M to count the input words of one matrix pair.

**Note:** The spec does not give a clock for this input.
Set the value before the first word of the matrix pair.
Keep it stable for the complete matrix pair.
Change it only between two matrix pairs.

**Note:** The limit M of N or more is a spec decision. The initial RTL must confirm it. A test with M less than N is an optional negative test. It is not a pass or fail test.

---

## 9. FIFO Behavior

### 9.1 Input FIFO

```mermaid
flowchart LR
    A["Testbench writes din (sys_clk)"] --> B{"in_fifo_full = 0 ?"}
    B -- yes --> C["Word enters FIFO"]
    B -- no --> D["Testbench must wait"]
    C --> E["Controller reads word (sr_clk)"]
```

**REQ-FIFO-01:** When `in_fifo_full` is high, the testbench must not write.
**REQ-FIFO-02:** The DUT must not lose data that was written when `in_fifo_full` was low.
**REQ-FIFO-03:** `in_fifo_full` must go low again when the FIFO has space.

### 9.2 Output FIFO

```mermaid
flowchart LR
    A["Array result (sr_clk)"] --> B["Output FIFO"]
    B --> C{"out_fifo_empty = 0 ?"}
    C -- yes --> D["Testbench reads dout (sys_clk)"]
    C -- no --> E["Testbench must wait"]
```

**REQ-FIFO-04:** When `out_fifo_empty` is high, the testbench must not read.
**REQ-FIFO-05:** The DUT must not lose result words if the reader is slow.

**REQ-FIFO-06 [DECIDED]:** The input FIFO depth is the parameter `IN_FIFO_DEPTH`. The default is 128 words.
**REQ-FIFO-07 [DECISION]:** The output FIFO depth is N x MAX_INFLIGHT words (rounded up to a power of 2). The value is set after the latency LAT is known.

**Note:** The top level has no "output full" port. Therefore, the DUT must handle a full output FIFO inside.

### 9.3 Timing of a read

**REQ-RD-01 [DECIDED]:** `dout` must be valid one `sys_clk` cycle after `rd_fifo` (with `out_fifo_empty` low).
**REQ-RD-02:** The monitor must sample `dout` in the cycle after each accepted read.

```
 cycle:        0     1     2     3     4
 rd_fifo:      0     1     1     0     0
 dout:         -     -     W0    W1    -
                           ^     ^
                  W0 is read in cycle 1, valid in cycle 2
                  W1 is read in cycle 2, valid in cycle 3
```

---

## 10. Background: Systolic Array Behavior

This section is for information only.
Do not write checks that use these cycle numbers.

### 10.1 Array facts from the spec

- The array has N x N PEs.
- **[REVISED 2026-12-03]** The array is weight-stationary. A tile of B (N x N) is held in the PEs with a double buffer. One matrix pair takes ceil(M/N) tile passes of N cycles each. Figure 6 below is a weight-stationary figure (preload of the next B overlaps the compute).
- Delay from the skewed inputs does not change the throughput.
- Back-to-back matrix pairs are possible with no gap.
- Data is signed.
- Each C element has 2 x DIN_WIDTH bits.

### 10.2 Example: N = 2, M = 2 (Figure 6)

First matrix = alpha x beta = gamma. Second matrix = A x B = C.

```
 INPUT SKEW (each row/column starts one cycle later)

 Cycle:     0      1      2      3      4
 Row 1:   a11'   a21'   a11    a21     .       (' = first matrix)
 Row 2:     .    a12'   a22'   a12    a22

 OUTPUT AT EACH COLUMN BOTTOM

 Cycle:     4      5      6      7      8
 Col 1:   g11    g21    C11    C21     .
 Col 2:     .    g12    g22    C12    C22
                         ^                    ^
              first result done (cycle 6)   second done (cycle 8)
```

| Result | Last element at cycle |
|---|---|
| First matrix | 6 |
| Second matrix | 6 + 2 = 8 |

The second result arrives M = 2 cycles after the first.

### 10.3 Internal signals (not visible)

| Signal | Meaning |
|---|---|
| `in_valid` | High when the last element of A and B of a matrix pair is ready. Occurs once every M cycles |
| `out_valid` | High when the last element of C is ready. Occurs once every M cycles |

---

## 11. Verification Requirements

### 11.1 Test environment

```mermaid
flowchart TB
    subgraph TB["Testbench"]
        GEN["Sequence generator<br/>(A, B, M)"]
        DRV["Input driver<br/>sys_clk"]
        MODEL["Reference model<br/>C = A x B, 16-bit signed"]
        MON["Output monitor<br/>sys_clk"]
        SB["Scoreboard"]
        CLK["Clock and reset generator"]
    end
    DUT["sub_sys (DUT)"]
    GEN --> DRV
    GEN --> MODEL
    DRV -->|"din, wr_fifo, M_minus_one"| DUT
    DUT -->|"in_fifo_full"| DRV
    MON -->|"rd_fifo"| DUT
    DUT -->|"dout, out_fifo_empty"| MON
    MODEL -->|"expected C"| SB
    MON -->|"actual C"| SB
    CLK --> DUT
```

### 11.2 Reference model rules

1. The model uses signed arithmetic.
2. The model adds M products for each element.
3. The model saturates the exact sum to the signed range of 2 x DIN_WIDTH bits (REQ-ARITH-02).
4. The model gives N words for each matrix pair.
5. The model keeps the order of the matrix pairs.

### 11.3 Requirement list

| ID | Requirement | Method |
|---|---|---|
| VR-01 | After reset, `out_fifo_empty` is high and `in_fifo_full` is low | Directed test, assertion |
| VR-02 | A matrix pair gives the correct N x N result | Scoreboard |
| VR-03 | M = 1 (the smallest allowed value, REVISED D14) gives the correct result | Directed test |
| VR-04 | M = M_MAX gives the correct result | Directed test |
| VR-05 | M = N - 1, N, N + 1 and 2N + 1 (not a multiple of N) give correct results (REVISED D14) | Directed test |
| VR-06 | Back-to-back matrix pairs (no gap) give correct results | Directed and random test |
| VR-07 | Different M values on consecutive pairs give correct results. Use the gap of REQ-M-07 | Random test |
| VR-08 | The number of output words is N x (number of matrix pairs) | Scoreboard, end-of-test check |
| VR-09 | No data is lost with a fast writer and a slow reader | Stress test |
| VR-10 | The DUT handles a slow writer (input FIFO empty during a matrix) | Stress test |
| VR-11 | `in_fifo_full` goes high when the FIFO is full and goes low after a read | Directed test |
| VR-12 | A write while `in_fifo_full` is high does not change the stored data | Negative test |
| VR-13 | A read while `out_fifo_empty` is high does not change the state | Negative test |
| VR-14 | After a reset in the middle of operation (asserted at any time, also between clock edges), the next matrix pair is correct | Directed test |
| VR-15 | Signed corner values give correct results (see 11.4) | Directed test |
| VR-16 | A sum outside the 16-bit range saturates as the model shows | Directed test |
| VR-17 | Each clock ratio in 11.5 gives correct results | Regression |
| VR-18 | `dout` has no X or Z value when the testbench reads it | Assertion |
| VR-19 | `dout` is valid one `sys_clk` cycle after `rd_fifo` | Directed test, assertion |
| VR-20 | Each of the packing rules REQ-DAT-01..03 and REQ-DAT-10..11 is used (A in the lower half, B in the upper half, element 0 at the LSB) | Directed test with hand-checked values |
| VR-21 | In a steady stream with a fast writer and a fast reader, the output rate is one pair every ceil(M/N) x N `sr_clk` cycles (REQ-THR-01, REVISED) | Directed test, long stream |

### 11.4 Data patterns

| Pattern | Value (DIN_WIDTH = 8) |
|---|---|
| All zero | 0 |
| Maximum positive | +127 |
| Maximum negative | -128 |
| Largest product | (-128) x (-128) = +16384 |
| Mixed signs | alternating + and - |
| Random | full range |
| Overflow | large M with maximum values |

### 11.5 Clock ratios

| Case | sys_clk vs sr_clk |
|---|---|
| 1 | Equal frequency |
| 2 | sr_clk faster (for example 2:1) |
| 3 | sr_clk slower (for example 1:2) |
| 4 | Non-integer ratio (for example 3:2) |
| 5 | Equal frequency with different phase |

### 11.6 Reset sequence

```mermaid
sequenceDiagram
    participant TB as Testbench
    participant DUT as sub_sys
    TB->>DUT: rst_n = 0 (assert)
    TB->>DUT: wait several cycles of both clocks
    TB->>DUT: rst_n = 1 (release)
    DUT-->>TB: out_fifo_empty = 1, in_fifo_full = 0
    TB->>DUT: set M_minus_one
    TB->>DUT: write M words (wr_fifo)
    DUT-->>TB: out_fifo_empty = 0 after N result words are ready
    TB->>DUT: read N words (rd_fifo)
    TB->>TB: compare with the model
```

### 11.7 Coverage

| Item | Bins |
|---|---|
| M value | 1, 2..N-1, N, N+1, multiple of N, not a multiple of N, M_MAX (REVISED D14) |
| Clock ratio | Cases 1 to 5 |
| Input FIFO | empty, partial, full |
| Output FIFO | empty, partial, full |
| Matrix spacing | back-to-back, with gap |
| Data value | zero, max, min, random |
| Reset time | idle, during input, during output |

### 11.8 Test order

1. Reset check (VR-01).
2. One small matrix pair with hand-calculated values (VR-02).
3. M corner values (VR-03, VR-04, VR-05).
4. Random data and random M (VR-02, VR-07).
5. Back-to-back stream (VR-06, VR-08).
6. Data corner values and overflow (VR-15, VR-16).
7. FIFO stress and negative tests (VR-09 to VR-13).
8. Clock ratio regression (VR-17).
9. Reset during operation (VR-14).

---

## 12. Decisions and Open Points

### 12.1 Closed decisions

| No. | Item | Decision | ID |
|---|---|---|---|
| 1 | Packing of `din` | B in the upper half, A in the lower half, element 0 at the LSB | REQ-DAT-01..03 |
| 2 | Content of `dout` word | One row of C, element 0 at the LSB | REQ-DAT-10, 11 |
| 3 | `dout` timing | Valid one `sys_clk` cycle after `rd_fifo` | REQ-RD-01 |
| 4 | Overflow | Guard bits inside, saturate at the output | REQ-ARITH-01, 02 |
| 5 | Clock domain of `M_minus_one` | `sys_clk` | REQ-M-05 |
| 6 | Rule for `M_minus_one` | Rule A (gap when M changes) | REQ-M-06, 07 |
| 7 | Input FIFO depth | `IN_FIFO_DEPTH`, default 128 | REQ-FIFO-06 |
| 8 | Coherence of input and output FIFO | No requirement between the two FIFOs. See RD-RST-06 | - |
| 9 | Idle cycles | Not expected. If they occur, the array shifts in zero data | - |
| 10 | Reset | Asynchronous | Port table |
| 11 | Throughput | **[REVISED 2026-12-03]** One pair every ceil(M/N) x N cycles. Pairs in flight: (LAT / P_min, rounded up) + 1 | REQ-THR-01, 02 |
| 12 | Dataflow (D1) | Weight-stationary, PE with double-buffered B | PRD D1 |
| 13 | M above N (D2, D3) | K tiling, zero-pad. Input format unchanged | PRD D2, D3 |
| 14 | Tile sum (D5) | `LOOPBACK_EN` parameter. Final output N x N in both modes | PRD D5 |

### 12.2 Known limitations

| No. | Limitation | ID |
|---|---|---|
| 1 | At the default depth of 128, M_MAX is 128. M from 129 to 256 is not supported. Use `IN_FIFO_DEPTH` of 256 or more for M up to 256 | REQ-M-02, REQ-M-08 |
| 2 | A change of M needs a gap in the stream (Rule A) | REQ-M-07 |
| 3 | (removed 2026-12-03, D14: M less than N is now supported) | REQ-M-04 |

### 12.3 Deferred (check after the initial RTL or testbench is read)

| No. | Item | Default until then |
|---|---|---|
| 1 | (closed 2026-12-03, D14: M of 1 or more) | REQ-M-04 |
| 2 | Skew rule, `in_valid` cycle, order of the elements in a column, result window | See the array document |
| 3 | Latency LAT and T0 | **[REVISED 2026-12-03]** The legacy testbenches cannot give these (fixed 2x2, no M, no FIFO). Measure on the new array at milestones M2 and M5 |

### 12.4 Open points

| No. | Item | Effect |
|---|---|---|
| 1 | (closed 2026-12-03, D17: row 0 first) | Monitor, model |
| 2 | Value of MAX_INFLIGHT and the output FIFO depth | After LAT is known |
| 3 | O1, O2, O3, O5 are closed (D14, D15, D17, D19). O8 is closed (D20) | REQ-THR-01 |

## 13. Change log

| Date | Change |
|---|---|
| 2026-12-04 | Corrected the note in 6.3: two products of 16384 already do not fit in 16 bits (the text said 128 products) |
| 2026-12-03 | Weight-stationary revision (D1 to D5 in `../PRD.md`). Revised: tag legend, REQ-THR-01, REQ-THR-02, REQ-M-04, 10.1, VR-21, 12.1 (rows 11 to 14), 12.2, 12.3, 12.4. Not revised (still valid): packing and data rules, FIFO rules, VR-01 to VR-20 (read VR-03 to VR-05 with O2), clock ratios, reset sequence |

