# Simulation driver. VCS and xrun are both supported; there is no default.
#
#   make -C sim SIM=vcs  TB=1            # legacy 2x2, testbench_1
#   make -C sim SIM=xrun TB=3
#   make -C sim lint     TB=1            # slang elaboration check only (no SIM needed)
#   make -C sim clean
#
# TARGET=legacy is the only target until the new design has RTL (milestone M1).
# Output goes to sim/work/<target>_tb<TB>/.

TARGET ?= legacy
TB     ?= 1
ROOT   := $(abspath $(CURDIR)/..)

ifeq ($(TARGET),legacy)
  DIR     := $(ROOT)/legacy/systolic2x2
  RTL_F   := $(DIR)/etc/rtl.f
  TB_SV   := $(DIR)/tb/testbench_$(TB).sv
  TOP     := SystolicArray2x2_tb
  SRC_DIR := $(DIR)
else
  $(error TARGET=$(TARGET) is not supported yet. Only TARGET=legacy exists)
endif

WORK := $(CURDIR)/work/$(TARGET)_tb$(TB)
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

lint:
	cd $(SRC_DIR) && slang --timescale $(TS) -f $(RTL_F) $(TB_SV) --top $(TOP)

clean:
	rm -rf $(CURDIR)/work
