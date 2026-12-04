# Simulation driver. VCS and xrun are both supported; there is no default.
#
#   make -C sim SIM=vcs  TB=1            # legacy 2x2, testbench_1
#   make -C sim SIM=xrun TB=3
#   make -C sim lint     TB=1            # slang elaboration check only (no SIM needed)
#   make -C sim clean
#
# TARGET=legacy: the 2x2 reference design.
# Self-checking targets (TB: tb/<dir>/<target>_tb.sv, top <target>_tb):
#   pe    PE (tb/pe)                      sa    systolic array (tb/systolic_array)
#   ds    out_deskew (tb/out_deskew)      sat   sat_out (tb/sat_out)
#   acc   out_acc (tb/out_acc)            core  sa_core (tb/sa_core)
#   fifo  async_fifo (tb/async_fifo)      rsync rst_sync (tb/rst_sync)
#   sys   sub_sys (tb/sub_sys)
# IMPL selects the RTL under test. The testbench is the same for both:
#   IMPL=src  reference implementation (src/, filelist etc/src_<target>.f). Default.
#   IMPL=rtl  your implementation      (rtl/, filelist etc/rtl_<target>.f).
# Example: make -C sim SIM=vcs TARGET=core IMPL=rtl
# Self-checking targets (not legacy) must print TB_RESULT: PASS, or make fails.
# Output goes to sim/work/<target>_tb<TB>/.

TARGET ?= legacy
TB     ?= 1
IMPL   ?= src
ROOT   := $(abspath $(CURDIR)/..)

ifeq ($(TARGET),legacy)
  DIR     := $(ROOT)/legacy/systolic2x2
  RTL_F   := $(DIR)/etc/rtl.f
  TB_SV   := $(DIR)/tb/testbench_$(TB).sv
  TOP     := SystolicArray2x2_tb
  SRC_DIR := $(DIR)
else ifneq ($(filter $(TARGET),pe sa ds sat acc core fifo rsync sys),)
  ifeq ($(filter $(IMPL),src rtl),)
    $(error IMPL=$(IMPL) is not supported. Use IMPL=src or IMPL=rtl)
  endif
  TBDIR_pe   := pe
  TBDIR_sa   := systolic_array
  TBDIR_ds   := out_deskew
  TBDIR_sat  := sat_out
  TBDIR_acc  := out_acc
  TBDIR_core := sa_core
  TBDIR_fifo := async_fifo
  TBDIR_rsync := rst_sync
  TBDIR_sys   := sub_sys
  DIR     := $(ROOT)
  RTL_F   := $(DIR)/etc/$(IMPL)_$(TARGET).f
  ifeq ($(strip $(shell grep -vE '^[[:space:]]*(//|$$)' $(RTL_F) 2>/dev/null)),)
    $(error $(RTL_F) lists no files. Add your files there, or use IMPL=src)
  endif
  TB_SV   := $(DIR)/tb/$(TBDIR_$(TARGET))/$(TARGET)_tb.sv
  TOP     := $(TARGET)_tb
  SRC_DIR := $(DIR)
else
  $(error TARGET=$(TARGET) is not supported. Use TARGET=legacy, pe, sa, ds, sat, acc, core, fifo, rsync or sys)
endif

WORK := $(CURDIR)/work/$(TARGET)$(if $(filter pe sa ds sat acc core fifo rsync sys,$(TARGET)),_$(IMPL))_tb$(TB)
TS   := 1ns/1ns

.DEFAULT_GOAL := run
.PHONY: run lint clean check_sim

check_sim:
ifndef SIM
	$(error SIM is not set. Use SIM=vcs or SIM=xrun)
endif
ifneq ($(filter $(SIM),vcs xrun),$(SIM))
	$(error SIM=$(SIM) is not supported. Use SIM=vcs or SIM=xrun)
endif

run: check_sim
	mkdir -p $(WORK)
ifeq ($(SIM),vcs)
	cd $(SRC_DIR) && vcs -sverilog -full64 -timescale=$(TS) -f $(RTL_F) $(TB_SV) -top $(TOP) \
	  -o $(WORK)/simv -Mdir=$(WORK)/csrc -l $(WORK)/compile.log
	cd $(WORK) && ./simv -l $(WORK)/run.log
else
	cd $(SRC_DIR) && xrun -sv -64bit -timescale $(TS) -f $(RTL_F) $(TB_SV) -top $(TOP) \
	  -access +r -xmlibdirname $(WORK)/xcelium.d -l $(WORK)/run.log
endif
ifneq ($(TARGET),legacy)
	@grep -q "TB_RESULT: PASS" $(WORK)/run.log && echo "TB_RESULT: PASS" || { echo "TB_RESULT: FAIL (see $(WORK)/run.log)"; exit 1; }
endif

lint:
	cd $(SRC_DIR) && slang --timescale $(TS) -f $(RTL_F) $(TB_SV) --top $(TOP)

clean:
	rm -rf $(CURDIR)/work
