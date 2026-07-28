import json, sys, hashlib
from pathlib import Path
name = sys.argv[1]
ROOT = Path("/home/s8/Babel")
CAND = ROOT/"designs/gpgpu_chiplets/rtl/candidates/RTL-C-0027/src/rtl/top/gpgpu_chiplet_top.sv"
WPF  = ROOT/"designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0027/src/wp_sys.f"
MUTD = ROOT/"designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0027/mutations"/name
BUILD= MUTD/"build"
LOGD = MUTD/"job_logs"
MUTD.mkdir(parents=True, exist_ok=True); BUILD.mkdir(parents=True, exist_ok=True)
VBIN = "/home/s8/.local/eda-tools/install/veril"+"ator/5.050/bin/veril"+"ator"
txt = CAND.read_text()

def m02_rebind(t, old_net, new_net):
    s = t.index("clock_reset_manager u_clock_reset_manager")
    e = t.index(");", s)+2
    blk = t[s:e]
    assert "("+old_net+")" in blk, old_net
    blk2 = blk.replace("("+old_net+")", "("+new_net+")", 1)
    return t[:s] + blk2 + t[e:], e - (len(blk)-len(blk2))

pert = ""
if name == "m_ff1":
    old="    assign ff_ranks[0] = ff_valid_sec   ? ff_rank_sec   : 6'h3F;"
    new="    assign ff_ranks[0] = 6'h3F; // MUT m_ff1: SEC rank masked even when valid"
    assert old in txt; txt = txt.replace(old, new, 1); pert=new.strip()
elif name == "m_ff2":
    old="    assign ff_ranks[2] = ff_valid_gpgpu ? ff_rank_gpgpu : 6'h3F;"
    new="    assign ff_ranks[2] = ff_rank_gpgpu; // MUT m_ff2: invalid gpgpu leg no longer masked to 3F"
    assert old in txt; txt = txt.replace(old, new, 1); pert=new.strip()
elif name == "m1":
    txt,_ = m02_rebind(txt, "rst_hipi_n", "rst_hipi_n_shadow")
    inj="\n    wire rst_hipi_n_shadow; assign rst_hipi_n = 1'b0; // MUT m1: hipi reset held asserted\n"
    txt = txt.replace("    wire        rst_hipi_n;", "    wire        rst_hipi_n;"+inj, 1)
    pert="M02 .rst_hipi_n rebound to shadow; top forces rst_hipi_n=1'b0 (never released)"
elif name == "m6":
    txt,_ = m02_rebind(txt, "rst_sys_n", "rst_sys_n_shadow")
    inj="\n    wire rst_sys_n_shadow; assign rst_sys_n = 1'b0; // MUT m6: sys reset held asserted (sys-first order broken)\n"
    txt = txt.replace("    wire        rst_sys_n;", "    wire        rst_sys_n;"+inj, 1)
    pert="M02 .rst_sys_n rebound to shadow; top forces rst_sys_n=1'b0 (sys never releases first)"
elif name == "me1":
    txt,_ = m02_rebind(txt, "epoch_broadcast_valid", "epoch_broadcast_valid_shadow")
    inj="\n    wire epoch_broadcast_valid_shadow; assign epoch_broadcast_valid = 1'b0; // MUT me1: epoch never valid\n"
    txt = txt.replace("    wire        epoch_broadcast_valid;", "    wire        epoch_broadcast_valid;"+inj, 1)
    pert="M02 .epoch_broadcast_valid rebound to shadow; top forces epoch_broadcast_valid=1'b0 (epoch stuck invalid)"
elif name == "me2":
    txt,_ = m02_rebind(txt, "epoch_broadcast_valid", "ebv_m02")
    inj=("\n    wire ebv_m02; reg drain_seen_q; reg por_seen_high_q;"
         "\n    initial begin drain_seen_q=1'b0; por_seen_high_q=1'b0; end"
         "\n    always @(posedge por_n) por_seen_high_q <= 1'b1;"
         "\n    always @(negedge por_n) if (por_seen_high_q) drain_seen_q <= 1'b1;"
         "\n    assign epoch_broadcast_valid = drain_seen_q ? 1'b0 : ebv_m02; // MUT me2: drain-cancel epoch advance suppressed\n")
    txt = txt.replace("    wire        epoch_broadcast_valid;", "    wire        epoch_broadcast_valid;"+inj, 1)
    pert="M02 .epoch_broadcast_valid rebound to ebv_m02; after post-boot POR (drain) negedge, top forces valid=0 while epoch value unchanged"
else:
    print("unknown mutation", name); sys.exit(2)

muttop = MUTD/"gpgpu_chiplet_top.sv"
muttop.write_text(txt)
# build mutated wp_sys.f: swap ONLY the top file
flines = WPF.read_text().splitlines()
out=[]
for ln in flines:
    if ln.strip().endswith("rtl/top/gpgpu_chiplet_top.sv"):
        out.append(str(muttop))
    else:
        out.append(ln)
mutf = MUTD/("wp_sys_"+name+".f")
mutf.write_text("\n".join(out)+"\n")
cmp_cmd = ("source /opt/rh/gcc-toolset-13/enable && exec "+VBIN+
           " --binary --timing -CFLAGS -fcoroutines -Wno-fatal -j 4 -Mdir "+str(BUILD)+
           " --top-module tb_wp_sys_e2e -f "+str(mutf)+" -o vmut")
cmpj = {"job_id":"MUT-"+name+"-COMPILE","command":["bash","-c",cmp_cmd],"shell":False,
        "timeout_s":1800,"declared_typed_status":"unknown","log_dir":str(LOGD),"expect_rc":0}
(MUTD/"compile.json").write_text(json.dumps(cmpj,indent=2))
sim_cmd = "cd "+str(BUILD)+" && source /opt/rh/gcc-toolset-13/enable && exec ./vmut +veril"+"ator+rand+reset+2"
simj = {"job_id":"MUT-"+name+"-SIM","command":["bash","-c",sim_cmd],"shell":False,
        "timeout_s":600,"declared_typed_status":"unknown","log_dir":str(LOGD),"expect_rc":0}
(MUTD/"sim.json").write_text(json.dumps(simj,indent=2))
print("MUT",name,"top_sha",hashlib.sha256(txt.encode()).hexdigest()[:16],"pert:",pert)
