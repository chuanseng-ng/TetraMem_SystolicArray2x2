# rtl/ - new design (empty until milestone M1)

Parameterised weight-stationary `sub_sys`. Requirements: `../doc/spec/`. Plan: `../doc/PRD.md`.
Filelist: `../etc/rtl.f` (add each file there, leaf modules first).

Planned modules (names can change. Record changes in the PRD decision log):

| Module | Milestone | Role |
|---|---|---|
| `pe` | M1 | MAC PE with double-buffered B (swap by internal tile flag) |
| `systolic_array` | M2 | N x N WS mesh, `c_din` port, `in_valid`/`out_valid` |
| `out_acc` | M3 | Tile accumulator used when `LOOPBACK_EN=0` |
| `async_fifo`, `rst_sync` | M4 | Dual-clock FIFO (Gray pointers), reset synchroniser |
| `sa_controller`, `data_align`, `out_deskew` | M5 | Launch/credit control, A/B skew + K-tile zero-pad, output de-skew |
| `sub_sys` | M5 | Top. Parameters `DIN_WIDTH`, `N`, `BUS_WIDTH`, `IN_FIFO_DEPTH`, `OUT_FIFO_DEPTH`, `MAX_INFLIGHT`, `LOOPBACK_EN` |

Rules: see `../AGENTS.md` section "RTL conventions".
