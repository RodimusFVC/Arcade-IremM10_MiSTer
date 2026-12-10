# IremM10 full-board Verilator harness - build rules in common/harness.mk (synced from VerilatorMaster_MiSTer)
#   make && ./obj/Vboard_tb --set=<set> --frames=300 --snap=60   ->  out/*.ppm
#   (a missing ROM bundle is built automatically by build_rom.py from ../games/mame/)
RTL   = ../rtl
QIP_SRC = 1
QIP_EXCLUDE = ../Arcade-IremM10.sv
SIM_SRC = board_tb.sv common/ram_sim.sv
POOL_MODS = t65sv[A-Za-z0-9_]*|t80sv[A-Za-z0-9_]*|m6800sv[A-Za-z0-9_]*|ay8910sv[A-Za-z0-9_]*|hc55516|pia6821|dsnd_engine|dpram_dc
include common/harness.mk
lint:
	$(V) --lint-only -Wall -Wno-fatal -Wno-DECLFILENAME -Wno-UNUSED -Wno-PINCONNECTEMPTY -Wno-PINMISSING -Wno-TIMESCALEMOD --top-module $(TOP) $(SRC)
.PHONY: lint

# discrete sound engine vs its model: the one kit in Rodimus_Chips_MiSTer/dsnd_engine/verify (never copied here).
# TICK 1024 at 50 MHz (M10; M11 / M15 run the same TICK at 46.92 MHz): make obj_dsnd/Vdsnd_engine
CHIPS ?= $(abspath $(CURDIR)/../../Rodimus_Chips_MiSTer)
DSND  := $(CHIPS)/dsnd_engine/verify
obj_dsnd/Vdsnd_engine: $(RTL)/rodimus/dsnd_engine/dsnd_engine.sv common/ram_sim.sv $(DSND)/dsnd_lockstep.cpp $(DSND)/dsnd_model.h
	$(V) -cc -O3 --x-assign fast --x-initial fast --noassert -Wno-fatal -Wno-lint -Wno-style -GTICK=1024 \
	    -exe --Mdir obj_dsnd --top-module dsnd_engine $(RTL)/rodimus/dsnd_engine/dsnd_engine.sv common/ram_sim.sv $(DSND)/dsnd_lockstep.cpp \
	    -CFLAGS "-I$(DSND) -DTICK=1024 -DCLK_HZ=50000000 -DWAV_CH=1"
	$(MAKE) -C obj_dsnd -f Vdsnd_engine.mk -j8 OPT_FAST="-O2" >/dev/null
