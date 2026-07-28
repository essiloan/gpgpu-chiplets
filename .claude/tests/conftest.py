#!/home/s8/Babel/.venv/bin/python
"""pytest collection config for the harness test tree (HV-HARNESS-SWEEP-01).

Three harness fixtures predate the pytest convention and are **self-runner scripts**:
their ``test_*`` functions take injected positional arguments (``root``, ``design``,
``tmp``) that ``main()`` supplies, NOT pytest fixtures. pytest's auto-collection sees
those parameters as fixture requests and raises ``fixture 'root' not found`` — 18
false ERRORs that say nothing about harness health (each file passes 100% when run
through its own entrypoint).

Rather than rewrite three working, mutation-verified fixtures (a large, risky diff for
zero correctness gain), we:
  1. exclude them from *function* collection here, and
  2. run each one as a subprocess in ``test_self_runner_fixtures.py`` and assert rc==0.

Net effect: every guard in those files still runs under a plain ``pytest .claude/tests``,
and the suite is honest — no false ERRORs masking a real regression.
"""
from __future__ import annotations

# Self-runner fixtures: collected via subprocess in test_self_runner_fixtures.py.
collect_ignore = [
    "test_arch_h1_spine.py",
    "test_rtl_mirror_typed_semantics.py",
    "test_rtl_release_recovery.py",
]
