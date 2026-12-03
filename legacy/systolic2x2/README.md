# legacy/systolic2x2 - original 2x2 interview design

Frozen reference. Do not extend it. The new design is in `rtl/` (see `../../doc/PRD.md`).

## What it is

The TetraMem interview task (`../../doc/ref/tetramem_systolic_array_assignment.pdf`), done in
two parts (`../../doc/ref/legacy_systolic2x2_design_report.docx`):

- Part 1: 2x2 array, **weight-stationary, double-buffered B** in each PE, 3 sets of A/B in, 3 sets of C out.
- Part 2: 2xN by Nx2 using a loop-back (PE01 `part_sum_out` -> PE00 `part_sum_in`, PE11 -> PE10).
  The 3 testbench sets are read as one 2x3 by 3x2 product, so C accumulates over the sets.

Source: commit `9623df1` ("Update systolic array RTL to support loopback"). Later lint commits
(`5d3230d`, `c024b91`) are in git history only. They are not used (see Known issues).

## Files

| File | Content |
|---|---|
| `rtl/process_element.sv` | module `ProcessingElement` (`DATA_WIDTH`=4, `ACC_WIDTH`=9, `SIZE`=2). Double-buffered B (`prev/buff/temp_buff_weight_in`) |
| `rtl/systolic2x2.sv` | module `SystolicArray2x2`. 4 PEs, A shift registers, output shift logic |
| `tb/testbench_{1,2,3}.sv` | module `SystolicArray2x2_tb`. 3 data cases. Prints C every cycle. No self-check |
| `etc/rtl.f` | RTL filelist. Paths are relative to this directory |

## Run

```sh
make -C ../../sim SIM=vcs  TB=1     # or SIM=xrun, TB=1|2|3
make -C ../../sim lint TB=1         # slang
```

## Behaviour seen in simulation (VCS 2025.06-SP2 and xrun 25.09, same output)

- All 3 testbenches compile, run and finish. No hang. No X in the printed C values.
- TB1 final C (cycle 11): c00=278, c01=192, c10=196, c11=161. C is cumulative over the 3 sets (loop-back, Part 2).
- First output appears at cycle 5 in all three testbenches.
- Interface: unsigned 4-bit data, 9-bit C, active-low `rstn`, fixed 2x2, no M, no FIFO, single clock.

## Known issues

1. **HEAD (`c024b91`) is broken.** `parameter constant` does not compile in slang (8 errors).
   `delayed_in_valid` is assigned 0 on every branch and the `a_data_invalid` driver is gone,
   so `out_valid` and C never update. `testbench_1.sv` instantiates `systolic2x2` while the
   module is `SystolicArray2x2`. `9623df1` is used instead.
2. Testbenches only print. There is no scoreboard and no expected value.
3. Loop-back wiring: `part_sum_in` of PE00 comes from PE10 `part_sum_out`, and PE10 `part_sum_in`
   comes from PE00 `part_sum_out`. Both outputs are combinational in `in_valid`. No hang was seen,
   but no structural loop check was done. Tracked as PRD open item O4.
4. SpyGlass `lint/lint_rtl` (2025.06-SP1-1): 17 errors, 41 warnings, 3 infos. Rules by count:
   `sim_race02` 17, `SYNTH_126` 11, `W528` 7, `SYNTH_89` 5, `W224` 4, `STARC05-2.1.5.3` 4,
   `STARC05-2.2.3.3` 3, `W442a` 2, `W415a` 2, `ErrorAnalyzeBBox` 2. Not triaged.
5. Data is unsigned. The new design needs signed data (REQ-DAT, RD-DAT-03).
6. **Weight storage is 3 deep, not double-buffered.** Each PE has `prev_weight_in` (active),
   `buff_weight_in` and `temp_buff_weight_in`. The new design keeps two B registers (RA-PE-05).
7. **Weights are not shifted down the column.** Every PE loads its weight directly from a
   top-level port (`b00..b11`). The assignment (pages 3, 10, 11) forwards the weight to the PE
   below, bottom row first (RA-FN-02).
8. **A weight of 0 cannot be loaded.** `if (weight_in)` is the load condition, so an all-zero
   weight is treated as "no weight". The new design must load 0 (VA-DT-01).
9. **A path is outside the PE.** The A shift registers (`data_pe*`) are in `systolic2x2.sv`.
   The PE does not forward `a` to the right (RA-PE-03).
10. **Partial sum is sticky and not registered cleanly.** `prev_sum_in` updates only when
    `part_sum_in` is nonzero. `part_sum_out` is an `assign` inside a clocked block, so it is not a
    plain output register (RA-PE-02, RA-PE-08).
11. **Part 2 is K tiling.** The 3 testbench sets are 3 B sets (tiles) of 2x2. The loop-back adds
    each set's product to the next, and C grows across the sets (seen in the simulation
    output). The design report calls this "2xN by Nx2", where N is the number of sets. Not
    checked by recomputing the sums by hand.
