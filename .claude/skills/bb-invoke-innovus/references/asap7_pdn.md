# ASAP7 Power Delivery (Innovus) — cadence_harness

Canonical ASAP7 power-network recipe used by `render_innovus_tcl.py`'s `floorplan` action.
Source: `ASAP7_Cadence_调研报告.md` appendix A (addRing / addStripe block), cross-checked
against the metal-stack conventions in `asap7_cadence_assets.md`.

## Net names

ASAP7 standard-cell abstract uses two power/ground nets:

| Net | Role |
|-----|------|
| `VDD` | core power (0.7 V nominal) |
| `VSS` | core ground |

> Bigger designs with multiple power domains must declare them via a CPF (`init_design
> -init_cpf`) before `addRing`/`addStripe`. Single-domain flat designs (the harness default)
> can omit CPF — Innovus infers VDD/VSS from the cells' PG pins.

## Metal layers used for power

| Layer | Orientation | Role |
|-------|-------------|------|
| M8 (0.080 µm) | horizontal | power strap + ring left/right |
| M9 / Pad (0.080 µm, thickest) | vertical | power strap + ring top/bottom |

M1 is intra-cell only; M2–M7 are the NanoRoute signal range (see `innovus_pitfalls.md`).
Keeping power on M8/M9 only leaves the full M2–M7 stack for signal routing — do **not** route
power on M7 or the router starves.

## Ring (core perimeter)

```tcl
addRing -nets {VDD VSS} \
        -width 0.5 -spacing 0.2 \
        -layer {top M9 bottom M9 left M8 right M8}
```

| Param | Value | Meaning |
|-------|-------|---------|
| `-nets` | `{VDD VSS}` | both rails at once |
| `-width` | `0.5` µm | ring metal width |
| `-spacing` | `0.2` µm | VDD-to-VSS spacing |
| `-layer top/bottom` | `M9` | vertical segments (top & bottom edges run horizontally → use the horizontal metal? — see note) |
| `-layer left/right` | `M8` | horizontal segments |

> **Layer-direction caveat.** ASAP7's preferred directions are M8 = horizontal, M9 = vertical.
> The `addRing -layer {top M9 bottom M9 left M8 right M8}` mapping in the canonical TCL puts
> the top/bottom ring segments on M9 and left/right on M8 — this matches the report appendix
> and Innovus will auto-extend the correct vias at the corners. If your site file flips the
> preferred directions, swap M8↔M9 here; `verifyConnectivity` will catch a broken ring.

## Straps (core interior)

```tcl
addStripe -nets {VDD VSS} -layer M8 \
          -width 0.5 -spacing 0.5 -set_to_set_distance 10 -start_with first
addStripe -nets {VDD VSS} -layer M9 \
          -width 0.5 -spacing 0.5 -set_to_set_distance 10 -start_with first
```

| Param | Value | Meaning |
|-------|-------|---------|
| `-width` | `0.5` µm | strap width |
| `-spacing` | `0.5` µm | VDD-to-VSS gap within a pair |
| `-set_to_set_distance` | `10` µm | pitch between VDD–VSS pairs |
| `-start_with` | `first` | start from the first legal offset |

Both M8 (horizontal) and M9 (vertical) straps are emitted so the grid is a mesh — this is what
keeps IR drop tolerable at VDD = 0.7 V. For sign-off IR/EM, `bb-invoke-voltus` analyzes this
mesh against a VCD/FSDB activity factor.

## Sizing heuristics (tune in `bb-create-floorplan`)

- Small block (< 200 µm side): keep defaults above.
- Medium (200–500 µm): bump `-set_to_set_distance` to `20`, `-width 1.0`.
- Large / IR-critical: halve the set-to-set distance AND run Voltus; do not guess.
- Never set power-strap pitch so tight that signal routing on M2–M7 congests — watch
  `setPlaceMode -congEffort` and the post-route DRC count.

## What goes wrong

1. **`addRing` silently skipped** — net names don't match the abstract's PG pins (typo
   `Vdd`/`GND` vs ASAP7 `VDD`/`VSS`). Check with `dbGet [dbGet top.allNets.name VDD -p].name`.
2. **Float / open after route** — CPF missing for a multi-domain design; `verifyConnectivity`
   flags it.
3. **Ring DRCs on corners** — preferred-direction mismatch (see caveat above).
4. **IR-drop fails Voltus** — straps too sparse; tighten `-set_to_set_distance` (this skill
   does not auto-tune; `bba-guru-pd` iterates with Voltus feedback).
