# =============================================================================
# Makefile — WP-DRAM (RTL-C-0017) integration TB
# Profile: system-gpgpu-no-uvm, Verilator 5.050 --timing primary
# All invocations go through run_wp_dram.sh which execs job_runner.py.
# =============================================================================
PKG_ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
WP_DRAM_TIMEOUT_S ?= 900
ITERS ?= 400

TESTS_DIRECTED := smoke S14 S15 S16 S17 S18 S19 S20
TESTS_RANDOM   := RAND1 RAND2 RAND3 RAND4

.PHONY: all smoke directed random clean

all: directed random

smoke:
	$(PKG_ROOT)/run_wp_dram.sh smoke 0 0 $(WP_DRAM_TIMEOUT_S)

directed: $(addprefix run-, $(TESTS_DIRECTED))

random: $(addprefix run-, $(TESTS_RANDOM))

run-%:
	$(PKG_ROOT)/run_wp_dram.sh $* 0 $(ITERS) $(WP_DRAM_TIMEOUT_S)

clean:
	rm -rf $(PKG_ROOT)/run/work_*
