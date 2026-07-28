# ASAP7 Innovus Sites & Floorplan Reference (cadence_harness)

Placement site / row naming for Innovus `create_floorplan -site`, consumed by
`bb-create-floorplan`. ASAP7 ships several site definitions; the canonical one
for the `asap7sc7p5t` standard-cell library is used as the default.

## Site names (ASAP7 7.5t library)

| Site name                       | Row height | Used for |
|---------------------------------|-----------|----------|
| `asap7sc7p5t`        | 9-track   | **default** — full row, all 7.5t cells |
| `asap7sc7p5t_half_sites`        | 4.5-track | half-row, fine-grained placement |
| `asap7sc6t_full_sites`          | 7.8-track | 6t variant (different cell set) |
| `asap7sc7p5t_core_sites`        | 9-track   | core-only (no IO) |

`bb-create-floorplan` defaults to **`asap7sc7p5t`**. Override via
`--core-site` when integrating 6t macros or half-row structures.

## Why `-site` matters

Innovus `create_floorplan -utilization U` distributes the standard cells across
rows of the given site. If the site name does not exist in the loaded LEF,
Innovus fails with:

```
**ERROR: (IMPFP-0401): Site 'xxx' not found in any LEF.
```

Fix: check `read_lef` loaded the cell LEF (the site definition lives in the
ASAP7 cell LEF, NOT the tech LEF).

## create_floorplan flags

```tcl
create_floorplan -utilization 0.65 -aspect_ratio 1.0 -site asap7sc7p5t
```

- `-utilization 0.65` — target 65% core utilization (ASAP7 sweet spot; >80%
  risks congestion on this 7nm PDK).
- `-aspect_ratio 1.0` — square die; 2.0 = wide rectangle.
- `-site` — required for ASAP7 (Innovus cannot infer from LEF alone).

## editPin (IO placement)

```tcl
editPin -side N -pin { vdd vss }
editPin -side E -pin { rx_data[7:0] tx_data[7:0] }
```

- `-side` ∈ {N, S, E, W} (or {Left, Right, Top, Bottom}).
- `-pin { ... }` — space-separated port names; bus ranges accepted as literals.
- Pins not listed in any editPin are auto-placed by Innovus at `place` time.

## ccopt clock root

```tcl
set ccopt_clock_root <top_module>/<clk_pin>
```

Declares where CTS should start. The actual `ccopt_design` (clock tree
synthesis) runs in `bb-invoke-innovus`, not here.
