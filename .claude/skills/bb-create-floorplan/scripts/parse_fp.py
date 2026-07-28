#!/home/s8/Babel/.venv/bin/python
"""parse_fp.py — Phase 3: validate the rendered Innovus floorplan TCL.

Checks performed (no Innovus invocation — pure static checks on the TCL):
  1. bracket / brace balance
  2. only allowed Innovus commands present (read_lef/read_tech_lef/read_netlist/
     init_design/create_floorplan/editPin/set/saveDesign/exit)
  3. create_floorplan -utilization value is in (0,1)
  4. count editPin -pin { ... } tokens -> io_count; cross-check vs MAS.pad_list

Finalizes `valid`: all checks pass AND io_count matches MAS pad_list (when
MAS.pad_list is non-empty).
"""
from __future__ import annotations
import argparse
import json
import re
import sys
from pathlib import Path

ALLOWED_CMDS = {
    "read_lef", "read_tech_lef", "read_netlist", "init_design",
    "create_floorplan", "editPin", "set", "saveDesign", "exit",
    "create_rc_corner", "create_corner", "update_corner", "create_view",
    "#",  # comment lines
}
EDITPIN_RE = re.compile(r"editPin\s+-side\s+(\S+)\s+-pin\s*\{([^}]*)\}", re.IGNORECASE)
CFP_RE = re.compile(r"create_floorplan\s+(.*)", re.IGNORECASE)
CMD_LEAD = re.compile(r"^\s*([A-Za-z_]\w*)\b")


def _brace_balance(text: str) -> bool:
    depth = 0
    for ch in text:
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth < 0:
                return False
    return depth == 0


def _allowed_commands(text: str) -> tuple[bool, list[str]]:
    bad = []
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        m = CMD_LEAD.match(s)
        if not m:
            continue
        cmd = m.group(1)
        if cmd not in ALLOWED_CMDS:
            bad.append(cmd)
    return (not bad), bad


def _utilization_valid(text: str) -> tuple[bool, float | None]:
    m = CFP_RE.search(text)
    if not m:
        return False, None
    tail = m.group(1)
    um = re.search(r"-utilization\s+([\d.]+)", tail, re.IGNORECASE)
    if not um:
        return False, None
    try:
        u = float(um.group(1))
    except ValueError:
        return False, None
    return (0 < u < 1), u


def _count_editpin_pins(text: str) -> int:
    total = 0
    for m in EDITPIN_RE.finditer(text):
        pins = m.group(2).split()
        total += len(pins)
    return total


def parse_fp(tcl_path: str, mas_path: str | None) -> dict:
    if not Path(tcl_path).is_file():
        return {"valid": False, "error": f"TCL_NOT_FOUND: {tcl_path}",
                "io_count": 0, "utilization": None}
    text = Path(tcl_path).read_text(errors="replace")

    errors = []
    if not _brace_balance(text):
        errors.append("BRACE_IMBALANCE")
    ok_cmds, bad = _allowed_commands(text)
    if not ok_cmds:
        errors.append(f"UNKNOWN_COMMANDS: {bad}")
    ok_util, util = _utilization_valid(text)
    if not ok_util:
        errors.append("CREATE_FLOORPLAN_UTIL_INVALID")

    io_count = _count_editpin_pins(text)

    # cross-check io_count vs MAS.pad_list
    mas_pad_count = None
    if mas_path and Path(mas_path).is_file():
        try:
            mas = json.loads(Path(mas_path).read_text())
            pad_list = mas.get("pad_list", [])
            if isinstance(pad_list, list):
                mas_pad_count = len(pad_list)
        except json.JSONDecodeError:
            pass
    if mas_pad_count is not None and io_count != mas_pad_count and mas_pad_count > 0:
        errors.append(f"IO_COUNT_MISMATCH: tcl={io_count} mas_pad_list={mas_pad_count}")

    valid = not errors
    return {
        "valid": valid,
        "error": " ; ".join(errors) if errors else None,
        "io_count": io_count,
        "utilization": util,
        "mas_pad_count": mas_pad_count,
        "artifact_path": tcl_path,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tcl", required=True)
    ap.add_argument("--mas", default=None)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    report = parse_fp(args.tcl, args.mas)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 0 if report["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
