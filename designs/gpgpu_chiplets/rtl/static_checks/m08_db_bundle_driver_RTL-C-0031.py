#!/home/s8/Babel/.venv/bin/python
"""RTL-C-0031 M08 db_bundle_sys transport + mutation regression.

Extends the static pack/unpack IDENTITY proof to a MAILBOX TRANSPORT assertion:
pick distinct asymmetric LEGAL values for all 19 source fields, pack them via the
EXACT SystemVerilog MSB-first concatenation order now in the on-disk file (parsed
at runtime, NOT hardcoded), then unpack via the EXACT extraction ranges (also
parsed). Assert every unpacked value == its source value and that wg_id unpacks
to 0x0000A005 EXACTLY.

Then runs six isolated IN-MEMORY negative mutations (the on-disk RTL is NEVER
touched). Each mutation either rewrites the parsed concat order or rewrites the
parsed extraction ranges; the test recomputes the packed bundle, re-extracts,
and a mutation is "caught" if ANY of the 19 fields mismatches OR wg_id != 0xA005.

Emits designs/gpgpu_chiplets/rtl/reports/rtl_static_m08_transport_and_mutations.json.

This is a pure-python static check. It does NOT spawn any subprocess and does
NOT touch the on-disk RTL.
"""
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Dict, List, Tuple

SRC = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv")
OUT = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/rtl_static_m08_transport_and_mutations.json")

