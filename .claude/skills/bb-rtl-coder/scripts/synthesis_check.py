#!/home/s8/Babel/.venv/bin/python
"""synthesis_check.py - DEPRECATED thin shim.

Renamed to rtl_lexical_precheck.py to stop overclaiming: this is an ADVISORY
lexical precheck (5 regex rules), NOT a synthesizability signoff. Authoritative
synthesizability evidence comes from Slang/Xcelium elaboration + Cadence Genus.

This shim re-exports the implementation and delegates the CLI so existing callers
keep working. New callers should invoke rtl_lexical_precheck.py directly.
"""
from __future__ import annotations

from rtl_lexical_precheck import (  # noqa: F401  (re-exported for back-compat)
    CRITICAL_RULES,
    strip_comments_and_strings,
    check_file,
    main,
)

if __name__ == "__main__":
    main()
