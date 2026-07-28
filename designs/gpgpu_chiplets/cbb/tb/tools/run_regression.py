#!/usr/bin/env python3
"""Run the CBB Verilator+C++ regression and emit reproducible evidence."""

from __future__ import annotations

import hashlib
import json
import re
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional


TESTS = [
    ("sync_fifo", "test-sync-fifo"),
    ("async_fifo", "test-async-fifo"),
    ("arbiters", "test-arbiters"),
    ("req_ack_sync", "test-req-ack"),
    ("reset_domain_controller", "test-reset-controller"),
    ("stream_router", "test-stream-router"),
    ("axi_lite_register_slice", "test-axi-lite"),
    ("sram_1p", "test-sram"),
    ("integrity", "test-integrity"),
    ("flow_control", "test-flow-control"),
]

RESULT_RE = re.compile(
    r"CBB_TEST_RESULT name=(\S+) status=(PASS|FAIL)(?: covered=(\d+) planned=(\d+))?"
)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def run_command(command: list[str], cwd: Path) -> tuple[int, str, float]:
    started = time.monotonic()
    proc = subprocess.run(
        command,
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors="replace",
        check=False,
    )
    return proc.returncode, proc.stdout, time.monotonic() - started


def coverage_category(metadata: str) -> Optional[str]:
    normalized = metadata.replace("\\x01", "\x01").replace("\\x02", "\x02")
    match = re.search(r"\x01page\x02([^\x01]+)", normalized)
    page = match.group(1).lower() if match else normalized.lower()
    if "toggle" in page:
        return "toggle"
    if "branch" in page or "expr" in page:
        return "branch"
    if "line" in page:
        return "line"
    return None


def parse_coverage(path: Path) -> dict[str, dict[str, object]]:
    counts = {name: {"covered": 0, "total": 0} for name in ("line", "branch", "toggle")}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if not line.startswith("C "):
            continue
        match = re.match(r"^C\s+'(.*)'\s+(\d+)\s*$", line)
        if not match:
            continue
        category = coverage_category(match.group(1))
        if category is None:
            continue
        hit_count = int(match.group(2))
        counts[category]["total"] += 1
        if hit_count > 0:
            counts[category]["covered"] += 1

    result: dict[str, dict[str, object]] = {}
    for category, values in counts.items():
        total = values["total"]
        covered = values["covered"]
        result[category] = {
            "covered": covered,
            "total": total,
            "percent": round(100.0 * covered / total, 2) if total else None,
        }
    return result


def parse_coverage_summary(output: str) -> dict[str, dict[str, object]]:
    result = {
        name: {"covered": 0, "total": 0, "percent": None}
        for name in ("line", "branch", "toggle", "expression")
    }
    pattern = re.compile(
        r"^\s*(line|branch|toggle|expr)\s*:\s*([0-9.]+)%\s*"
        r"\(\s*(\d+)\s*/\s*(\d+)\s*\)",
        re.MULTILINE,
    )
    for metric, percent, covered, total in pattern.findall(output):
        name = "expression" if metric == "expr" else metric
        result[name] = {
            "covered": int(covered),
            "total": int(total),
            "percent": float(percent),
        }
    return result


