#!/home/s8/Babel/.venv/bin/python
"""run_jg_clean_proxy.py — thin JasperGold launcher with proxy sanitation.

Clears lowercase proxy env vars in this process (subprocess inherits a clean env),
then exec-replaces with jg. This is the documented proxy-sanitation fix from
run-1784175968/env/smoke_jaspergold.json:
  proxy_sanitation: "lowercase_proxy_env_cleared_in_subprocess_only"

Usage: python run_jg_clean_proxy.py <jg_binary> [jg args...]
"""
import os
import sys

# Clear lowercase proxy vars that break JasperGold session server (ERS040/proxy-type-invalid).
# Only lowercase variants cause the failure. Uppercase HTTP_PROXY etc. are harmless but
# we also clear them to match the prior-run fix exactly.
for _k in ("http_proxy", "https_proxy", "all_proxy",
           "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY",
           "ftp_proxy", "FTP_PROXY", "no_proxy", "NO_PROXY"):
    if _k in os.environ:
        del os.environ[_k]

# argv[1] is the full path to jg; rest are its args
if len(sys.argv) < 2:
    sys.exit("run_jg_clean_proxy.py: no jg binary specified")

os.execv(sys.argv[1], sys.argv[1:])
