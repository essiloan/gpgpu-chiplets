#!/home/s8/Babel/.venv/bin/python
"""cadence_tcl_helpers.py — shared TCL snippet builders for Cadence invoke skills.

Single source of truth for cross-skill TCL constructs so the five Innovus-consuming
skills (bb-invoke-innovus / -tempus / -quantus / -voltus / -physverify) emit identical,
correct syntax. Before this module existed, ``restoreDesign`` was emitted in three
different conventions across those skills (see harness audit 2026-07-08, finding H1).

These are pure string builders — no tool invocation, no I/O.

Import contract (every renderer lives at
``.claude/skills/bb-invoke-<skill>/scripts/render_<skill>.tcl.py``, four parents up
from which is the project root)::

    import sys
    from pathlib import Path
    _SCRIPTS = Path(__file__).resolve().parents[4] / ".claude" / "scripts"
    if str(_SCRIPTS) not in sys.path:
        sys.path.insert(0, str(_SCRIPTS))
    from cadence_tcl_helpers import restore_design, restore_design_overwrite
"""
from __future__ import annotations


def restore_design(cell: str, view: str, enc: str) -> str:
    """Return the ``restoreDesign`` line for a saved Innovus ``.enc`` directory.

    Innovus syntax is ``restoreDesign [<cell_name> <view_name>] <file_name>``.
    The unified P&R flow (``bb-invoke-innovus``) does ``saveDesign <name>.enc`` after
    routing, so the canonical restored cell name is the top module and the canonical
    view name is ``route``. ``enc`` may be the ``.enc`` directory (with or without a
    trailing slash); it is rendered literally.
    """
    return f"restoreDesign {cell} {view} {enc.rstrip('/')}"


def restore_design_overwrite(enc: str) -> str:
    """Return the ``restoreDesign ... -overwrite`` line for Innovus subset actions.

    Used when a subset action (e.g. ``verify_drc`` only) loads a previously-saved
    ``.enc`` and no explicit cell/view naming is required. The ``-overwrite`` modifier
    replaces any same-named design already in memory.
    """
    return f"restoreDesign {enc.rstrip('/')} -overwrite"
