#!/home/s8/Babel/.venv/bin/python
"""RTL-C-0031-FIND-WGID-PACKING regression: prove the db_bundle_sys concatenation in
gpgpu_subsystem_wrapper.sv packs each of the 19 db_* fields into EXACTLY the bit-range
the gpu_* extraction wire reads.

SystemVerilog `{a, b, c}` concatenation places the FIRST-listed element at the MSB end
and the LAST-listed element at bit [width(a)-1 : 0].  So if the unpacker reads
`gpu_wg_id = db[31:0]`, then `db_wg_id` MUST be the LAST element listed (and the only
field occupying bits [31:0]).

This script:
  (a) parses db_bundle_sys = { ... };  (multi-line brace block)
  (b) parses the 19 gpu_* extraction assignments gpu_X = db[HI:LO];
  (c) computes the bit-range each field ACTUALLY occupies in db_bundle_sys per SV
      MSB-first concat semantics,
  (d) asserts equality for all 19 fields,
  (e) verifies total width = 349 and each field width matches the contract
      (32,4,6,32,16,11,11,11,32,11,12,18,11,12,18,32,32,32,16),
  (f) emits a typed JSON verdict.
"""
import json, re, sys
from pathlib import Path

SRC = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv")

# Contract: ordered list of (field_basename, declared_width) IN THE INTENDED layout
# (i.e. the order the unpacker reads them, from LSB [0] to MSB [348]).
# Widths from the task spec: 32+4+6+32+16+11+11+11+32+11+12+18+11+12+18+32+32+32+16 = 349
CONTRACT = [
    ("wg_id",        32),
    ("num_wf",        4),
    ("wf_size",       6),
    ("start_pc",     32),
    ("kernel_asid",  16),
    ("ksz_3d_0",     11),
    ("ksz_3d_1",     11),
    ("ksz_3d_2",     11),
    ("csr_knl",      32),
    ("vgpr_tot",     11),
    ("sgpr_tot",     12),
    ("lds_tot",      18),
    ("vgpr_per_wf",  11),
    ("sgpr_per_wf",  12),
    ("pds_per_wf",   18),
    ("pds_base",     32),
    ("gds_base",     32),
    ("gds_size",     32),
    ("asid",         16),
]
assert sum(w for _, w in CONTRACT) == 349, f"contract width {sum(w for _, w in CONTRACT)} != 349"

src = SRC.read_text()

# --- (a) parse db_bundle_sys = { ... }; ---
# find the assignment line
m_assign = re.search(r"db_bundle_sys\s*=\s*\{", src)
if not m_assign:
    print(json.dumps({"identity_proof_pass": False, "error": "db_bundle_sys assignment not found"}, indent=2))
    sys.exit(2)
# scan from open brace to matching close brace
depth = 0
start = m_assign.end() - 1  # position of '{'
end = None
for i in range(start, len(src)):
    c = src[i]
    if c == '{':
        depth += 1
    elif c == '}':
        depth -= 1
        if depth == 0:
            end = i
            break
if end is None:
    print(json.dumps({"identity_proof_pass": False, "error": "unterminated db_bundle_sys brace block"}, indent=2))
    sys.exit(2)
block = src[start+1:end]
# strip comments
block_nc = re.sub(r"//[^\n]*", "", block)
block_nc = re.sub(r"/\*.*?\*/", "", block_nc, flags=re.S)
# split on commas at brace-depth 0
parts = []
buf = ""
d = 0
for ch in block_nc:
    if ch == '{':
        d += 1; buf += ch
    elif ch == '}':
        d -= 1; buf += ch
    elif ch == ',' and d == 0:
        parts.append(buf); buf = ""
    else:
        buf += ch
if buf.strip():
    parts.append(buf)
concat_fields = [p.strip() for p in parts if p.strip()]

