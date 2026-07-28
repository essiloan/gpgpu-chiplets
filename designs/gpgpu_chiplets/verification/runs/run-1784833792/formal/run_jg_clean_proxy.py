#!/home/s8/Babel/.venv/bin/python
"""run_jg_clean_proxy.py -- exec jg with lower/upper-case http/https/all/ftp proxy vars
stripped from the subprocess environment ONLY (never the parent shell), to avoid
FLEXnet -5 "proxy type is invalid" (ref: jaspergold_proxy_sanitation.md).
Passes all argv through to the binary."""
import os, sys
for _k in ("http_proxy","https_proxy","all_proxy","HTTP_PROXY","HTTPS_PROXY","ALL_PROXY",
           "ftp_proxy","FTP_PROXY","no_proxy","NO_PROXY"):
    os.environ.pop(_k, None)
if len(sys.argv) < 2:
    sys.exit("run_jg_clean_proxy.py: no binary specified")
os.execv(sys.argv[1], sys.argv[1:])
