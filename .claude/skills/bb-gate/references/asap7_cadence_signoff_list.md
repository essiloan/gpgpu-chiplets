# ASAP7 Cadence Sign-off Corner List (cadence_harness gate policy)

The sign-off corner set baked into the `synth` and `pd` gates. Mirrors the open-source
`asap7_corner_signoff_list.md` but tightens voltages to the Cadence MMMC standard.

## Three sign-off corners

| Corner | Type | Temp | Voltage | Role |
|--------|------|------|---------|------|
| `ss_0p72v_100c` | Worst (setup) | +100 °C | 0.72 V | setup must close here |
| `tt_0p77v_25c` | Typical | +25 °C | 0.77 V | nominal |
| `ff_0p88v_m40c` | Best (hold) | −40 °C | 0.88 V | hold must close here |

## Gate acceptance

- **synth gate `timing_met`**: `wns_ns >= 0` AND every `corners[].timing_met == true`.
  Synthesis-stage default single corner: `tt_0p77v_25c`.
- **pd gate `timing_met`**: every `timing_corners[].timing_met == true` across all three corners
  with SPEF from Quantus + crosstalk delta reported.

## Soft gate (Voltus, ASAP7-specific)

ASAP7 nominal V_DD = 0.7 V → IR-drop sensitive. PD gate warning `ir_drop_soft_budget`:
worst IR drop `< 35 mV` (5% of 0.7 V). Voltus evidence (`ir_drop_mv`, `em_violations`,
`power_mw`) is mandatory, but the 35 mV IR threshold is a **soft** check: exceeding it warns
and keeps a PDN improvement item open instead of hard-blocking the research-flow gate.

## What is NOT signed off (documented gaps)

- No standalone **Tempus** on this box → timing sign-off runs through Innovus integrated timing.
- No **Pegasus / Calibre** → in-design DRC/connectivity via Innovus `verify_drc` /
  `verifyConnectivity`; logical equivalence via Conformal LEC. This is not physical LVS signoff.
- ASAP7 has **no SF/FS corners** and **no Monte Carlo** — out of PDK scope.
