CC ?= cc
CFLAGS ?= -O2 -std=c11 -Wall -Wextra -Werror -pedantic
LDLIBS ?= -lm
BIN_DIR ?= build

.PHONY: all check clean
all: $(BIN_DIR)/rgb-sim $(BIN_DIR)/rgb-ddr5-dryrun $(BIN_DIR)/rgb-manual $(BIN_DIR)/rgb-stream $(BIN_DIR)/rgb-unified $(BIN_DIR)/rgb-native-gpu $(BIN_DIR)/rgb-native-ram $(BIN_DIR)/rgb-corsair-native

$(BIN_DIR):
	mkdir -p $@

$(BIN_DIR)/rgb-sim: rgb_sim.c rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ rgb_sim.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/test-rgb-engine: test_rgb_engine.c rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_engine.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/test-ddr5-packet: test_corsair_ddr5_packet.c corsair_ddr5_packet.c corsair_ddr5_packet.h rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_corsair_ddr5_packet.c corsair_ddr5_packet.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/rgb-ddr5-dryrun: rgb_ddr5_dryrun.c corsair_ddr5_packet.c corsair_ddr5_packet.h rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ rgb_ddr5_dryrun.c corsair_ddr5_packet.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/test-ddr5-transport: test_rgb_ddr5_transport.c rgb_ddr5_transport.c rgb_ddr5_linux.c rgb_ddr5_transport.h corsair_ddr5_packet.c corsair_ddr5_packet.h rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_ddr5_transport.c rgb_ddr5_transport.c rgb_ddr5_linux.c corsair_ddr5_packet.c $(LDLIBS)

# Compile the disabled and gated Linux backends but never link an enabled
# backend into a runnable test executable. No test accesses a real adapter.
$(BIN_DIR)/rgb_ddr5_linux_enabled.o: rgb_ddr5_linux.c rgb_ddr5_transport.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -DTENSOR_NATIVE_ENABLE_HARDWARE_WRITES -c -o $@ rgb_ddr5_linux.c

$(BIN_DIR)/rgb-manual: rgb_manual.c | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ rgb_manual.c

$(BIN_DIR)/test-rgb-manual: test_rgb_manual.c rgb_manual.c | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_manual.c

$(BIN_DIR)/rgb-stream: rgb_stream.c rgb_manual.c rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ rgb_stream.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/test-rgb-stream: test_rgb_stream.c rgb_stream.c rgb_manual.c rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_stream.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/rgb-unified: rgb_unified.c rgb_manual.c rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ rgb_unified.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/test-rgb-unified: test_rgb_unified.c rgb_unified.c rgb_manual.c rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_unified.c rgb_engine.c $(LDLIBS)

# Actual native Corsair DDR5 SMBus writer (opt-in only, never a CI device write).
$(BIN_DIR)/rgb-native-ram: rgb_native_ram_cli.c rgb_native_scheduler.c rgb_native_scheduler.h rgb_ddr5_linux.c rgb_ddr5_transport.c rgb_ddr5_transport.h corsair_ddr5_packet.c corsair_ddr5_packet.h rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -DTENSOR_NATIVE_ENABLE_HARDWARE_WRITES -o $@ rgb_native_ram_cli.c rgb_native_scheduler.c rgb_ddr5_linux.c rgb_ddr5_transport.c corsair_ddr5_packet.c rgb_engine.c $(LDLIBS)

# Direct native HID implementation: encoding and Linux hidraw I/O, zero SDK.
# The CLI is inspect-only; it never sends reports or takes cooling ownership.
$(BIN_DIR)/rgb-corsair-native: rgb_corsair_native_cli.c rgb_corsair_native_hid.c rgb_corsair_native_hid.h rgb_corsair_report_descriptor.c rgb_corsair_report_descriptor.h rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ rgb_corsair_native_cli.c rgb_corsair_native_hid.c rgb_corsair_report_descriptor.c $(LDLIBS)

$(BIN_DIR)/test-rgb-corsair-native: test_rgb_corsair_native_hid.c rgb_corsair_native_hid.c rgb_corsair_native_hid.h rgb_corsair_report_descriptor.c rgb_corsair_report_descriptor.h rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_corsair_native_hid.c rgb_corsair_native_hid.c rgb_corsair_report_descriptor.c $(LDLIBS)

$(BIN_DIR)/test-rgb-corsair-report-descriptor: test_rgb_corsair_report_descriptor.c rgb_corsair_report_descriptor.c rgb_corsair_report_descriptor.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_corsair_report_descriptor.c rgb_corsair_report_descriptor.c $(LDLIBS)

$(BIN_DIR)/test-rgb-native-scheduler: test_rgb_native_scheduler.c rgb_native_scheduler.c rgb_native_scheduler.h rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ test_rgb_native_scheduler.c rgb_native_scheduler.c rgb_engine.c $(LDLIBS)

$(BIN_DIR)/rgb-native-gpu: rgb_native_gpu_cli.c rgb_native_gpu.c rgb_native_gpu.h rgb_native_scheduler.c rgb_native_scheduler.h rgb_engine.c rgb_engine.h | $(BIN_DIR)
	$(CC) $(CFLAGS) -o $@ rgb_native_gpu_cli.c rgb_native_gpu.c rgb_native_scheduler.c rgb_engine.c $(LDLIBS)

check: $(BIN_DIR)/rgb-corsair-native $(BIN_DIR)/test-rgb-corsair-native $(BIN_DIR)/test-rgb-corsair-report-descriptor $(BIN_DIR)/rgb-native-ram $(BIN_DIR)/test-rgb-native-scheduler $(BIN_DIR)/rgb-native-gpu $(BIN_DIR)/test-rgb-unified $(BIN_DIR)/rgb-unified $(BIN_DIR)/test-rgb-stream $(BIN_DIR)/rgb-stream $(BIN_DIR)/test-rgb-manual $(BIN_DIR)/rgb-manual $(BIN_DIR)/test-rgb-engine $(BIN_DIR)/rgb-sim $(BIN_DIR)/test-ddr5-packet $(BIN_DIR)/rgb-ddr5-dryrun $(BIN_DIR)/test-ddr5-transport $(BIN_DIR)/rgb_ddr5_linux_enabled.o
	./$(BIN_DIR)/test-rgb-corsair-native
	./$(BIN_DIR)/test-rgb-corsair-report-descriptor
	./$(BIN_DIR)/rgb-corsair-native --packet link
	./$(BIN_DIR)/rgb-corsair-native --packet commander
	./$(BIN_DIR)/test-rgb-native-scheduler
	python3 -m py_compile rgb_live_trial.py
	python3 -m unittest discover -s . -p 'test_rgb_*.py' -v
	./$(BIN_DIR)/test-rgb-unified
	./$(BIN_DIR)/rgb-unified --dry-run
	./$(BIN_DIR)/test-rgb-stream
	./$(BIN_DIR)/rgb-stream --effect aurora --fps 120 --seconds 1
	./$(BIN_DIR)/test-rgb-manual
	./$(BIN_DIR)/test-ddr5-transport
	./$(BIN_DIR)/test-ddr5-packet
	./$(BIN_DIR)/rgb-ddr5-dryrun
	./$(BIN_DIR)/test-rgb-engine
	./$(BIN_DIR)/rgb-sim --effect rainbow --frames 3 --fps 60 --set-led 27 --set-color 12ABEF
	./$(BIN_DIR)/rgb-sim --effect wave --frames 1 --fps 60
	./$(BIN_DIR)/rgb-sim --bench 100000

clean:
	rm -rf $(BIN_DIR)
