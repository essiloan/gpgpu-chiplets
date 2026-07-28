#!/home/s8/Babel/.venv/bin/python
"""audit_denominator.py — read-only per-point classification of the merged system coverage.
Classifies every line/branch/toggle point into governance classes and computes BOTH raw and
eligible (raw minus ONLY the authorized M15 store_q.data/.check non-synth scaffolding) metrics.

Authorized exclusion (this round, narrow): toggle/line points whose signal is
  u_m15/dram_stack_blackbox store_q[*].data  or  store_q[*].check
ONLY. Nothing else. store_q address bookkeeping (valid/layer/group/row/col/fault_inject),
all FSM/timer/counter/handshake/status, and every other module stay in the denominator.
"""
import re, sys, collections, pathlib, json

RUN = pathlib.Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569")
DATS = {
    "WP-CLK":     RUN/"work/WP-CLK/sim_work/coverage.dat",
    "WP-CTRL":    RUN/"work/WP-CTRL/sim_work/coverage.dat",
    "WP-COMPUTE": RUN/"work/WP-COMPUTE/run/coverage.dat",
    "WP-DRAM":    RUN/"work/WP-DRAM/sim_work/coverage.dat",
    "WP-LINK":    RUN/"work/WP-LINK/sim_work/coverage.dat",
    "WP-SYS":     RUN/"work/WP-SYS/sim_work_e2e/coverage.dat",
}

# The ONLY authorized-excludable signal roots (M15 behavioral storage data content).
# Matched on signal name AND file dram_stack_blackbox.sv.
EXCL_SIGNALS = ("store_q", )          # struct array; we further require .data/.check member
EXCL_MEMBERS = (".data", ".check")    # only these members
EXCL_FILE = "dram_stack_blackbox.sv"

# Control signals that MUST NEVER be excluded (guard — if any of these ever land in the
# excluded set, the audit fails).
PROTECTED_SUBSTR = ("bb_state", "refresh_overdue", "refresh_timer", "refresh_active",
                    "refresh_block", "init_ctr", "cmd_ready", "status", "rvalid", "rtag",
                    "temp_warn", "temp_crit", "ctrl_state", "ue_count", "refresh_debt",
                    "lat_valid", "lat_op", "lat_cnt")

def parse(dat):
    """yield (metric, file, signal, count) for every coverage point."""
    for ln in dat.read_text(errors="replace").splitlines():
        if not ln.startswith("C"): continue
        m = re.match(r"^C\s+'(.*)'\s+(\d+)\s*$", ln)
        if not m: continue
        key, cnt = m.group(1), int(m.group(2))
        metric = ("toggle" if "toggle" in key else
                  "branch" if "branch" in key else
                  "line" if "\x02line" in key or "page\x02v_line" in key or "line" in key else "other")
        f = re.search(r"\x02([^\x01]*\.sv)\x01", key)
        fn = pathlib.Path(f.group(1)).name if f else "?"
        o = re.search(r"o\x02([^\x01]*)", key)
        sig = o.group(1) if o else ""
        yield metric, fn, sig, int(cnt)

def is_authorized_excl(fn, sig):
    if fn != EXCL_FILE: return False
    if not sig.startswith("store_q"): return False
    # only .data / .check members (struct member appears in the signal name)
    return any(mem in sig for mem in EXCL_MEMBERS)

def classify_file(fn):
    if fn == "dram_stack_blackbox.sv": return "M15_behavioral_model"
    if fn == "dram_stack_controller.sv": return "M14_product_control"
    if fn == "dram_subsystem_wrap.sv": return "DRAM_wrap_product"
    if "gpu" in fn.lower() or "gpgpu" in fn.lower(): return "frozen_GPGPU"
    if fn.startswith("tb_"): return "TB_model_only"
    return "synthesizable_project_RTL"

def main():
    # per (metric): raw total, raw covered, excl total, excl covered, protected-violation count
    agg = collections.defaultdict(lambda: {"raw_tot":0,"raw_cov":0,"excl_tot":0,"excl_cov":0})
    by_class = collections.Counter()
    by_class_toggle = collections.Counter()
    protected_in_excl = []
    for wp, dat in DATS.items():
        if not dat.is_file(): continue
        for metric, fn, sig, cnt in parse(dat):
            if metric not in ("line","branch","toggle"): continue
            a = agg[metric]
            a["raw_tot"] += 1
            if cnt > 0: a["raw_cov"] += 1
            cls = classify_file(fn)
            if metric == "toggle":
                by_class_toggle[cls] += 1
            excl = is_authorized_excl(fn, sig)
            if excl:
                a["excl_tot"] += 1
                if cnt > 0: a["excl_cov"] += 1
                # guard: an excluded point must not be a protected control signal
                if any(ps in sig for ps in PROTECTED_SUBSTR):
                    protected_in_excl.append(f"{fn}::{sig}")

    out = {"raw": {}, "eligible": {}, "excluded_points": {}, "toggle_by_class": dict(by_class_toggle),
           "protected_signals_wrongly_excluded": protected_in_excl}
    for metric, a in agg.items():
        raw_pct = 100.0*a["raw_cov"]/a["raw_tot"] if a["raw_tot"] else 0
        eli_tot = a["raw_tot"] - a["excl_tot"]
        eli_cov = a["raw_cov"] - a["excl_cov"]
        eli_pct = 100.0*eli_cov/eli_tot if eli_tot else 0
        out["raw"][metric] = {"cov": a["raw_cov"], "tot": a["raw_tot"], "pct": round(raw_pct,1)}
        out["eligible"][metric] = {"cov": eli_cov, "tot": eli_tot, "pct": round(eli_pct,1)}
        out["excluded_points"][metric] = {"cov": a["excl_cov"], "tot": a["excl_tot"],
                                          "pct_of_raw_denom": round(100.0*a["excl_tot"]/a["raw_tot"],1) if a["raw_tot"] else 0}
    print(json.dumps(out, indent=2))
    (RUN/"coverage"/"denominator_audit.json").write_text(json.dumps(out, indent=2))

if __name__ == "__main__":
    main()
