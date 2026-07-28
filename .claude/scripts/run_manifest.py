#!/home/s8/Babel/.venv/bin/python
"""run_manifest.py — shared helper to write a schema-valid Cadence run manifest.

Populates ``designs/<design>/runs/<runTag>_<stage>/manifest.json`` with REAL provenance
(startedAt / endedAt / exitCode / tool / inputs / outputs / command), conforming to
``.claude/schemas/run_manifest.schema.json`` (draft 2020-12).

Addresses harness audit H7 / P1.11: before this, ``maintain_project_layout.py`` only
wrote a placeholder stub (``stage="<stage>"``, ``status="planned"``) into a literal
``runs/RUN_TAG_STAGE/`` directory, and no EDA skill ever filled the real fields.

Import contract (runners live at ``.claude/skills/bb-invoke-<skill>/scripts/run_*.py``,
four parents up = project root)::

    import sys
    from pathlib import Path
    _SCRIPTS = Path(__file__).resolve().parents[4] / ".claude" / "scripts"
    if str(_SCRIPTS) not in sys.path:
        sys.path.insert(0, str(_SCRIPTS))
    from run_manifest import write_manifest
"""
from __future__ import annotations
import hashlib
import json
from pathlib import Path

SCHEMA_VERSION = "1.0"


def _sha(path) -> str | None:
    p = Path(path)
    if not p.is_file():
        return None
    h = hashlib.sha256()
    h.update(p.read_bytes())
    return h.hexdigest()


def _artifact(path, kind=None) -> dict:
    return {"path": str(path), "sha256": _sha(path), "kind": kind}


def _norm(items) -> list[dict]:
    out = []
    for it in (items or []):
        if isinstance(it, (tuple, list)):
            out.append(_artifact(it[0], it[1] if len(it) > 1 else None))
        else:
            out.append(_artifact(it))
    return out


def write_manifest(run_dir, *, design, stage, run_tag, status, tool_name,
                   tool_version=None, tool_binary=None, platform="asap7",
                   command="", inputs=None, outputs=None,
                   started_at=None, ended_at=None, exit_code=None, notes=None) -> str:
    """Write ``manifest.json`` under ``run_dir`` and return its path.

    ``status`` ∈ planned|running|pass|fail|blocked.
    ``inputs``/``outputs`` are lists of path strings or ``(path, kind)`` tuples.
    """
    manifest = {
        "schemaVersion": SCHEMA_VERSION,
        "design": design,
        "stage": stage,
        "runTag": run_tag,
        "status": status,
        "tool": {"name": tool_name, "version": tool_version, "binary": tool_binary},
        "platform": platform,
        "inputs": _norm(inputs),
        "outputs": _norm(outputs),
        "command": command,
        "startedAt": started_at,
        "endedAt": ended_at,
        "exitCode": exit_code,
        "notes": notes or [],
    }
    rd = Path(run_dir)
    rd.mkdir(parents=True, exist_ok=True)
    out = rd / "manifest.json"
    out.write_text(json.dumps(manifest, indent=2))
    return str(out)
