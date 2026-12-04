# tb/ - new-design testbenches (M1 done: `pe/pe_tb.sv`)

Verification requirements: `VR-*` in `../doc/spec/sub_sys_spec_requirements.md` (sec 11) and
`VA-*` in `../doc/spec/systolic_array_rtl_and_verification_requirement.md` (Part B).

Each DUT has its own verification suite and runs stand-alone (PRD D18). The array suite drives the array
ports directly and does not use `sub_sys`.

Planned layout (one directory per DUT):

```
tb/pe/            PE unit test            (VA-PE-*)          M1
tb/systolic_array/ array testbench        (VA-FN/TM/ST/DT/RS) M2-M3
tb/sub_sys/       sub-system testbench    (VR-*)              M5-M6
```

Every testbench must self-check against a signed reference model with saturation
(REQ-ARITH-02) and print `PASS`/`FAIL`. Packing/skew rules live in one function each (VA-ENV-01, REQ-DAT note).
Run: `make -C sim SIM=vcs TARGET=pe` (or `SIM=xrun`). This tests `src/` (reference RTL). Add `IMPL=rtl` to test your own RTL in `rtl/` with the same testbench.
Array test: `make -C sim SIM=vcs TARGET=sa` (`tb/systolic_array/sa_tb.sv`): hand-checked N = 2 case, random bursts with gaps and garbage on unused cycles, random asynchronous resets, N = 2, 3, 4, 8 and a 4-bit case. It checks every output port in every cycle against the contract RA-AR-01.
M3 tests (each self-checking, same testbench for `src/` and `rtl/`): `TARGET=ds` (`tb/out_deskew`: delays per column, random resets), `TARGET=sat` (`tb/sat_out`: random, near-limit and extreme values, exhaustive sweep of a small instance), `TARGET=acc` (`tb/out_acc`: bursts of passes, pairs, garbage when invalid, resets), `TARGET=core` (`tb/sa_core`: both `LOOPBACK_EN` values, many pairs per burst, both saturation limits, random resets, hand-checked N = 2 case).
M4 tests: `TARGET=fifo` (`tb/async_fifo`: independent clocks with ratios 1:1, 2:1, 1:2, 3:2, 4:7 and phase offsets, a queue model, flags and counts never optimistic, exact after idle, writes while full, reads while empty, random async resets released at different times) and `TARGET=rsync` (`tb/rst_sync`: async assert also with a stopped clock, release exactly at the STAGES-th edge, STAGES 2, 3, 4). The run fails unless the log has `TB_RESULT: PASS`.
`tb/pe/pe_tb.sv`: directed tests with hand-computed values, a model-based checker (independent of the RTL structure) and 20000 random cycles with random asynchronous resets, for DIN_WIDTH/ACC_WIDTH = 4/9, 8/24 and 16/40.
