# ASAP7 Cadence MMMC Corner Periods

Per-corner clock-period / margin guidance consumed by `bb-create-sdc`. Corner
naming and the sign-off set are the harness canonical ones from
`references/asap7_cadence_corners.md` (single source of truth). Voltages here
follow the Cadence MMMC standard (0.72/0.77/0.88 V).

## Canonical sign-off corners (ASAP7 has no SF/FS)

| Corner          | Type              | Vdd    | Temp  | Speed Factor | Liberty glob |
|-----------------|-------------------|--------|-------|--------------|--------------|
| `ss_0p72v_100c` | Worst (setup)     | 0.72 V | +100℃ | 0.7x         | `*SS*.lib`   |
| `tt_0p77v_25c`  | Typical           | 0.77 V | +25℃  | 1.0x         | `*TT*.lib`   |
| `ff_0p88v_m40c` | Best (hold)       | 0.88 V | −40℃  | 1.3x         | `*FF*.lib`   |

## Recommended margins by corner

| Corner          | Setup Margin | Hold Margin | Clock Uncertainty |
|-----------------|-------------|-------------|-------------------|
| `tt_0p77v_25c`  | 10%         | 5%          | 0.05 ns           |
| `ss_0p72v_100c` | 20%         | 10%         | 0.10 ns           |
| `ff_0p88v_m40c` | 5%          | 15%         | 0.03 ns           |

## Period calculation

```
target_period = 1000 / target_freq_mhz    # ns
ss_period     = target_period / 0.7       # slow corner needs longer period
ff_period     = target_period / 1.3       # fast corner can use shorter period
```

## Per-stage corner usage

| Stage          | Tool              | Corners                     |
|----------------|-------------------|-----------------------------|
| Synthesis      | Genus             | `tt_0p77v_25c` (single)     |
| Post-synth STA | Tempus / Innovus  | all 3 (MMMC, no SPEF)       |
| Post-route STA | Tempus / Innovus  | all 3 (MMMC + SPEF/Quantus) |

## Sign-off policy

- Setup must close at `ss_0p72v_100c` (WNS ≥ 0).
- Hold must close at `ff_0p88v_m40c` (WNS ≥ 0).
- Every corner's `timing_met == true`.

## Usage notes

- `bb-create-sdc` default `process_corner = tt_0p77v_25c` (synthesis single-corner).
- For first-run synthesis, use typical corner with relaxed margins.
- MMMC (multi-mode multi-corner) sign-off is Tempus's job post-route — not the
  SDC's concern; the SDC is corner-agnostic.
- Forbidden spellings: `tt_0p7v_25c`, `TT_0p77V_25C`, `tt-0p77v-25c`, `tt_0.77v_25c`.
