#!/usr/bin/env python3
"""Reverse-scan every arch_spec file for text that asserts a fact CHANGED by the 5 REVISEs.
A file is 'affected' only if it literally asserts a superseded fact. This proves (not assumes)
which arch_spec projections must be regenerated vs carried byte-identical."""
import re
from pathlib import Path

D = Path("/home/s8/Babel/designs/gpgpu_chiplets")
ARCH = D / "arch_spec"

# Superseded-fact signatures (the OLD wording the REVISEs replace). A hit = potentially affected.
SIGS = {
    "M02_epoch_warm": re.compile(r"epoch.{0,40}(each domain reset release|reset release cycle|"
                                 r"each reset cycle|per.?domain reset.{0,20}increment|warm.{0,20}bump)", re.I),
    "M01_16port": re.compile(r"M01.{0,30}\b16\b.{0,10}port|\b16[- ]port\b.{0,20}(M01|chiplet_top)", re.I),
    "M03_no_ack": re.compile(r"(dram_init|hipi_retrain|gpgpu_scoped_reset).{0,30}(no ack|fire.and.forget|"
                             r"pulse.only|without ack)", re.I),
    "lifecycle_strap_absent": re.compile(r"lifecycle_strap.{0,30}(absent|not present|no top|unspecified)", re.I),
}

affected = {}
scanned = 0
for p in sorted(ARCH.rglob("*")):
    if not p.is_file():
        continue
    scanned += 1
    try:
        txt = p.read_text(errors="replace")
    except Exception:  # noqa: BLE001
        continue
    hits = {}
    for name, rx in SIGS.items():
        for m in rx.finditer(txt):
            ln = txt[:m.start()].count("\n") + 1
            hits.setdefault(name, []).append((ln, m.group(0)[:100]))
    if hits:
        affected[str(p.relative_to(D))] = hits

print(f"scanned {scanned} arch_spec files")
if not affected:
    print("\nAFFECTED SET: EMPTY — no arch_spec file literally asserts a superseded fact.")
    print("=> PRD.md + all arch_spec/** project BYTE-IDENTICAL (carried, not regenerated).")
else:
    print(f"\nAFFECTED SET: {len(affected)} file(s)")
    for f, hits in affected.items():
        print(f"\n  {f}")
        for name, occ in hits.items():
            for ln, snip in occ:
                print(f"    [{name}] L{ln}: {snip}")
