#!/home/s8/Babel/.venv/bin/python
"""architecture_contract_ir.py — assemble + validate + render the executable ACIR.

Implements plan §8.2: the Architecture Contract IR is NOT one giant JSON — it is an INDEX
over the per-fact-class contract packages the arch workers author
(designs/<name>/architecture/contracts/{requirements,modules/*,connections,obligations,...})
plus a content-addressed acir_id that binds them and enters the candidate digest (§4.5).

This is the SOLE writer of designs/<name>/architecture/generated/architecture_contract_ir.json
and the derived views. It:

  build           — load every contract package, schema-validate each, RESOLVE every
                    cross-reference (module.requirements -> requirement_id, connection
                    endpoint -> (module_id, port), requirement.obligation_refs ->
                    obligation_id, ...), fail-closed on a dangling ref (ACIR_DANGLING_REF),
                    compute the deterministic acir_id, and write the index.
  generate-views  — render module_tree.md / port_tables.md / system_graph.md /
                    interface_skeleton/<rtl>.sv / sva_templates/<M>.sva FROM the index and
                    mark every one derived (§4.2: markdown/diagram/skeleton/SVA are derived,
                    never hand-authored beside the authority).
  validate        — re-validate an existing index + its sources against schemas + re-resolve
                    references (no write).
  show            — print the index.

Scope boundary (H3): this layer assembles + validates + resolves references + renders derived
views. It does NOT run graph conservation, counter bound, or transaction reference-model
CHECKS — those are the H4 static gate (architecture_graph_check.py / _counter_check.py /
_transaction_models.py). It also does NOT touch the compat paths (PRD.md/arch_spec/mas) or
wire into ready-for-rtl promotion (H6). Mirrors architecture_authority.py conventions: YAML
read when PyYAML is importable, JSON projection always authoritative; py3.9 string annotations.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

GENERATOR_VERSION = "acir-gen-1.0"

# section_kind -> (contracts-relative source stem or glob, schema name). modules is a glob.
_SECTION_SCHEMA = {
    "requirements": "architecture_requirement.schema.json",
    "modules": "architecture_module_contract.schema.json",
    "connections": "architecture_connection_graph.schema.json",
    "obligations": "architecture_obligation.schema.json",
}
_INDEX_SCHEMA = "architecture_contract_ir.schema.json"


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / _INDEX_SCHEMA).is_file():
            return anc
    return Path.cwd()


def _schema(name: str) -> dict:
    sp = _harness_root() / ".claude" / "schemas" / name
    if not sp.is_file():
        raise SystemExit(f"schema not found: {sp}")
    return json.loads(sp.read_text())


def _validate(rec: dict, schema_name: str) -> None:
    import jsonschema
    jsonschema.Draft7Validator(_schema(schema_name)).validate(rec)


def _sha_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _sha_file(path: Path) -> "str | None":
    if not path.is_file():
        return None
    return _sha_bytes(path.read_bytes())


def _load_doc(path: Path) -> dict:
    """Load a YAML or JSON contract doc. Prefers a sibling .json projection when present
    (the validated source of truth, mirroring architecture_authority.py); else parses YAML
    when PyYAML is importable. Fail-closed on an unparseable/empty doc."""
    if path.suffix == ".yaml":
        proj = path.with_suffix(".json")
        if proj.is_file():
            path = proj
    if not path.is_file():
        raise SystemExit(f"ACIR_SOURCE_MISSING: {path}")
    text = path.read_text()
    if path.suffix == ".json":
        try:
            doc = json.loads(text)
        except json.JSONDecodeError as e:
            raise SystemExit(f"ACIR_SOURCE_UNPARSEABLE: {path}: {e}")
    else:
        try:
            import yaml
        except ImportError:
            raise SystemExit(f"ACIR_YAML_UNAVAILABLE: cannot parse {path} (no .json projection and PyYAML absent)")
        doc = yaml.safe_load(text)
    if not isinstance(doc, dict):
        raise SystemExit(f"ACIR_SOURCE_NOT_OBJECT: {path}")
    return doc


def _contracts_dir(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design / "architecture" / "contracts"


def _generated_dir(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design / "architecture" / "generated"


def _rel(root: "str | Path", path: Path) -> str:
    try:
        return str(path.resolve().relative_to(Path(root).resolve())).replace("\\", "/")
    except ValueError:
        return str(path).replace("\\", "/")


# ---------------------------------------------------------------------------
# discovery — find each contract package's canonical source path(s)
# ---------------------------------------------------------------------------
def _discover_sources(cdir: Path) -> "dict[str, list[Path]]":
    """Map section_kind -> [source paths] found under architecture/contracts/. A .yaml and a
    .json projection of the same stem count as one source (prefer .yaml as the declared path;
    _load_doc resolves to the .json projection). modules is a directory glob; the rest are a
    single stem."""
    found: "dict[str, list[Path]]" = {}

    def _pick(stem: str) -> "list[Path]":
        y, j = cdir / f"{stem}.yaml", cdir / f"{stem}.json"
        if y.is_file():
            return [y]
        if j.is_file():
            return [j]
        return []

    for kind in ("requirements", "connections", "obligations"):
        got = _pick(kind)
        if got:
            found[kind] = got

    mod_dir = cdir / "modules"
    if mod_dir.is_dir():
        mods = sorted({p.with_suffix("") for p in mod_dir.glob("*.yaml")}
                      | {p.with_suffix("") for p in mod_dir.glob("*.json")})
        picked = []
        for stem in mods:
            y, j = stem.with_suffix(".yaml"), stem.with_suffix(".json")
            picked.append(y if y.is_file() else j)
        if picked:
            found["modules"] = sorted(picked)
    return found


def _object_ids_for(kind: str, doc: dict) -> "list[str]":
    """The stable ids a loaded contract doc contributes to the ACIR id-space."""
    if kind == "requirements":
        return [r["requirement_id"] for r in doc.get("requirements", []) if r.get("requirement_id")]
    if kind == "modules":
        return [doc["module_id"]] if doc.get("module_id") else []
    if kind == "connections":
        return [c["connection_id"] for c in doc.get("connections", []) if c.get("connection_id")]
    if kind == "obligations":
        return [o["obligation_id"] for o in doc.get("obligations", []) if o.get("obligation_id")]
    return []


def compute_acir_id(section_records: "list[dict]", authority_set_id: "str | None") -> str:
    """Content-addressed id over the sorted (section_kind, source_path, source_digest,
    sorted object_ids) tuples + authority_set_id + generator_version. Deterministic and
    order-independent (plan §4.5)."""
    key = sorted([
        [s["section_kind"], s["source_path"], s.get("source_digest"), sorted(s.get("object_ids", []))]
        for s in section_records
    ], key=lambda x: (x[0], x[1]))
    body = json.dumps({"sections": key, "authority_set_id": authority_set_id,
                       "generator_version": GENERATOR_VERSION}, sort_keys=True, ensure_ascii=False)
    return "acir-" + _sha_bytes(body.encode())[:24]


def _resolve_references(loaded: "dict[str, list[tuple[Path, dict]]]") -> "tuple[list[str], int]":
    """Resolve every cross-reference against the union id-space. Returns (dangling[], total).
    Checked references (plan §8): connection endpoint (module_id, port) -> a real module port;
    module.requirements -> requirement_id; module.obligations -> obligation_id;
    requirement.obligation_refs/traces_to(OBL-) -> obligation_id;
    connection.response_path -> connection_id."""
    module_ids: "set[str]" = set()
    module_ports: "set[str]" = set()   # "M11::port_name"
    requirement_ids: "set[str]" = set()
    connection_ids: "set[str]" = set()
    obligation_ids: "set[str]" = set()

    for _, d in loaded.get("modules", []):
        mid = d.get("module_id")
        if mid:
            module_ids.add(mid)
            for port in d.get("ports", []):
                if port.get("name"):
                    module_ports.add(f"{mid}::{port['name']}")
    for _, d in loaded.get("requirements", []):
        requirement_ids.update(r["requirement_id"] for r in d.get("requirements", []) if r.get("requirement_id"))
    for _, d in loaded.get("connections", []):
        connection_ids.update(c["connection_id"] for c in d.get("connections", []) if c.get("connection_id"))
    for _, d in loaded.get("obligations", []):
        obligation_ids.update(o["obligation_id"] for o in d.get("obligations", []) if o.get("obligation_id"))

    dangling: "list[str]" = []
    total = 0

    def _check(ref_desc: str, target: str, space: "set[str]") -> None:
        nonlocal total
        total += 1
        if target not in space:
            dangling.append(f"ACIR_DANGLING_REF: {ref_desc} -> {target!r} not found")

    for p, d in loaded.get("modules", []):
        mid = d.get("module_id", p.stem)
        for req in d.get("requirements", []):
            _check(f"module {mid}.requirements", req, requirement_ids)
        for obl in d.get("obligations", []):
            _check(f"module {mid}.obligations", obl, obligation_ids)
    for _, d in loaded.get("connections", []):
        for c in d.get("connections", []):
            cid = c.get("connection_id", "?")
            for end in ("source", "sink"):
                ep = c.get(end) or {}
                emid, eport = ep.get("module_id"), ep.get("port")
                if emid is not None and eport is not None:
                    _check(f"connection {cid}.{end}", f"{emid}::{eport}", module_ports)
            if c.get("response_path"):
                _check(f"connection {cid}.response_path", c["response_path"], connection_ids)
            if c.get("requirement"):
                _check(f"connection {cid}.requirement", c["requirement"], requirement_ids)
            if c.get("verification_obligation"):
                _check(f"connection {cid}.verification_obligation", c["verification_obligation"], obligation_ids)
    for _, d in loaded.get("requirements", []):
        for r in d.get("requirements", []):
            rid = r.get("requirement_id", "?")
            for obl in r.get("obligation_refs", []):
                _check(f"requirement {rid}.obligation_refs", obl, obligation_ids)
    for _, d in loaded.get("obligations", []):
        for o in d.get("obligations", []):
            oid = o.get("obligation_id", "?")
            if o.get("source_requirement"):
                _check(f"obligation {oid}.source_requirement", o["source_requirement"], requirement_ids)
    return dangling, total


def build(root: "str | Path", design: str, *, authority_set_id: "str | None" = None,
          validate_sources: bool = True) -> dict:
    """Assemble the ACIR index from the contract packages. Schema-validates each source (when
    validate_sources), resolves every cross-reference fail-closed, computes the acir_id, and
    writes designs/<name>/architecture/generated/architecture_contract_ir.json."""
    cdir = _contracts_dir(root, design)
    if not cdir.is_dir():
        raise SystemExit(f"ACIR_CONTRACTS_DIR_MISSING: {cdir}")
    sources = _discover_sources(cdir)
    if not sources:
        raise SystemExit(f"ACIR_NO_CONTRACTS: nothing under {cdir}")

    loaded: "dict[str, list[tuple[Path, dict]]]" = {}
    section_records: "list[dict]" = []
    for kind, paths in sources.items():
        schema_name = _SECTION_SCHEMA.get(kind)
        for p in paths:
            doc = _load_doc(p)
            if validate_sources and schema_name:
                try:
                    _validate(doc, schema_name)
                except Exception as e:  # jsonschema.ValidationError
                    raise SystemExit(f"ACIR_SOURCE_SCHEMA_INVALID: {_rel(root, p)}: {e}")
            loaded.setdefault(kind, []).append((p, doc))
            section_records.append({
                "section_kind": kind,
                "source_path": _rel(root, p),
                "source_kind": "json" if p.suffix == ".json" else "yaml",
                "source_digest": _sha_file(p),
                "object_ids": sorted(_object_ids_for(kind, doc)),
                "schema_name": schema_name,
            })

    dangling, total = _resolve_references(loaded)
    if dangling:
        raise SystemExit("; ".join(dangling))

    acir_id = compute_acir_id(section_records, authority_set_id)
    index = {
        "schema_version": "1.0",
        "design_name": design,
        "acir_id": acir_id,
        "generator_version": GENERATOR_VERSION,
        "authority_set_id": authority_set_id,
        "sections": sorted(section_records, key=lambda s: (s["section_kind"], s["source_path"])),
        "derived_views": [],
        "cross_reference_summary": {"total_references": total, "resolved": total - len(dangling),
                                    "dangling": dangling},
    }
    _validate(index, _INDEX_SCHEMA)
    gdir = _generated_dir(root, design)
    gdir.mkdir(parents=True, exist_ok=True)
    (gdir / "architecture_contract_ir.json").write_text(json.dumps(index, indent=2, ensure_ascii=False))
    return index


def load_index(root: "str | Path", design: str) -> "dict | None":
    ip = _generated_dir(root, design) / "architecture_contract_ir.json"
    return json.loads(ip.read_text()) if ip.is_file() else None


# ---------------------------------------------------------------------------
# derived views (plan §4.2, §8.2) — every one is generated FROM the index and
# marked derived; none is a canonical authority. Regenerable + drift-detectable.
# ---------------------------------------------------------------------------
_DERIVED_BANNER = "<!-- DERIVED — generated by architecture_contract_ir.py from {acir_id}. DO NOT EDIT. -->"
_DERIVED_BANNER_SV = "// DERIVED — generated by architecture_contract_ir.py from {acir_id}. DO NOT EDIT."


def _load_sections(root: "str | Path", index: dict) -> "dict[str, list[dict]]":
    """Re-load each indexed source doc, grouped by section_kind (in index order)."""
    out: "dict[str, list[dict]]" = {}
    for s in index.get("sections", []):
        p = Path(root) / s["source_path"]
        out.setdefault(s["section_kind"], []).append(_load_doc(p))
    return out


def _render_module_tree(acir_id: str, secs: "dict[str, list[dict]]") -> str:
    lines = [_DERIVED_BANNER.format(acir_id=acir_id), "", "# Module Tree", ""]
    mods = sorted(secs.get("modules", []), key=lambda d: d.get("module_id", ""))
    if not mods:
        lines.append("_(no modules)_")
    for d in mods:
        clk = ", ".join(d.get("clock_domains", []))
        rst = ", ".join(d.get("reset_domains", []))
        lines.append(f"- **{d.get('module_id')}** (`{d.get('rtl_name')}`) — clk[{clk}] rst[{rst}], "
                     f"{len(d.get('ports', []))} ports, {len(d.get('instances', []))} CBB instances")
        for inst in d.get("instances", []):
            lines.append(f"  - `{inst.get('instance')}` ⇐ {inst.get('cbb')}")
    return "\n".join(lines) + "\n"


def _render_port_tables(acir_id: str, secs: "dict[str, list[dict]]") -> str:
    lines = [_DERIVED_BANNER.format(acir_id=acir_id), "", "# Port Tables", ""]
    for d in sorted(secs.get("modules", []), key=lambda d: d.get("module_id", "")):
        lines += [f"## {d.get('module_id')} (`{d.get('rtl_name')}`)", "",
                  "| port | dir | width | semantic | connection |",
                  "|------|-----|-------|----------|------------|"]
        for p in d.get("ports", []):
            lines.append(f"| {p.get('name')} | {p.get('direction')} | {p.get('width')} "
                         f"| {p.get('semantic')} | {p.get('connection_id') or '—'} |")
        lines.append("")
    return "\n".join(lines) + "\n"


def _render_system_graph(acir_id: str, secs: "dict[str, list[dict]]") -> str:
    lines = [_DERIVED_BANNER.format(acir_id=acir_id), "", "# System Connection Graph", ""]
    conns = [c for d in secs.get("connections", []) for c in d.get("connections", [])]
    if not conns:
        lines.append("_(no connections)_")
    else:
        lines += ["| connection | source | sink | dir | width | protocol | coupling | cdc |",
                  "|------------|--------|------|-----|-------|----------|----------|-----|"]
        for c in sorted(conns, key=lambda c: c.get("connection_id", "")):
            src, snk = c.get("source", {}), c.get("sink", {})
            lines.append(
                f"| {c.get('connection_id')} | {src.get('module_id')}.{src.get('port')} "
                f"| {snk.get('module_id')}.{snk.get('port')} | {c.get('direction')} "
                f"| {c.get('width')} | {c.get('protocol') or '—'} | {c.get('coupling') or '—'} "
                f"| {c.get('cdc_pattern') or '—'} |")
    return "\n".join(lines) + "\n"


def _render_interface_skeleton(acir_id: str, mod: dict) -> str:
    """A DERIVED SystemVerilog module port skeleton (not synthesizable RTL — a contract shell
    the RTL stage fills in). Ports come straight from the module contract."""
    lines = [_DERIVED_BANNER_SV.format(acir_id=acir_id),
             f"// module_id: {mod.get('module_id')}", f"module {mod.get('rtl_name')} ("]
    ports = mod.get("ports", [])
    for i, p in enumerate(ports):
        d = {"in": "input", "out": "output", "inout": "inout"}.get(p.get("direction"), "input")
        w = p.get("width")
        wtok = "" if (w in (1, "1")) else f"[{w}-1:0] " if isinstance(w, str) else f"[{int(w) - 1}:0] "
        comma = "," if i < len(ports) - 1 else ""
        lines.append(f"  {d} logic {wtok}{p.get('name')}{comma}  // {p.get('semantic')}")
    lines += [");", "  // DERIVED interface skeleton — body owned by the RTL stage.", "endmodule"]
    return "\n".join(lines) + "\n"


def _render_sva_template(acir_id: str, mod: dict) -> str:
    """A DERIVED SVA obligation template stub — one property placeholder per module obligation
    + a reset sanity stub. The proof is a downstream obligation (never asserted here)."""
    lines = [_DERIVED_BANNER_SV.format(acir_id=acir_id),
             f"// SVA obligation templates for {mod.get('module_id')} (`{mod.get('rtl_name')}`)",
             f"// bind these into {mod.get('rtl_name')}; proofs are downstream obligations.", ""]
    obls = mod.get("obligations", [])
    if not obls:
        lines.append("// (no explicit obligations declared for this module)")
    for obl in obls:
        lines += [f"// obligation {obl}: fill assumptions + property, discharge downstream.",
                  f"// property p_{obl.replace('-', '_')}; /* TODO downstream */ endproperty", ""]
    return "\n".join(lines) + "\n"


def generate_views(root: "str | Path", design: str) -> dict:
    """Render every derived view FROM the current ACIR index and record them under
    derived_views[] (each derived=true, tagged with the acir_id). Rewrites the index with the
    view records. Fail-closed if no index exists."""
    index = load_index(root, design)
    if index is None:
        raise SystemExit("ACIR_INDEX_MISSING: run build first")
    acir_id = index["acir_id"]
    secs = _load_sections(root, index)
    gdir = _generated_dir(root, design)
    gdir.mkdir(parents=True, exist_ok=True)

    view_records: "list[dict]" = []

    def _emit(relpath: str, kind: str, content: str) -> None:
        fp = gdir / relpath
        fp.parent.mkdir(parents=True, exist_ok=True)
        fp.write_text(content)
        view_records.append({"view_path": _rel(root, fp), "kind": kind, "derived": True,
                             "generator": GENERATOR_VERSION, "acir_id": acir_id,
                             "content_digest": _sha_bytes(content.encode())})

    _emit("module_tree.md", "module_tree", _render_module_tree(acir_id, secs))
    _emit("port_tables.md", "port_tables", _render_port_tables(acir_id, secs))
    _emit("system_graph.md", "system_graph", _render_system_graph(acir_id, secs))
    for mod in sorted(secs.get("modules", []), key=lambda d: d.get("module_id", "")):
        rtl = mod.get("rtl_name") or mod.get("module_id")
        _emit(f"interface_skeleton/{rtl}.sv", "interface_skeleton",
              _render_interface_skeleton(acir_id, mod))
        _emit(f"sva_templates/{mod.get('module_id')}.sva", "sva_templates",
              _render_sva_template(acir_id, mod))

    index["derived_views"] = view_records
    _validate(index, _INDEX_SCHEMA)
    (gdir / "architecture_contract_ir.json").write_text(json.dumps(index, indent=2, ensure_ascii=False))
    return {"acir_id": acir_id, "views_written": len(view_records),
            "views": [v["view_path"] for v in view_records]}


def validate_index(root: "str | Path", design: str) -> dict:
    """Re-validate an existing index + its sources + re-resolve references (no write). Also
    checks each recorded source_digest still matches (drift) and each derived view's acir_id
    matches the index (staleness)."""
    index = load_index(root, design)
    if index is None:
        return {"valid": False, "error": "ACIR_INDEX_MISSING"}
    try:
        _validate(index, _INDEX_SCHEMA)
    except Exception as e:
        return {"valid": False, "error": f"ACIR_INDEX_SCHEMA_INVALID: {e}"}
    drifted, loaded = [], {}
    for s in index.get("sections", []):
        p = Path(root) / s["source_path"]
        actual = _sha_file(p)
        if actual is None:
            drifted.append(f"{s['source_path']} (missing)")
            continue
        if s.get("source_digest") and actual != s["source_digest"]:
            drifted.append(f"{s['source_path']} (digest drift)")
        doc = _load_doc(p)
        schema_name = _SECTION_SCHEMA.get(s["section_kind"])
        if schema_name:
            try:
                _validate(doc, schema_name)
            except Exception as e:
                return {"valid": False, "error": f"ACIR_SOURCE_SCHEMA_INVALID: {s['source_path']}: {e}"}
        loaded.setdefault(s["section_kind"], []).append((p, doc))
    dangling, total = _resolve_references(loaded)
    stale_views = [v["view_path"] for v in index.get("derived_views", []) if v.get("acir_id") != index["acir_id"]]
    ok = not drifted and not dangling and not stale_views
    return {"valid": ok, "acir_id": index["acir_id"], "drifted": drifted, "dangling": dangling,
            "stale_views": stale_views, "references_checked": total}


def main() -> int:
    ap = argparse.ArgumentParser(description="Assemble/validate/render the executable ACIR.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build", help="assemble the ACIR index from the contract packages")
    b.add_argument("--authority-set-id", default=None)
    b.add_argument("--no-validate-sources", action="store_true",
                   help="skip per-source schema validation (id-space + refs still checked)")

    sub.add_parser("generate-views", help="render the derived views from the current index")
    sub.add_parser("validate", help="re-validate index + sources + references (no write)")
    sub.add_parser("show", help="print the current index")

    args = ap.parse_args()

    if args.cmd == "build":
        try:
            index = build(args.root, args.design, authority_set_id=args.authority_set_id,
                          validate_sources=not args.no_validate_sources)
        except SystemExit as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        print(json.dumps({"valid": True, "action": "build", "acir_id": index["acir_id"],
                          "sections": len(index["sections"]),
                          "references": index["cross_reference_summary"]["total_references"]}, indent=2))
        return 0

    if args.cmd == "generate-views":
        try:
            info = generate_views(args.root, args.design)
        except SystemExit as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        print(json.dumps({"valid": True, "action": "generate-views", **info}, indent=2))
        return 0

    if args.cmd == "validate":
        r = validate_index(args.root, args.design)
        print(json.dumps(r, indent=2, ensure_ascii=False))
        return 0 if r.get("valid") else 1

    if args.cmd == "show":
        index = load_index(args.root, args.design)
        if index is None:
            print(json.dumps({"valid": False, "error": "ACIR_INDEX_MISSING"}))
            return 1
        print(json.dumps(index, indent=2, ensure_ascii=False))
        return 0

    ap.error("specify build|generate-views|validate|show")


if __name__ == "__main__":
    raise SystemExit(main())
