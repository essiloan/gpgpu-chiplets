---
title: "HIPI CRC9 Reference Generator — deterministic golden-vector spec (H-01 closure)"
revision: "arch-v2-g3-round-c3c-2026-07-12"
status: complete
scope: "M11 hipi_endpoint — HIPI_AXI_ONLY_2P5D CRC9 profile"
authority: "AUTHORITATIVE reference generator for all M11 CRC9 golden vectors; cited by FSM.md, tasks.md, verification.md, datapath.md, and interfaces/hipi_external_paif_flit.yaml"
---

# HIPI CRC9 Reference Generator

This document is the single, deterministic, human-readable reference generator for the
project-defined HIPI `HIPI_AXI_ONLY_2P5D` CRC9 profile. It is a **spec doc** (prose + explicit
equations), not runnable code. Every CRC9 golden vector used anywhere in the M11 artifact set is
defined here and nowhere else; all other artifacts cite this file as authoritative.

## 1. Frozen convention (authoritative)

| Parameter | Value | Note |
|---|---|---|
| width | 9 | CRC9 |
| numeric poly mask | **0x119** | AUTHORITATIVE — the numeric mask governs over any prose gloss |
| poly algebra | **x^9 + x^8 + x^4 + x^3 + 1** | feedback taps at bit positions 8, 4, 3, 0 in the low-9 shift-register representation |
| full generator G(x) | **0x319** (= x^9 + x^8 + x^4 + x^3 + 1) | 10-bit generator including the x^9 term |
| init | 0x000 | |
| RefIn | false | no input reflection |
| RefOut | false | no output reflection |
| XorOut | 0x000 | |
| bit order | MSB-first | header MSB first, then seq MSB first, then payload[367] down to payload[0] |

**CRITICAL poly-notation correction.** The numeric register XOR mask `0x119` expands algebraically
to **x^9 + x^8 + x^4 + x^3 + 1** (taps at 8, 4, 3, 0 in the 9-bit shift register; full generator =
0x319). The OLD prose gloss "x^9 + x^4 + x^3 + 1" is WRONG (that gloss corresponds to numeric mask
0x019 and yields DIFFERENT vectors). Everywhere the algebra is written it MUST read
`x^9 + x^8 + x^4 + x^3 + 1`, and **the numeric mask 0x119 is authoritative over any prose gloss.**

## 2. Input bitstring definition

The CRC9 is computed over exactly **389 bits**, fed MSB-first, in this order:

```
input_bits = header[4:0]  ||  sequence[15:0]  ||  user_payload[367:0]
           =   5 bits     +     16 bits       +      368 bits          = 389 bits
```

Feed order (MSB-first):
1. `header[4]`, `header[3]`, …, `header[0]`   (5 bits, MSB first)
2. `sequence[15]`, `sequence[14]`, …, `sequence[0]`   (16 bits, MSB first)
3. `user_payload[367]`, `user_payload[366]`, …, `user_payload[0]`   (368 bits, payload[367] down to payload[0])

The resulting 9-bit CRC value is placed in **`tail[8:0]`** (the 11-bit Flit tail carries CRC9[8:0]
+ 2 reserved/check bits).

## 3. Register-update equation (MSB-first LFSR)

Start with `crc = 0x000` (init). For each input bit `b`, in the order of §2:

```
msb = crc[8];                 // top bit of the 9-bit register
crc = (crc << 1) & 0x1FF;     // shift left, keep low 9 bits
if (msb ^ b) crc ^= 0x119;    // conditional feedback with the authoritative numeric mask
```

After all 389 bits have been consumed, `crc[8:0]` is the CRC9 value (XorOut = 0x000, RefOut =
false, so no final transform). This value is placed in `tail[8:0]`.

## 4. Equivalent polynomial-long-division statement

The same value is the remainder of polynomial long division in GF(2):

```
CRC9 = ( msg(x) · x^9 )  mod  G(x)
```

where:
- `msg(x)` is the 389-bit message interpreted MSB-first as a polynomial (input_bits of §2, with the
  first-fed bit as the highest-order coefficient);
- `G(x) = x^9 + x^8 + x^4 + x^3 + 1` = numeric **0x319** (the full 10-bit generator; the low 9 bits
  are the register mask 0x119, and the x^9 term is the implicit feedback tap).

The remainder is a degree-≤8 polynomial, i.e. the 9-bit CRC value, placed in `tail[8:0]`.

## 5. Golden vectors V1..V5 (authoritative)

Produced by **two independent implementations — a bitwise MSB-first LFSR (§3) and a polynomial
long-division in GF(2) (§4) — that AGREE**. These are the authoritative regenerated vectors.

| ID | header[4:0] | sequence[15:0] | user_payload[367:0] | CRC9 (tail[8:0]) |
|---|---|---|---|---|
| V1 | 0b00000 | 0x0000 | all-zero (368b) | **0x000** |
| V2 | 0b00001 | 0x0001 | bit[0]=1, all others 0 | **0x18C** |
| V3 | 0b11111 | 0xABCD | all-ones (368b) | **0x1B1** |
| V4 | 0b10101 | 0xFFFF | all-zero (368b) | **0x00D** |
| V5 | 0b00000 | 0x0001 | bits[367:304]=1 (64 ones), all others 0 | **0x07F** |

These are the FIELD-CRC values the TX engine writes into `tail[8:0]` and the RX checker compares
against (RX = direct recompute over the 389-bit field, compare to received `tail[8:0]`; RC-08).
They are NOT residue-after-append values.

## 6. withdrawn_provenance

> **WITHDRAWN — not reproducible from the frozen generator (Round C3C, 2026-07-12).**
>
> The previous vector set below was NEVER reproducible from the stated convention (width=9, numeric
> mask 0x119 = x^9 + x^8 + x^4 + x^3 + 1, init=0, RefIn=false, RefOut=false, XorOut=0, MSB-first over
> the 389-bit field). It is recorded here only as a provenance tombstone and MUST NOT be used as a
> live value anywhere:
>
> - ~~V2 = 0x03B~~  (WITHDRAWN — not reproducible)
> - ~~V3 = 0x1D3~~  (WITHDRAWN — not reproducible)
> - ~~V4 = 0x107~~  (WITHDRAWN — not reproducible)
> - ~~V5 = 0x167~~  (WITHDRAWN — not reproducible)
>
> The withdrawal also corrects the poly-notation error: the old prose gloss "x^9 + x^4 + x^3 + 1"
> (numeric 0x019) was WRONG; the authoritative algebra is **x^9 + x^8 + x^4 + x^3 + 1** with numeric
> mask **0x119** (full generator 0x319). V1 = 0x000 is unchanged (all-zero input trivially yields 0).
