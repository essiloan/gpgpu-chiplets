# ASAP7 Physical Verification Decks — cadence_harness

Documents the Innovus built-in `verify_*` commands (the PRIMARY engine on this box) and the
documented Pegasus/Calibre upgrade path (not installed). Replaces open-source Babel's
magic-DRC + klayout-DRC + netgen-LVS.

## Reality on this box

| Deck | Engine | Status |
|------|--------|--------|
| `innovus` (default) | Innovus `verify_drc` + `verifyConnectivity` + `verifyGeometry` | **INSTALLED** — primary |
| `pegasus` | Cadence Pegasus (distributed, GPU) | NOT installed → `DECK_BINARY_NOT_INSTALLED` |
| `calibre` | Mentor/Siemens Calibre | NOT installed → `DECK_BINARY_NOT_INSTALLED` |
| `assura` | Cadence Assura | NOT installed |

Logical LVS (RTL↔netlist equivalence) is **NOT** this skill's job — it is delegated to
`bb-invoke-conformal` (Conformal LEC). This skill verifies the **physical** layer: routing
DRC, pin/net connectivity, shape geometry.

## Innovus verify_* commands (PRIMARY)

```tcl
restoreDesign <top> route path/to/<top>.enc

# 1. Routing DRC — spacing, width, via, short, open, antenna
verify_drc -limit 10000 -report drc.rpt

# 2. Connectivity — every pin physically wired, no floating/shorted nets
verifyConnectivity -noAntenna -report conn.rpt

# 3. Geometry — shapes legal, no off-grid, no self-intersection
verifyGeometry -noAntenna -report geom.rpt
```

| Command | Catches |
|---------|---------|
| `verify_drc` | metal spacing, min-width, via enclosure, shorts, opens, antenna (if `-noAntenna` omitted) |
| `verifyConnectivity` | dangling pins, unconnected nets, partially-connected nets |
| `verifyGeometry` | off-grid shapes, illegal vias, self-intersecting polygons, snapped-vertex errors |

The `-report` files are plain text; `parse_physverify.py` counts violations / reads the
connectivity verdict from them.

## Key difference: in-flow DRC vs sign-off DRC

| Aspect | Innovus `verify_drc` (in-flow) | Pegasus/Calibre (sign-off) |
|--------|-------------------------------|----------------------------|
| What it checks | Innovus's own routing vs Innovus's LEF/via rules | final GDS vs foundry rule deck |
| Where | DEF level (post-route, pre-streamOut) | GDS level (post-streamOut) |
| Foundry rule deck | NO — uses ASAP7 LEF abstract | YES — full ASAP7 rule deck (Calibre ships one) |
| Authority | "did Innovus route legally?" | "will this fabricate?" |
| Speed | seconds-minutes | hours (distributed) |

**Implication:** Innovus `verify_drc` clean ≠ tape-out clean. It only guarantees Innovus didn't
violate its own routing constraints. A real foundry sign-off needs Pegasus/Calibre + the ASAP7
rule deck. On this box, accept Innovus DRC as the in-flow gate and document the gap.

## ASAP7 + Calibre (when licensed)

ASAP7 ships a Calibre rule deck (`asap7_*_calibre.drc` / `_lvs.drc`). When Calibre is installed:
```bash
calibre -drc -hier asap7_calibre.drc -layout <top>.gds -top <top>
calibre -lvs asap7_calibre.lvs -layout <top>.gds -source <netlist>.v -top <top>
```
The skill's `--deck calibre` path renders exactly this comment block (so the upgrade is
self-documenting) and refuses to run until the binary is on PATH.

## ASAP7 + Pegasus (when licensed)

```bash
pegasus -svrf asap7_pegasus.svrf -l <lef_files> -g <top>.gds -top <top>
```
Pegasus needs the SVRF deck converted from the ASAP7 Calibre deck (ASAP7 doesn't ship a native
Pegasus deck). Documented in the rendered TCL comment block.

## Logical vs physical LVS — division of labor

| Verification | Tool in this harness |
|--------------|---------------------|
| Logical equivalence (RTL ↔ netlist) | **bb-invoke-conformal** (Conformal LEC) |
| Physical connectivity (pin/net wired) | **this skill** (`verifyConnectivity`) |
| Physical DRC (spacing/width/via) | **this skill** (`verify_drc`) |
| Full GDS sign-off DRC/LVS | Pegasus/Calibre (NOT installed — documented upgrade) |

Open-source Babel conflated these (netgen did SPICE-LVS, magic did DRC). The Cadence harness
splits them cleanly: Conformal owns logic, Innovus owns physical, Pegasus/Calibre owns sign-off.
