# Simulation driver. VCS and xrun are both supported; there is no default.
#
#   make -C sim SIM=vcs  TB=1            # legacy 2x2, testbench_1
#   make -C sim SIM=xrun TB=3
#   make -C sim lint     TB=1            # slang elaboration check only (no SIM needed)
#   make -C sim clean
#
# TARGET=legacy: the 2x2 reference design.
# TARGET=pe: PE unit test (tb/pe/pe_tb.sv). TARGET=sa: array test (tb/systolic_array/sa_tb.sv).
# IMPL selects the RTL under test for TARGET=pe and TARGET=sa. The testbench is the same for both:
#   IMPL=src  reference implementation (src/, filelist etc/src_<target>.f). Default.
#   IMPL=rtl  your implementation      (rtl/, filelist etc/rtl_<target>.f).
# Example: make -C sim SIM=vcs TARGET=sa IMPL=rtl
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
else ifneq ($(filter $(TARGET),pe sa),)
  ifeq ($(filter $(IMPL),src rtl),)
    $(error IMPL=$(IMPL) is not supported. Use IMPL=src or IMPL=rtl)
  endif
  DIR     := $(ROOT)
  RTL_F   := $(DIR)/etc/$(IMPL)_$(TARGET).f
  ifeq ($(strip $(shell grep -vE '^[[:space:]]*(//|$$)' $(RTL_F) 2>/dev/null)),)
    $(error $(RTL_F) lists no files. Add your files there, or use IMPL=src)
  endif
  TB_SV   := $(if $(filter pe,$(TARGET)),$(DIR)/tb/pe/pe_tb.sv,$(DIR)/tb/systolic_array/sa_tb.sv)
  TOP     := $(TARGET)_tb
  SRC_DIR := $(DIR)
else
  $(error TARGET=$(TARGET) is not supported. Use TARGET=legacy, pe or sa)
endif

WORK := $(CURDIR)/work/$(TARGET)$(if $(filter pe sa,$(TARGET)),_$(IMPL))_tb$(TB)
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
