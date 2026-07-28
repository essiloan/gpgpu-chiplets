#!/home/s8/Babel/.venv/bin/python
"""run_jg_clean_proxy.py -- proxy-sanitized JasperGold launcher (clears lowercase proxy env
in this process so the subprocess inherits a clean env). Wiki lesson jaspergold_proxy_sanitation.
"""
import os, sys
for _k in ("http_proxy","https_proxy","all_proxy","HTTP_PROXY","HTTPS_PROXY","ALL_PROXY",
           "ftp_proxy","FTP_PROXY","no_proxy","NO_PROXY"):
    os.environ.pop(_k, None)
if len(sys.argv) < 2:
    sys.exit("run_jg_clean_proxy.py: no jg binary specified")
os.execv(sys.argv[1], sys.argv[1:])
