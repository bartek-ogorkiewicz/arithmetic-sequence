NASM       = nasm
NASM_FLAGS = -f elf64 -w+all -w+error

CC         = gcc
CXX        = g++
CFLAGS     = -Wall -Wextra -std=c23 -O2
CXXFLAGS   = -Wall -Wextra -std=c++23 -O2
LDFLAGS    = -z noexecstack

EXAMPLES   = examples

.PHONY: all test test-cpp size clean

all: arithmetic_sequence.o

arithmetic_sequence.o: arithmetic_sequence.asm
	$(NASM) $(NASM_FLAGS) -o $@ $<

example_c: arithmetic_sequence.o $(EXAMPLES)/arithmetic_sequence_example.c $(EXAMPLES)/test_data.c
	$(CC) -c $(CFLAGS) -I$(EXAMPLES) -o example_c.o $(EXAMPLES)/arithmetic_sequence_example.c
	$(CC) $(LDFLAGS) -o $@ example_c.o arithmetic_sequence.o

test: example_c
	./example_c

example_cpp: arithmetic_sequence.o $(EXAMPLES)/arithmetic_sequence_example.cpp
	$(CXX) -c $(CXXFLAGS) -o example_cpp.o $(EXAMPLES)/arithmetic_sequence_example.cpp
	$(CXX) $(LDFLAGS) -o $@ example_cpp.o arithmetic_sequence.o -lgmp

test-cpp: example_cpp
	./example_cpp $(ARGS)

size: arithmetic_sequence.o
	size arithmetic_sequence.o

clean:
	rm -f *.o example_c example_cpp