def main() -> int:
    root = Path(__file__).resolve().parents[5]
    cbb = root / "designs" / "gpgpu_chiplets" / "cbb"
    build = cbb / "generated" / "verilator"
    logs = build / "logs"
    logs.mkdir(parents=True, exist_ok=True)

    version_rc, version_out, _ = run_command(["verilator", "--version"], root)
    tool_version = version_out.strip() if version_rc == 0 else "unavailable"

    checks: list[dict] = []
    for name, target in [
        ("lint", "lint"),
        ("lint_sva", "lint-sva"),
        ("lint_examples", "lint-examples"),
    ]:
        rc, output, duration = run_command(["make", "-C", str(cbb / "tb"), target], root)
        log_path = logs / f"{name}.log"
        log_path.write_text(output, encoding="utf-8")
        checks.append(
            {
                "name": name,
                "status": "pass" if rc == 0 else "fail",
                "duration_seconds": round(duration, 3),
                "log": str(log_path.relative_to(root)).replace("\\", "/"),
            }
        )

    tests: list[dict] = []
    functional_covered = 0
    functional_planned = 0
    coverage_files: list[Path] = []
    for name, target in TESTS:
        rc, output, duration = run_command(["make", "-C", str(cbb / "tb"), target], root)
        log_path = logs / f"{name}.log"
        log_path.write_text(output, encoding="utf-8")
        match = RESULT_RE.search(output)
        covered = int(match.group(3)) if match and match.group(3) else 0
        planned = int(match.group(4)) if match and match.group(4) else 0
        status = "pass" if rc == 0 and match and match.group(2) == "PASS" else "fail"
        functional_covered += covered
        functional_planned += planned
        coverage_path = build / name / "coverage.dat"
        if coverage_path.is_file():
            coverage_files.append(coverage_path)
        tests.append(
            {
                "name": name,
                "status": status,
                "functional_covered": covered,
                "functional_planned": planned,
                "duration_seconds": round(duration, 3),
                "log": str(log_path.relative_to(root)).replace("\\", "/"),
                "coverage": str(coverage_path.relative_to(root)).replace("\\", "/")
                if coverage_path.is_file()
                else None,
            }
        )

    merged_path = build / "coverage_merged.dat"
    merge_error = None
    code_coverage: dict[str, dict[str, object]] = {
        name: {"covered": 0, "total": 0, "percent": None}
        for name in ("line", "branch", "toggle", "expression")
    }
    if coverage_files:
        command = ["verilator_coverage", "--write", str(merged_path)] + [
            str(path) for path in coverage_files
        ]
        merge_rc, merge_out, _ = run_command(command, root)
        (logs / "coverage_merge.log").write_text(merge_out, encoding="utf-8")
        if merge_rc == 0 and merged_path.is_file():
            summary_rc, summary_out, _ = run_command(
                ["verilator_coverage", "--report", "summary", str(merged_path)], root
            )
            (logs / "coverage_summary.log").write_text(summary_out, encoding="utf-8")
            if summary_rc == 0:
                code_coverage = parse_coverage_summary(summary_out)
            else:
                code_coverage = parse_coverage(merged_path)
                code_coverage["expression"] = {
                    "covered": 0,
                    "total": 0,
                    "percent": None,
                }
                merge_error = (
                    f"verilator_coverage summary failed with exit code {summary_rc}; "
                    "raw coverage parser used"
                )
        else:
            merge_error = f"verilator_coverage failed with exit code {merge_rc}"
    else:
        merge_error = "no coverage.dat files were produced"

    functional_percent = (
        round(100.0 * functional_covered / functional_planned, 2)
        if functional_planned
        else None
    )
    all_checks_pass = all(item["status"] == "pass" for item in checks)
    all_tests_pass = all(item["status"] == "pass" for item in tests)
    categories_present = all(
        code_coverage[name]["percent"] is not None
        for name in ("line", "branch", "toggle")
    )
    code_gate = categories_present and (
        code_coverage["line"]["percent"] >= 100.0
        and code_coverage["branch"]["percent"] >= 95.0
        and code_coverage["toggle"]["percent"] >= 90.0
    )

    input_paths = sorted(
        path
        for directory in (cbb / "rtl", cbb / "sva", cbb / "tb")
        for path in directory.rglob("*")
        if path.is_file() and "generated" not in path.parts and path.suffix != ".pyc"
    )
    inputs = [
        {
            "path": str(path.relative_to(root)).replace("\\", "/"),
            "sha256": sha256(path),
        }
        for path in input_paths
    ]

    report = {
        "schema_version": 1,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "design": "gpgpu_chiplets",
        "scope": "project-local CBB unit regression",
        "sim_engine": "verilator",
        "sim_engine_version": tool_version,
        "status": "pass" if all_checks_pass and all_tests_pass else "fail",
        "ready_for_synth": bool(
            all_checks_pass
            and all_tests_pass
            and functional_percent == 100.0
            and code_gate
        ),
        "functional_coverage": {
            "covered": functional_covered,
            "planned": functional_planned,
            "percent": functional_percent,
        },
        "code_coverage": code_coverage,
        "code_coverage_gate": code_gate,
        "coverage_merge_error": merge_error,
        "checks": checks,
        "tests": tests,
        "inputs": inputs,
        "limitations": [
            "Unit regression does not replace structural CDC/RDC analysis.",
            "Unit coverage does not prove AXI/HIPI system-level compliance.",
            "Synthesis, STA, physical implementation and signoff remain separate gates.",
        ],
    }
    report_path = cbb / "generated" / "test_report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
