CC ?= gcc
CFLAGS ?= -O2 -Wall -Wextra -D_GNU_SOURCE

all: pen-collector

pen-collector: collector.c
	$(CC) $(CFLAGS) -o pen-collector collector.c

tools/pen-debugger: tools/pen-debugger.c
	$(CC) $(CFLAGS) -o tools/pen-debugger tools/pen-debugger.c

clean:
	rm -f pen-collector tools/pen-debugger

.PHONY: all clean
