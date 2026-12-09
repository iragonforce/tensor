CC ?= cc
CFLAGS ?= -O2 -std=c11 -Wall -Wextra -Werror -pedantic
LDLIBS ?= -lm
BIN_DIR ?= build

.PHONY: all check clean
all: $(BIN_DIR)/rgb-sim $(BIN_DIR)/rgb-ddr5-dryrun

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

check: $(BIN_DIR)/test-rgb-engine $(BIN_DIR)/rgb-sim $(BIN_DIR)/test-ddr5-packet $(BIN_DIR)/rgb-ddr5-dryrun
	./$(BIN_DIR)/test-ddr5-packet
	./$(BIN_DIR)/rgb-ddr5-dryrun
	./$(BIN_DIR)/test-rgb-engine
	./$(BIN_DIR)/rgb-sim --effect rainbow --frames 3 --fps 60 --set-led 27 --set-color 12ABEF
	./$(BIN_DIR)/rgb-sim --effect wave --frames 1 --fps 60
	./$(BIN_DIR)/rgb-sim --bench 100000

clean:
	rm -rf $(BIN_DIR)
