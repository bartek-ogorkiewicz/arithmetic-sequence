# arithmetic-sequence

Arithmetic-sequence term computation over **arbitrary size integers** (two's complement), in hand-written **x86-64 assembly** (NASM). Given the first two terms of an arithmetic sequence, it computes an arbitrary term:

$$A_k = A_0 + k \cdot (A_1 - A_0)$$

`A0`, `A1`, and `Ak` are signed integers of arbitrary size - each stored as `n` 64-bit words, little-endian, two's complement. `k` is a 64-bit signed index and may be negative. The full result is wider than the inputs (`64n + 128` bits), so the low `64n` bits are written to the output buffer and the top 128 bits are returned.

Written for the *Computer Architecture and Operating Systems* (AKSO) course at MIMUW.

## Interface

The routine is callable from C under the System V AMD64 ABI:

```c
typedef struct { uint64_t lo; int64_t hi; } int128_t;

int128_t arithmetic_sequence(uint64_t const *A0, uint64_t const *A1, uint64_t *Ak, size_t n, int64_t k);
```

- `A0`, `A1` - pointers to the two input terms, `n` words each.
- `Ak` - output buffer, `n` words; receives the low `64n` bits of the result.
- `n` - word count (`n > 0`).
- `k` - sequence index (may be negative).
- **returns** - the top 128 bits of the result as `{lo, hi}` (delivered in `rax:rdx` per the ABI).

## How it works

The result is built in six passes over the words, keeping all intermediate state in registers:

1. **Difference** `D = A1 - A0` over `n` words, propagating the borrow through the carry flag.
2. **Sign extension** of `D` into word `n`, computed from the borrow-out and the two operand signs without a conditional jump.
3. **Absolute value** of `D` - negated in place only when `D < 0`, so the following multiplication can be unsigned.
4. **Multiply** `|D| * |k|` word by word, propagating the carry. `|k|` is taken without a conditional jump and stays correct even for `k = INT64_MIN`.
5. **Restore sign** of the product, negating it only when `A1 - A0` and `k` have opposite signs.
6. **Add `A0`** back with sign extension, giving the final `64n + 128`-bit result.

Key properties:

- **No stack usage** and **no callee-saved registers touched** - the routine works entirely in the caller-saved (scratch) registers, so it never has to save or restore anything.
- **Two's complement throughout** - signs are handled with bit masks instead of conditional jumps, so the inner loops stay tight and their timing does not depend on the sign of the data.
- **Edge cases handled explicitly** - `INT64_MIN`, all-min / all-max operands, and the case where `A1 - A0` overflows past `n` words.

Each pass and the role of every register is documented inline in [`arithmetic_sequence.asm`](arithmetic_sequence.asm).

## Building and testing

```sh
make          # assemble arithmetic_sequence.o
make test     # run the C test driver (fixed table of cases)
make size     # print the routine's code size

# C++ test driver: checks the assembly against a GMP big-integer reference.
# Arguments are A0, A1, n, k. The example below computes 1 + 6 * (2 - 1) = 7:
make test-cpp ARGS="1 2 1 6"
```

The two test drivers live in [`examples/`](examples/) and are provided by the AKSO course, not authored here. The C one runs a fixed table of cases from [`examples/test_data.c`](examples/test_data.c); the C++ one computes the same result independently with the GMP arbitrary-precision library and compares it against the assembly, so it can be run on any inputs you pass.

The whole routine assembles to **211 bytes** of code.

## Requirements

- `nasm`
- `gcc` / `g++` with C23 / C++23 support
- `libgmp` and Boost.Multiprecision (only for `make test-cpp`)
