#!/home/s8/Babel/.venv/bin/python
"""run_sdc_gen.py — Phase 2 driver: invoke render_sdc_py.py to produce the MAS-driven SDC.

Thin wrapper that records the artifact path + a stamp and hands off to parse_sdc.py /
validate_sdc.py for the syntax check. Mirrors the `$BB_CAD_PYTHON <script> > <artifact>`
contract.

ADR-016: SDC derives from MAS. The renderer (render_sdc_py.py) reads mas.json
clock_domains/io_timing/path_exceptions and emits generic, design-agnostic constraints —
NOT a hardcoded example design. (gen_sdc.py remains as a no-MAS single-clock fallback.)
"""
from __future__ import annotations
import argparse
import json
import subprocess
import sys
from pathlib import Path


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--design", required=True)
    ap.add_argument("--mas-dir", required=True, help="MAS directory (mas.json expected inside)")
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--target-freq", type=int, default=500)
    ap.add_argument("--corner", default="tt_0p77v_25c")
    ap.add_argument("--io-delay-pct", type=float, default=0.3)
    ap.add_argument("--stamp", required=True)
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    mas_json = Path(args.mas_dir) / "mas.json"
    # Prefer the MAS-driven renderer; fall back to the single-clock generator only if mas.json
    # is absent (gen_sdc.py ignores MAS and synthesizes one clock at --target-freq).
    if mas_json.is_file():
        gen_script = Path(__file__).parent / "render_sdc_py.py"
        mas_arg = ["--mas-path", str(mas_json)]
    else:
        gen_script = Path(__file__).parent / "gen_sdc.py"
        mas_arg = ["--mas-dir", args.mas_dir]

    proc = subprocess.run(
        [sys.executable, str(gen_script),
         "--design", args.design,
         "--out-dir", str(out_dir), "--target-freq", str(args.target_freq),
         "--corner", args.corner, "--io-delay-pct", str(args.io_delay_pct),
         *mas_arg],
        text=True, capture_output=True,
    )
    log_path = out_dir / f"sdc_gen_{args.stamp}.log"
    log_path.write_text(proc.stdout + "\n" + proc.stderr + f"\nexit:{proc.returncode}\n")

    sdc_path = out_dir / f"{args.design}.sdc"
    result = {
        "artifact_path": str(sdc_path) if sdc_path.is_file() else None,
        "log_path": str(log_path),
        "stamp": args.stamp,
        "renderer": "render_sdc_py" if mas_json.is_file() else "gen_sdc(fallback)",
        "gen_returncode": proc.returncode,
    }
    print(json.dumps(result, indent=2))
    return 0 if sdc_path.is_file() else 1


if __name__ == "__main__":
    sys.exit(main())
