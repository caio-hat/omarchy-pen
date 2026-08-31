CC ?= gcc
CFLAGS ?= -O2 -Wall -Wextra

all: pen-collector

pen-collector: collector.c
	$(CC) $(CFLAGS) -o pen-collector collector.c

clean:
	rm -f pen-collector

.PHONY: all clean
