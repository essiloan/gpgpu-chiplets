#!/home/s8/Babel/.venv/bin/python
"""rtl_lexical_precheck.py - ADVISORY SystemVerilog lexical precheck.

⚠️  ADVISORY / NON-GATING. This is NOT a synthesizability signoff.

It applies FIVE regex-level rules (NO_INITIAL, NO_DELAY, NO_FORCE, NO_RELEASE,
NO_WAIT) after stripping comments/strings. It can only catch the coarsest,
lexically-visible non-synthesizable constructs — it does NOT understand
hierarchy, types, latch inference, port widths, clock domains, or FSM encoding.

Authoritative synthesizability evidence comes from:
  * Slang / Xcelium (xrun) elaboration — real language + elaboration checks;
  * Cadence Genus synthesis — real latch inference, width, timing, DFT checks.

Do NOT treat a PASS here as "the RTL is synthesizable". Treat a FAIL here as an
early, cheap hint to fix an obvious non-synth construct before the real tools
run. The `status` field is PASS/FAIL only over the 5 lexical rules above.

(Renamed from synthesis_check.py, which overclaimed "9 rules"; synthesis_check.py
is kept as a thin backward-compat shim that imports from this module.)
"""

import re
import sys
import json
from pathlib import Path
from datetime import datetime

# The FIVE rules that are actually implemented (regex over comment/string-stripped
# source). Advisory only.
CRITICAL_RULES = [
    ("NO_INITIAL", r"\binitial\b(?!\s*@\s*\(\s*(?:posedge|negedge))"),
    ("NO_DELAY", r"#\d+"),
    ("NO_FORCE", r"\bforce\b"),
    ("NO_RELEASE", r"\brelease\b"),
    ("NO_WAIT", r"\bwait\s*\("),
]

def strip_comments_and_strings(content: str) -> str:
    """Remove // line comments, /* */ block comments, and string literals.

    Replaces stripped regions with spaces so the heuristics below cannot match
    cosmetic occurrences (e.g. `#5` inside a comment) and cause false CRITICALs.
    """
    out = []
    i = 0
    n = len(content)
    while i < n:
        c = content[i]
        nxt = content[i + 1] if i + 1 < n else ''
        if c == '/' and nxt == '/':
            while i < n and content[i] != '\n':
                out.append(' ')
                i += 1
        elif c == '/' and nxt == '*':
            out.append('  ')
            i += 2
            while i < n and not (content[i] == '*' and i + 1 < n and content[i + 1] == '/'):
                out.append('\n' if content[i] == '\n' else ' ')
                i += 1
            out.append('  ')
            i += 2
        elif c == '"':
            out.append(' ')
            i += 1
            while i < n and content[i] != '"':
                if content[i] == '\\' and i + 1 < n:
                    out.append('  ')
                    i += 2
                    continue
                out.append('\n' if content[i] == '\n' else ' ')
                i += 1
            if i < n:
                out.append(' ')
                i += 1
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def check_file(filepath):
    raw = filepath.read_text()
    content = strip_comments_and_strings(raw)
    violations = []
    for rule_name, pattern in CRITICAL_RULES:
        matches = re.findall(pattern, content, re.MULTILINE)
        if matches:
            violations.append({
                "rule": rule_name,
                "severity": "CRITICAL",
                "count": len(matches),
                "file": str(filepath),
            })
    return violations


def main():
    import argparse
    ap = argparse.ArgumentParser(
        description="ADVISORY SystemVerilog lexical precheck (NOT a synth signoff).")
    ap.add_argument("--input", "-i", dest="input_dir", default=None,
                    help="input directory (or file) to check")
    ap.add_argument("--report", "-r", dest="report_file", default=None,
                    help="output JSON report path")
    ap.add_argument("positional", nargs="*", help="[legacy] <input_dir> <report_file>")
    args = ap.parse_args()

    if args.input_dir is None and len(args.positional) >= 1:
        args.input_dir = args.positional[0]
    if args.report_file is None and len(args.positional) >= 2:
        args.report_file = args.positional[1]
    if not args.input_dir or not args.report_file:
        ap.error("--input <dir|file> and --report <file> are required "
                 "(or legacy positional <input_dir> <report_file>)")

    input_path = Path(args.input_dir)
    report_file = Path(args.report_file)

    if not input_path.exists():
        print(f"rtl_lexical_precheck: input not found: {input_path}", file=sys.stderr)
        sys.exit(2)

    all_violations = []
    if input_path.is_dir():
        sv_files = list(input_path.glob("**/*.sv"))
    else:
        sv_files = [input_path] if input_path.suffix == ".sv" else []

    for sv_file in sv_files:
        all_violations.extend(check_file(sv_file))

    critical_count = sum(1 for v in all_violations if v["severity"] == "CRITICAL")
    high_count = sum(1 for v in all_violations if v["severity"] == "HIGH")

    notes = [
        "ADVISORY lexical precheck only (5 regex rules: NO_INITIAL/NO_DELAY/"
        "NO_FORCE/NO_RELEASE/NO_WAIT). NOT a synthesizability signoff.",
        "Latch inference, width, single-clock, FSM encoding, recursion are NOT "
        "checked here; authoritative evidence comes from Slang/Xcelium "
        "elaboration + Cadence Genus synthesis.",
    ]

    report = {
        "timestamp": datetime.now().isoformat(),
        "tool": "rtl_lexical_precheck",
        "advisory": True,
        "input_dir": str(input_path),
        "files_checked": len(sv_files),
        "rules_implemented": [r[0] for r in CRITICAL_RULES],
        "summary": {"critical": critical_count, "high": high_count},
        "violations": all_violations,
        "notes": notes,
        "status": "FAIL" if critical_count > 0 else "PASS",
    }

    report_file.parent.mkdir(parents=True, exist_ok=True)
    report_file.write_text(json.dumps(report, indent=2))

    print("\n=== RTL Lexical Precheck (ADVISORY) ===")
    print(f"Files: {len(sv_files)}, CRITICAL: {critical_count}, HIGH: {high_count}")
    print(f"Status: {report['status']} (advisory, not a synth signoff)")
    print(f"Report: {report_file}")

    if report["status"] == "FAIL":
        sys.exit(1)


if __name__ == "__main__":
    main()