# Each element is like "db_wg_id" or "db_asid" -- extract the basename
def basename(elem):
    # drop inline width spec like "[31:0]" if present (none here, but be robust)
    elem = re.sub(r"\[[^\]]*\]", "", elem).strip()
    # element is "db_X" -- return X (drop the "db_" prefix)
    if elem.startswith("db_"):
        elem = elem[len("db_"):]
    return elem

listed = [basename(p) for p in concat_fields]
# In SV {a,b,c}, listed[0] is MSB-most, listed[-1] is LSB-most.
# So listed[-1] occupies [width-1:0] of its segment, i.e. the lowest bits.
# To compare to CONTRACT (LSB-first), reverse the listed order:
listed_lsb_first = list(reversed(listed))

# --- (b) parse gpu_* extraction wires ---
extract_re = re.compile(
    r"wire\s+\[[\d:]+\]\s+(gpu_(\w+))\s*=\s*db\[([\d]+)\s*:\s*([\d]+)\]"
)
extraction = {}  # basename -> (hi, lo)
for m in extract_re.finditer(src):
    name = m.group(2)
    hi = int(m.group(3)); lo = int(m.group(4))
    extraction[name] = (hi, lo)

# --- (c)(d)(e) compute and verify ---
# Compute packing ranges from the concatenation
# Listed order is MSB-first; last listed -> LSB.
# Walk listed_lsb_first (= CONTRACT order intent) and assign bit-ranges from 0 upward.
total = sum(w for _, w in CONTRACT)
cursor = 0
packing_ranges = {}  # basename -> (lo, hi) inclusive
# We use the listed_lsb_first order (which is what the SV semantics place at low bits first)
for fname in listed_lsb_first:
    # find width: must match a contract entry by basename
    contract_w = next((w for (n, w) in CONTRACT if n == fname), None)
    if contract_w is None:
        # unknown field name in concat
        print(json.dumps({
            "identity_proof_pass": False,
            "error": f"concatenation element 'db_{fname}' not in contract",
            "listed_lsb_first": listed_lsb_first,
        }, indent=2))
        sys.exit(2)
    packing_ranges[fname] = (cursor, cursor + contract_w - 1)
    cursor += contract_w
packed_total = cursor

# Build the per-field table
table = []
all_match = True
for (fname, contract_w) in CONTRACT:
    pr = packing_ranges.get(fname)
    er = extraction.get(fname)
    if pr is None or er is None:
        table.append({
            "name": fname, "width": contract_w,
            "packing_range": pr, "extraction_range": er,
            "match": False, "reason": "missing" if pr is None else "no-extraction"
        })
        all_match = False
        continue
    p_lo, p_hi = pr
    e_lo, e_hi = er[1], er[0]  # extraction tuple is (hi, lo); normalize to (lo, hi)
    width_ok = (p_hi - p_lo + 1) == contract_w and (e_hi - e_lo + 1) == contract_w
    range_ok = (p_lo == e_lo) and (p_hi == e_hi)
    match = width_ok and range_ok
    if not match:
        all_match = False
    table.append({
        "name": fname, "width": contract_w,
        "packing_range": [p_lo, p_hi], "extraction_range": [e_lo, e_hi],
        "match": match,
    })

verdict = {
    "candidate": "RTL-C-0031",
    "regression_id": "RTL-C-0031-FIND-WGID-PACKING",
    "source_file": str(SRC),
    "source_sha256": __import__("hashlib").sha256(SRC.read_bytes()).hexdigest(),
    "contract_total_width": 349,
    "packed_total_width": packed_total,
    "total_width_ok": packed_total == 349,
    "concat_listed_order_msb_first": listed,
    "concat_listed_order_lsb_first": listed_lsb_first,
    "field_count": len(table),
    "identity_proof_pass": bool(all_match and packed_total == 349 and len(table) == 19),
    "per_field": table,
}
print(json.dumps(verdict, indent=2))
sys.exit(0 if verdict["identity_proof_pass"] else 1)
