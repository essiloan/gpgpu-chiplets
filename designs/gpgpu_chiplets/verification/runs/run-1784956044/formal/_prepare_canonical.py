#!/usr/bin/env python3
# Prepare run-1784956044 formal partitions bound to RTL-C-0031@d-463c2bdeef690e42ff2d7719.
# Re-canonicalize DUT bytes from candidate src/, rewrite tcl paths, repair LAUNCH_GATE SVA.
import json, os, shutil, hashlib, re, sys
ROOT = "/home/s8/Babel"
RUN = f"{ROOT}/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal"
PRIOR = f"{ROOT}/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal"
CAND_SRC = f"{ROOT}/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src"
# Map: partition -> list of (candidate_rel_path, dest_subdir)
# dest_subdir 'normalized' means RTL DUT bytes; 'src' means SVA/harness bytes (already copied)
PART_DUT = {
    "FIREWALL":       [("rtl/io/axi_mem_fabric_2m1s.sv",         "normalized")],
    "M11_FAIL_CLOSED":[("rtl/io/hipi_endpoint.sv",               "normalized")],
    "M13HIPI":        [("rtl/ctrl/hipi_ctrl_cdc_bridge.sv",      "normalized")],
    "WCMR1":          [("rtl/dram/dram_stack_controller.sv",     "normalized")],
    "WCOMPLETION":    [("rtl/dram/dram_stack_controller.sv",     "normalized")],
    "LAUNCH_GATE":    [("rtl/ctrl/gpgpu_subsystem_wrapper.sv",   "normalized")],
    "FIRST_FAULT":    [],  # uses its own src/wp_first_fault_fpv_top.sv (no DUT normalize)
}
def sha256(p):
    h=hashlib.sha256()
    with open(p,'rb') as f: h.update(f.read())
    return h.hexdigest()
manifest = json.load(open(f"{ROOT}/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/manifest.json"))
sha_by_rel = {f['path']: f['sha256'] for f in manifest['files']}
byte_log = []
for part, files in PART_DUT.items():
    pdir = f"{RUN}/{part}"
    os.makedirs(f"{pdir}/normalized", exist_ok=True)
    os.makedirs(f"{pdir}/logs", exist_ok=True)
    os.makedirs(f"{pdir}/src", exist_ok=True)
    for rel, sub in files:
        src = f"{CAND_SRC}/{rel}"
        dst = f"{pdir}/{sub}/{os.path.basename(rel)}"
        # Verify sha matches manifest BEFORE copy
        cand_rel = f"src/{rel}"
        expected = sha_by_rel.get(cand_rel)
        actual = sha256(src)
        if expected is None:
            print(f"WARN: {cand_rel} not in manifest", file=sys.stderr)
        elif expected != actual:
            print(f"FATAL: sha mismatch {cand_rel}: manifest={expected[:16]} actual={actual[:16]}", file=sys.stderr)
            sys.exit(2)
        shutil.copyfile(src, dst)
        byte_log.append({"partition": part, "file": rel, "dest": dst, "sha256": actual, "matches_manifest": (expected==actual)})
# Rewrite tcls: change run-1784907886 -> run-1784956044 in all fpv.tcl/fpv_cex.tcl/fpv_hardtie.tcl
for part in PART_DUT:
    for tcl in ["fpv.tcl","fpv_cex.tcl","fpv_hardtie.tcl"]:
        tp = f"{RUN}/{part}/{tcl}"
        if not os.path.exists(tp): continue
        with open(tp) as f: txt = f.read()
        new = txt.replace("run-1784907886","run-1784956044")
        with open(tp,'w') as f: f.write(new)
# Write byte-binding manifest
with open(f"{RUN}/_canonical_bytes.json","w") as f:
    json.dump({"rtl_candidate_id":"RTL-C-0031","candidate_digest":"d-463c2bdeef690e42ff2d7719","run_tag":"run-1784956044","files":byte_log}, f, indent=2)
print(f"OK: {len(byte_log)} DUT bytes re-canonicalized; tcls rewritten")