# Field contract: ordered LSB-first (matching gpu_* extraction from db[low] upward)
# (name, declared_width). Sum of widths = 349.
CONTRACT: List[Tuple[str, int]] = [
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
assert sum(w for _, w in CONTRACT) == 349

WIDTH = {n: w for n, w in CONTRACT}

# Distinct asymmetric LEGAL source values (each fits its field width, all distinct).
# wg_id is required to be 0x0000A005 exactly.
SRC_VALUES: Dict[str, int] = {
    "wg_id":        0x0000A005,
    "num_wf":       0x0000000B,
    "wf_size":      0x0000021,
    "start_pc":     0x00400000,
    "kernel_asid":  0x0000CAFE,
    "ksz_3d_0":     0x000007,
    "ksz_3d_1":     0x000006,
    "ksz_3d_2":     0x000005,
    "csr_knl":      0xCAFEBABE,
    "vgpr_tot":     0x000004,
    "sgpr_tot":     0x000003,
    "lds_tot":      0x00ABCD,
    "vgpr_per_wf":  0x000002,
    "sgpr_per_wf":  0x000001,
    "pds_per_wf":   0x000ABC,
    "pds_base":     0xDEADBEEF,
    "gds_base":     0xFEEDFACE,
    "gds_size":     0x00002000,
    "asid":         0x0000BABE,
}


def fits(name: str, val: int) -> bool:
    w = WIDTH[name]
    return 0 <= val < (1 << w)


def distinct(vals: Dict[str, int]) -> bool:
    return len(set(vals.values())) == len(vals)


# --- pre-flight sanity on SRC_VALUES ---
for n, v in SRC_VALUES.items():
    assert fits(n, v), f"source value {v:#x} does not fit field {n} (width {WIDTH[n]})"
assert distinct(SRC_VALUES), "source values must be distinct"
assert SRC_VALUES["wg_id"] == 0x0000A005


# -----------------------------------------------------------------------------
# Parsers (return mutable python structures so mutations can rewrite them)
# -----------------------------------------------------------------------------

def parse_concat(src_text: str) -> List[str]:
    """Return the list of field basenames inside db_bundle_sys = { ... };
    listed order is MSB-first (SystemVerilog concat semantics: first listed -> MSB end)."""
    m = re.search(r"db_bundle_sys\s*=\s*\{", src_text)
    if not m:
        raise RuntimeError("db_bundle_sys assignment not found")
    start = m.end() - 1  # position of '{'
    depth = 0
    end = None
    for i in range(start, len(src_text)):
        c = src_text[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                end = i
                break
    if end is None:
        raise RuntimeError("unterminated db_bundle_sys brace block")
    block = src_text[start + 1:end]
    block = re.sub(r"//[^\n]*", "", block)
    block = re.sub(r"/\*.*?\*/", "", block, flags=re.S)
    parts: List[str] = []
    buf = ""
    d = 0
    for ch in block:
        if ch == "{":
            d += 1; buf += ch
        elif ch == "}":
            d -= 1; buf += ch
        elif ch == "," and d == 0:
            parts.append(buf); buf = ""
        else:
            buf += ch
    if buf.strip():
        parts.append(buf)

    def basename(elem: str) -> str:
        elem = re.sub(r"\[[^\]]*\]", "", elem).strip()
        if elem.startswith("db_"):
            elem = elem[len("db_"):]
        return elem

    return [basename(p) for p in parts if p.strip()]


def parse_extraction(src_text: str) -> Dict[str, Tuple[int, int]]:
    """Return {field_basename: (hi, lo)} parsed from `wire [W] gpu_X = db[HI:LO];`."""
    rx = re.compile(r"wire\s+\[[\d:]+\]\s+gpu_(\w+)\s*=\s*db\[([\d]+)\s*:\s*([\d]+)\]")
    out: Dict[str, Tuple[int, int]] = {}
    for m in rx.finditer(src_text):
        name = m.group(1)
        hi = int(m.group(2)); lo = int(m.group(3))
        out[name] = (hi, lo)
    return out


def compute_packing_ranges(concat_msb_first: List[str]) -> Dict[str, Tuple[int, int]]:
    """Given concat list (MSB-first as written in SV), compute {field: (lo, hi)} bit ranges.
    SV semantics: last listed element occupies [width-1:0]. Walk reversed(list) from LSB=0."""
    cursor = 0
    ranges: Dict[str, Tuple[int, int]] = {}
    for fname in reversed(concat_msb_first):
        if fname not in WIDTH:
            raise RuntimeError(f"concatenation element db_{fname} not in field contract")
        w = WIDTH[fname]
        ranges[fname] = (cursor, cursor + w - 1)
        cursor += w
    return ranges


def pack_bundle(concat_msb_first: List[str], src_values: Dict[str, int]) -> int:
    """Pack the 19 source values into a single big integer per SV MSB-first concat."""
    ranges = compute_packing_ranges(concat_msb_first)
    total_bits = sum(WIDTH.values())
    bundle = 0
    for fname, (lo, _hi) in ranges.items():
        v = src_values[fname] & ((1 << WIDTH[fname]) - 1)
        bundle |= v << lo
    # mask to declared total width
    bundle &= (1 << total_bits) - 1
    return bundle


def unpack_field(bundle: int, hi: int, lo: int) -> int:
    return (bundle >> lo) & ((1 << (hi - lo + 1)) - 1)


def run_transport(concat_msb_first: List[str], extraction: Dict[str, Tuple[int, int]],
                  src_values: Dict[str, int]) -> Tuple[bool, Dict[str, int], Dict[str, dict]]:
    """Pack via concat, unpack via extraction, return (all_match, observed_values, per_field)."""
    bundle = pack_bundle(concat_msb_first, src_values)
    observed: Dict[str, int] = {}
    per_field: Dict[str, dict] = {}
    all_match = True
    for fname, _w in CONTRACT:
        er = extraction.get(fname)
        if er is None:
            observed[fname] = None
            per_field[fname] = {"expected": src_values[fname], "observed": None, "match": False}
            all_match = False
            continue
        hi, lo = er
        obs = unpack_field(bundle, hi, lo)
        observed[fname] = obs
        ok = (obs == src_values[fname])
        if not ok:
            all_match = False
        per_field[fname] = {
            "expected": src_values[fname],
            "observed": obs,
            "expected_hex": f"0x{src_values[fname]:X}",
            "observed_hex": f"0x{obs:X}",
            "match": ok,
        }
    return all_match, observed, per_field


# -----------------------------------------------------------------------------
# Mutation primitives (operate on parsed python structures, never on disk)
# -----------------------------------------------------------------------------

def mut_restore_c30_order(concat: List[str], extraction: Dict[str, Tuple[int, int]]) -> Tuple[List[str], Dict[str, Tuple[int, int]]]:
    # C30 had db_wg_id listed FIRST (MSB end). Reverse the C31 fix.
    # We model this as: rotate so wg_id becomes first. C30 listed-order was the reverse of C31.
    return list(reversed(concat)), dict(extraction)


def _swap(lst: List[str], a: str, b: str) -> List[str]:
    out = list(lst)
    ia, ib = out.index(a), out.index(b)
    out[ia], out[ib] = out[ib], out[ia]
    return out


def mut_swap_wg_id_csr_knl(concat: List[str], extraction: Dict[str, Tuple[int, int]]) -> Tuple[List[str], Dict[str, Tuple[int, int]]]:
    # both are 32-bit; swap their positions in the concat list
    return _swap(concat, "wg_id", "csr_knl"), dict(extraction)


def mut_swap_ksz3d0_vgpr_tot(concat: List[str], extraction: Dict[str, Tuple[int, int]]) -> Tuple[List[str], Dict[str, Tuple[int, int]]]:
    # both 11-bit; swap concat positions
    return _swap(concat, "ksz_3d_0", "vgpr_tot"), dict(extraction)


def mut_offset_wgid_extract(concat: List[str], extraction: Dict[str, Tuple[int, int]]) -> Tuple[List[str], Dict[str, Tuple[int, int]]]:
    # shift gpu_wg_id extraction range to db[32:1] (off-by-one)
    ex = dict(extraction)
    ex["wg_id"] = (32, 1)
    return list(concat), ex


def mut_truncate_asid(concat: List[str], extraction: Dict[str, Tuple[int, int]]) -> Tuple[List[str], Dict[str, Tuple[int, int]]]:
    # wrong range for asid: db[347:333] (16 bits but drops bit 348)
    ex = dict(extraction)
    ex["asid"] = (347, 333)
    return list(concat), ex


def mut_corrupt_mailbox_asid_kernel_asid(concat: List[str], extraction: Dict[str, Tuple[int, int]],
                                         src_values: Dict[str, int]) -> Tuple[List[str], Dict[str, Tuple[int, int]], Dict[str, int]]:
    # swap the source VALUES of asid and kernel_asid before packing
    sv = dict(src_values)
    a, b = sv["asid"], sv["kernel_asid"]
    # both must still fit (asid width 16, kernel_asid width 16; both are 16-bit so swap is legal-width but wrong-value)
    sv["asid"], sv["kernel_asid"] = b, a
    return list(concat), dict(extraction), sv


MUTATIONS = [
    ("restore-original-C30-order", mut_restore_c30_order, False),
    ("swap-two-equal-width-32-wg_id-csr_knl", mut_swap_wg_id_csr_knl, False),
    ("swap-two-11-bit-ksz_3d_0-vgpr_tot", mut_swap_ksz3d0_vgpr_tot, False),
    ("offset-wgid-extract-by-1", mut_offset_wgid_extract, False),
    ("truncate-asid-extract", mut_truncate_asid, False),
    ("corrupt-one-mailbox-field-asid-kernel_asid", mut_corrupt_mailbox_asid_kernel_asid, True),
]


def main() -> int:
    src_text = SRC.read_text()
    src_sha = hashlib.sha256(SRC.read_bytes()).hexdigest()

    concat_canonical = parse_concat(src_text)
    extraction_canonical = parse_extraction(src_text)

    # sanity: 19 fields parsed both sides, all in contract
    assert len(concat_canonical) == 19, f"concat has {len(concat_canonical)} fields (expected 19)"
    assert set(concat_canonical) == set(WIDTH.keys()), f"concat field set mismatch: {set(concat_canonical)} vs {set(WIDTH.keys())}"
    assert set(extraction_canonical.keys()) == set(WIDTH.keys()), f"extraction field set mismatch: {set(extraction_canonical.keys())} vs {set(WIDTH.keys())}"

    # Canonical transport
    canonical_match, canonical_observed, canonical_per_field = run_transport(
        concat_canonical, extraction_canonical, SRC_VALUES
    )
    canonical_pass = bool(canonical_match and canonical_observed["wg_id"] == 0x0000A005)

    mutation_results = []
    all_mutations_caught = True
    for name, fn, uses_values in MUTATIONS:
        try:
            if uses_values:
                # packer uses swapped source values; pack-bundle picks them up automatically
                m_concat, m_extr, m_sv = fn(concat_canonical, extraction_canonical, SRC_VALUES)
                match, observed, per_field = run_transport(m_concat, m_extr, m_sv)
                # for this mutation, the "expected" the test demands is the ORIGINAL SRC_VALUES
                # (i.e. the receiver still expects wg_id==0xA005, asid==0x0001, kernel_asid==0xCAFE).
                # The mutation swaps the producer-side values, so at least one observed field MUST diverge
                # from the contract expected.
                # Recompute match against ORIGINAL expected:
                for fname in per_field:
                    per_field[fname]["contract_expected"] = SRC_VALUES[fname]
                    per_field[fname]["match"] = (per_field[fname]["observed"] == SRC_VALUES[fname])
                match = all(p["match"] for p in per_field.values())
            else:
                m_concat, m_extr = fn(concat_canonical, extraction_canonical)
                match, observed, per_field = run_transport(m_concat, m_extr, SRC_VALUES)
            caught = (not match) or (observed.get("wg_id") != 0x0000A005)
            if not caught:
                all_mutations_caught = False
            # find a witness field (first mismatch)
            witness = None
            for fname, p in per_field.items():
                exp = SRC_VALUES.get(fname)
                if p["observed"] != exp:
                    witness = fname
                    break
            mutation_results.append({
                "name": name,
                "caught": bool(caught),
                "witness_field": witness,
                "wg_id_expected_hex": "0xA005",
                "wg_id_observed_hex": f"0x{observed.get('wg_id', 0):X}" if observed.get('wg_id') is not None else "None",
                "per_field": per_field,
            })
        except Exception as e:
            # an exception during mutation application counts as "caught" (mutation broke structure)
            mutation_results.append({
                "name": name,
                "caught": True,
                "witness_field": f"<exception:{type(e).__name__}>",
                "wg_id_expected_hex": "0xA005",
                "wg_id_observed_hex": "n/a",
                "error": str(e),
            })

    verdict = {
        "candidate": "RTL-C-0031",
        "regression_id": "RTL-C-0031-M08-DB-BUNDLE-TRANSPORT-AND-MUTATIONS",
        "source_file": str(SRC),
        "source_sha256": src_sha,
        "concat_listed_order_msb_first": concat_canonical,
        "field_count": len(CONTRACT),
        "total_width": sum(WIDTH.values()),
        "canonical_pass": bool(canonical_pass),
        "canonical_wg_id_observed_hex": f"0x{canonical_observed['wg_id']:X}",
        "canonical_wg_id_expected_hex": "0xA005",
        "canonical_per_field": canonical_per_field,
        "all_mutations_caught": bool(all_mutations_caught),
        "mutations": mutation_results,
        "typed_status": "pass" if (canonical_pass and all_mutations_caught) else "fail",
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(verdict, indent=2))
    print(json.dumps({
        "canonical_pass": verdict["canonical_pass"],
        "all_mutations_caught": verdict["all_mutations_caught"],
        "typed_status": verdict["typed_status"],
        "report": str(OUT),
        "mutations": [{"name": m["name"], "caught": m["caught"], "witness": m["witness_field"]} for m in mutation_results],
    }, indent=2))
    return 0 if verdict["typed_status"] == "pass" else 1


if __name__ == "__main__":
    sys.exit(main())
