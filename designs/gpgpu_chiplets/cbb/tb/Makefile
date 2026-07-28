ROOT := $(abspath $(CURDIR)/../../../..)
CBB := $(ROOT)/designs/gpgpu_chiplets/cbb
BUILD := $(CBB)/generated/verilator
VERILATOR ?= verilator

RTL_LIST := designs/gpgpu_chiplets/cbb/rtl/filelist.f
SVA_LIST := designs/gpgpu_chiplets/cbb/sva/filelist.f
CPP_DIR := designs/gpgpu_chiplets/cbb/tb/cpp
TB_RTL_DIR := designs/gpgpu_chiplets/cbb/tb/rtl

WARN_FLAGS := -Wall --Wno-DECLFILENAME --Wno-MULTITOP \
	--Wno-UNUSEDSIGNAL --Wno-UNUSEDPARAM --Wno-PINCONNECTEMPTY \
	--Wno-SYNCASYNCNET
COVERAGE_FLAGS := --coverage-line --coverage-toggle --coverage-expr --coverage-user
BUILD_FLAGS := --cc --exe --build -j 0 --assert $(COVERAGE_FLAGS) $(WARN_FLAGS) \
	-CFLAGS "-std=c++14 -I$(CBB)/tb/cpp"

TEST_TARGETS := test-sync-fifo test-async-fifo test-arbiters test-req-ack \
	test-reset-controller test-stream-router test-axi-lite test-sram test-integrity \
	test-flow-control

.PHONY: lint lint-sva lint-examples regress $(TEST_TARGETS)

lint:
	cd $(ROOT) && $(VERILATOR) --lint-only --assert $(WARN_FLAGS) \
		-f designs/gpgpu_chiplets/cbb/rtl/filelist.f

lint-sva:
	cd $(ROOT) && $(VERILATOR) --lint-only --assert $(WARN_FLAGS) -f $(SVA_LIST)

lint-examples:
	cd $(ROOT) && $(VERILATOR) --lint-only --assert $(WARN_FLAGS) \
		--top-module cbb_management_plane_example \
		-f designs/gpgpu_chiplets/cbb/examples/filelist.f

regress: lint lint-sva lint-examples $(TEST_TARGETS)

test-sync-fifo:
	mkdir -p $(BUILD)/sync_fifo
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/sync_fifo/obj \
		--top-module cbb_sync_fifo -GWidth=32 -GDepth=4 -f $(RTL_LIST) \
		$(CPP_DIR)/tb_sync_fifo.cpp
	CBB_COVERAGE_FILE=$(BUILD)/sync_fifo/coverage.dat $(BUILD)/sync_fifo/obj/Vcbb_sync_fifo

test-async-fifo:
	mkdir -p $(BUILD)/async_fifo
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/async_fifo/obj \
		--top-module cbb_async_fifo_gray -GWidth=16 -GDepth=4 -f $(RTL_LIST) \
		$(CPP_DIR)/tb_async_fifo.cpp
	CBB_COVERAGE_FILE=$(BUILD)/async_fifo/coverage.dat $(BUILD)/async_fifo/obj/Vcbb_async_fifo_gray

test-arbiters:
	mkdir -p $(BUILD)/arbiters
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/arbiters/obj \
		--top-module cbb_arbiters_tb_top -f $(RTL_LIST) \
		$(TB_RTL_DIR)/cbb_arbiters_tb_top.sv $(CPP_DIR)/tb_arbiters.cpp
	CBB_COVERAGE_FILE=$(BUILD)/arbiters/coverage.dat $(BUILD)/arbiters/obj/Vcbb_arbiters_tb_top

test-req-ack:
	mkdir -p $(BUILD)/req_ack_sync
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/req_ack_sync/obj \
		--top-module cbb_req_ack_sync -GDataWidth=32 -f $(RTL_LIST) \
		$(CPP_DIR)/tb_req_ack_sync.cpp
	CBB_COVERAGE_FILE=$(BUILD)/req_ack_sync/coverage.dat $(BUILD)/req_ack_sync/obj/Vcbb_req_ack_sync

test-reset-controller:
	mkdir -p $(BUILD)/reset_domain_controller
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/reset_domain_controller/obj \
		--top-module cbb_reset_domain_controller -GNumDomains=2 \
		-GMinAssertCycles=3 -GDrainTimeoutCycles=4 -f $(RTL_LIST) \
		$(CPP_DIR)/tb_reset_domain_controller.cpp
	CBB_COVERAGE_FILE=$(BUILD)/reset_domain_controller/coverage.dat \
		$(BUILD)/reset_domain_controller/obj/Vcbb_reset_domain_controller

test-stream-router:
	mkdir -p $(BUILD)/stream_router
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/stream_router/obj \
		--top-module cbb_stream_router_tb_top -f $(RTL_LIST) \
		$(TB_RTL_DIR)/cbb_stream_router_tb_top.sv $(CPP_DIR)/tb_stream_router.cpp
	CBB_COVERAGE_FILE=$(BUILD)/stream_router/coverage.dat $(BUILD)/stream_router/obj/Vcbb_stream_router_tb_top

test-axi-lite:
	mkdir -p $(BUILD)/axi_lite_register_slice
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/axi_lite_register_slice/obj \
		--top-module cbb_axi_lite_register_slice -f $(RTL_LIST) \
		$(CPP_DIR)/tb_axi_lite_register_slice.cpp
	CBB_COVERAGE_FILE=$(BUILD)/axi_lite_register_slice/coverage.dat \
		$(BUILD)/axi_lite_register_slice/obj/Vcbb_axi_lite_register_slice

test-sram:
	mkdir -p $(BUILD)/sram_1p
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/sram_1p/obj \
		--top-module cbb_sram_1p -GDataWidth=32 -GDepth=10 -f $(RTL_LIST) \
		$(CPP_DIR)/tb_sram_1p.cpp
	CBB_COVERAGE_FILE=$(BUILD)/sram_1p/coverage.dat $(BUILD)/sram_1p/obj/Vcbb_sram_1p

test-integrity:
	mkdir -p $(BUILD)/integrity
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/integrity/obj \
		--top-module cbb_integrity_tb_top -f $(RTL_LIST) \
		$(TB_RTL_DIR)/cbb_integrity_tb_top.sv $(CPP_DIR)/tb_integrity.cpp
	CBB_COVERAGE_FILE=$(BUILD)/integrity/coverage.dat $(BUILD)/integrity/obj/Vcbb_integrity_tb_top

test-flow-control:
	mkdir -p $(BUILD)/flow_control
	cd $(ROOT) && $(VERILATOR) $(BUILD_FLAGS) --Mdir $(BUILD)/flow_control/obj \
		--top-module cbb_flow_control_tb_top -f $(RTL_LIST) \
		$(TB_RTL_DIR)/cbb_flow_control_tb_top.sv $(CPP_DIR)/tb_flow_control.cpp
	CBB_COVERAGE_FILE=$(BUILD)/flow_control/coverage.dat $(BUILD)/flow_control/obj/Vcbb_flow_control_tb_top
