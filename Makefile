CC ?= gcc
CFLAGS ?= -O2 -Wall -Wextra -D_GNU_SOURCE

all: pen-collector tools/pen-slurp-bridge

pen-collector: collector.c
	$(CC) $(CFLAGS) -o pen-collector collector.c

tools/pen-slurp-bridge: tools/pen-slurp-bridge.c
	$(CC) $(CFLAGS) -o tools/pen-slurp-bridge tools/pen-slurp-bridge.c

clean:
	rm -f pen-collector tools/pen-slurp-bridge

.PHONY: all clean
