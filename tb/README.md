# tb/ - new-design testbenches (empty until milestone M1)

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
Run with `make -C ../sim SIM=vcs|xrun` once the `TARGET` is added to `sim/Makefile`.
