#!/usr/bin/env bash
# cadence_env.sh - Cadence + ASAP7 environment for cadence_harness.
#
# Source it before EDA calls:
#   source .claude/scripts/cadence_env.sh
#
# Host facts were probed live through ssh Chiplet_Server on 2026-07-07.
# This wrapper deliberately does not hard-code license endpoints. If the site
# environment does not already provide licensing, set BB_CAD_LIC_FILE locally.

# Do not use `set -e` here: this file is normally sourced, and changing the
# caller's error mode is surprising inside long Claude Code sessions.

# ---------------------------------------------------------------------------
# 0. Harness location and deployment mode
# ---------------------------------------------------------------------------
# This file must work in both development mode:
#   /home/s8/Babel/cadence_harness/.claude/scripts/cadence_env.sh
# and deployed mode:
#   /home/s8/Babel/.claude/scripts/cadence_env.sh
_bb_cad_env_source="${BASH_SOURCE[0]:-${0}}"
_bb_cad_env_abs=""
if command -v readlink >/dev/null 2>&1; then
  _bb_cad_env_abs="$(readlink -f "$_bb_cad_env_source" 2>/dev/null || true)"
fi
if [ -z "$_bb_cad_env_abs" ]; then
  _bb_cad_env_dir="$(cd "$(dirname "$_bb_cad_env_source")" >/dev/null 2>&1 && pwd -P)"
  _bb_cad_env_abs="$_bb_cad_env_dir/$(basename "$_bb_cad_env_source")"
fi
_bb_cad_claude_dir="$(cd "$(dirname "$_bb_cad_env_abs")/.." >/dev/null 2>&1 && pwd -P)"
_bb_cad_project_root="$(cd "$_bb_cad_claude_dir/.." >/dev/null 2>&1 && pwd -P)"
export BB_CAD_ENV="$_bb_cad_env_abs"
export BB_CAD_CLAUDE_DIR="$_bb_cad_claude_dir"
export BB_CAD_PROJECT_ROOT="$_bb_cad_project_root"

# ---------------------------------------------------------------------------
# 1. Cadence install root and optional site vendor environment
# ---------------------------------------------------------------------------
export BB_CAD_SERVER_HOST="${BB_CAD_SERVER_HOST:-Chiplet_Server}"
CAD_ROOT="${BB_CAD_ROOT:-/data/eda_tools/z_cadence}"
CAD_VENDOR_ENV="${BB_CAD_VENDOR_ENV:-$CAD_ROOT/env.sh}"

# The site env on Chiplet_Server wires Cadence tools correctly, but it also
# mutates Anthropic/Claude Code variables. Preserve those variables so sourcing
# Cadence does not silently switch the agent runtime/provider.
_bb_cad_preserve_vars=(
  ANTHROPIC_MODEL
  ANTHROPIC_BASE_URL
  ANTHROPIC_SMALL_FAST_MODEL
  ANTHROPIC_DEFAULT_OPUS_MODEL
  ANTHROPIC_DEFAULT_SONNET_MODEL
  ANTHROPIC_DEFAULT_HAIKU_MODEL
  CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC
  CLAUDE_CODE_DISABLE_TELEMETRY
  CLAUDE_CODE_ATTRIBUTION_HEADER
)

_bb_cad_snapshot_var() {
  local name="$1"
  local save="__BB_CAD_SAVE_${name}"
  if [ "${!name+x}" ]; then
    printf -v "$save" '%s' "${!name}"
  else
    printf -v "$save" '%s' "__BB_CAD_UNSET__"
  fi
  export "$save"
}

_bb_cad_restore_var() {
  local name="$1"
  local save="__BB_CAD_SAVE_${name}"
  if [ "${!save+x}" ]; then
    if [ "${!save}" = "__BB_CAD_UNSET__" ]; then
      unset "$name"
    else
      export "$name=${!save}"
    fi
    unset "$save"
  fi
}

if [ "${BB_CAD_SOURCE_VENDOR_ENV:-1}" != "0" ] && [ -f "$CAD_VENDOR_ENV" ]; then
  for _bb_v in "${_bb_cad_preserve_vars[@]}"; do
    _bb_cad_snapshot_var "$_bb_v"
  done
  # shellcheck source=/data/eda_tools/z_cadence/env.sh
  source "$CAD_VENDOR_ENV" >/dev/null 2>&1 || true
  for _bb_v in "${_bb_cad_preserve_vars[@]}"; do
    _bb_cad_restore_var "$_bb_v"
  done
fi

# ---------------------------------------------------------------------------
# 2. Verified per-tool paths on Chiplet_Server
# ---------------------------------------------------------------------------
CAD_GENUS_BIN="$CAD_ROOT/genus/25.12-s067_1/bin"
CAD_INNOVUS_WRAPPER_BIN="$CAD_ROOT/bin"
CAD_XCELIUM_INCA_BIN="$CAD_ROOT/xcelium/grid/avs/install/xcelium/AGILE8/26.03.081/tools.lnx86/inca/bin/64bit"
CAD_XCELIUM_COMPAT_BIN="$CAD_ROOT/xcelium/grid/avs/install/xcelium/AGILE8/26.03.081/tools.lnx86/bin/64bit"
CAD_CONFORMAL_BIN="$CAD_ROOT/conformal/lec.25.20-s200/bin"
CAD_JASPER_BIN="$CAD_ROOT/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin"
CAD_SIGRITY_BIN="$CAD_ROOT/sig25.1.2/SIGRITY20251/tools.lnx86/bin"
CAD_VERISIUM_BIN="$CAD_ROOT/vdebug/grid/avs/install/verisium_debug/AGILE8/26.03.081/tools.lnx86/indago/bin"

# FlexNet license tools (lmstat/lmutil/lmgrd). The vendor env.sh leaves a DEAD vdebug-tree
# `lmstat` on PATH (.../verisium_debug/.../tools.lnx86/bin/lmstat — that path does not exist),
# so every harness license probe that calls bare `lmstat` silently fails. Pin to the
# conformal-tree tools.lnx86/bin, which has a real, working lmstat/lmutil/lmgrd, and prepend it
# FIRST so it shadows the broken vendor entry. (Other install trees carry the same FlexNet
# binaries; this one is chosen because Conformal is always installed on a Cadence box.)
CAD_FLEXNET_BIN="$CAD_ROOT/conformal/lec.25.20-s200/tools.lnx86/bin"

_bb_cad_prepend() {
  local d="$1"
  [ -d "$d" ] || return 0
  case ":$PATH:" in
    *":$d:"*) ;;
    *) PATH="$d:$PATH" ;;
  esac
}

# Wrappers first: Innovus needs /data/eda_tools/z_cadence/bin/innovus because
# the wrapper supplies LD_PRELOAD/LD_LIBRARY_PATH. Direct bundled Quantus fails
# on this host without the wrapper library setup. CAD_FLEXNET_BIN is prepended
# first so `lmstat`/`lmutil`/`lmgrd` resolve to working binaries.
for _bb_d in \
  "$CAD_FLEXNET_BIN" \
  "$CAD_INNOVUS_WRAPPER_BIN" \
  "$CAD_GENUS_BIN" \
  "$CAD_XCELIUM_INCA_BIN" \
  "$CAD_XCELIUM_COMPAT_BIN" \
  "$CAD_CONFORMAL_BIN" \
  "$CAD_JASPER_BIN" \
  "$CAD_SIGRITY_BIN" \
  "$CAD_VERISIUM_BIN"; do
  _bb_cad_prepend "$_bb_d"
done
export PATH

export CAD_ROOT
export CONFORMAL_HOME="${CONFORMAL_HOME:-$CAD_ROOT/conformal/lec.25.20-s200}"
export GENUS_HOME="${GENUS_HOME:-$CAD_ROOT/genus/25.12-s067_1}"
export INNOVUS_HOME="${INNOVUS_HOME:-$CAD_ROOT/innovus/lnx86}"
export JASPER_HOME="${JASPER_HOME:-$CAD_ROOT/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03}"
export XCELIUM_HOME="${XCELIUM_HOME:-$CAD_ROOT/xcelium/grid/avs/install/xcelium/AGILE8/26.03.081}"
export JOULES_HOME="${JOULES_HOME:-$CAD_ROOT/Joules/grid/avs/install/xcelium/AGILE8/26.03.081}"
export JSTUDIO_HOME="${JSTUDIO_HOME:-$CAD_ROOT/Joules/25.13-s066_1}"

# Optional local/private license override. Keep the value out of repository
# notes and command logs; the harness only consumes it if the user provides it.
if [ -n "${BB_CAD_LIC_FILE:-}" ]; then
  export CDS_LIC_FILE="$BB_CAD_LIC_FILE"
  export LM_LICENSE_FILE="${LM_LICENSE_FILE:-$BB_CAD_LIC_FILE}"
fi
export CDS_AUTO_64BIT=ALL

# ---------------------------------------------------------------------------
# 3. ASAP7 PDK
# ---------------------------------------------------------------------------
# Server-local canonical PDK root, probed live on Chiplet_Server 2026-07-08.
# Override these in the shell when testing an alternate PDK checkout.
export ASAP7_ROOT="${ASAP7_ROOT:-$HOME/PDK/asap7}"
export SC7P5T_28="${SC7P5T_28:-$ASAP7_ROOT/asap7sc7p5t_28}"

# ASAP7 r28 layout on this server: tech LEF is in techlef_misc/, cell LEFs are
# directly under LEF/, and QRC ships as typ03 scaled/unscaled files.
export BB_ASAP7_TECH_LEF="${BB_ASAP7_TECH_LEF:-$SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef}"
export BB_ASAP7_CELL_LEF_GLOB="${BB_ASAP7_CELL_LEF_GLOB:-$SC7P5T_28/LEF/*.lef}"
export BB_ASAP7_LIB_ROOT="${BB_ASAP7_LIB_ROOT:-$SC7P5T_28/LIB/NLDM}"
export BB_GENUS_LIB_GLOB="${BB_GENUS_LIB_GLOB:-$BB_ASAP7_LIB_ROOT/*TT*.lib}"
export BB_ASAP7_QRC_TECH_FILE="${BB_ASAP7_QRC_TECH_FILE:-$SC7P5T_28/qrc/qrcTechFile_typ03_scaled4xV06}"
export BB_ASAP7_QRC_SS="${BB_ASAP7_QRC_SS:-$BB_ASAP7_QRC_TECH_FILE}"
export BB_ASAP7_QRC_TT="${BB_ASAP7_QRC_TT:-$BB_ASAP7_QRC_TECH_FILE}"
export BB_ASAP7_QRC_FF="${BB_ASAP7_QRC_FF:-$BB_ASAP7_QRC_TECH_FILE}"
export BB_ASAP7_STREAMOUT_MAP="${BB_ASAP7_STREAMOUT_MAP:-$ASAP7_ROOT/asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap}"
export BB_ASAP7_CORE_SITE="${BB_ASAP7_CORE_SITE:-asap7sc7p5t}"

# ---------------------------------------------------------------------------
# 4. User-native open-source simulation validators
# ---------------------------------------------------------------------------
# Cadence is the primary verification engine in this harness. When a smoke check,
# fallback lint, or compatibility validation uses Icarus Verilog / Verilator, pin
# the tools to the current server user's native install under /home/s8/.local/bin.
export BB_CAD_NATIVE_OSS_BIN="${BB_CAD_NATIVE_OSS_BIN:-$HOME/.local/bin}"
export BB_CAD_REQUIRE_NATIVE_OSS_SIM="${BB_CAD_REQUIRE_NATIVE_OSS_SIM:-1}"
_bb_cad_prepend "$BB_CAD_NATIVE_OSS_BIN"

_bb_cad_pick_native_tool() {
  local var="$1"
  local name="$2"
  local c="${BB_CAD_NATIVE_OSS_BIN}/$name"
  if [ -x "$c" ]; then
    export "$var=$c"
    return 0
  fi
  if [ "${BB_CAD_REQUIRE_NATIVE_OSS_SIM:-1}" != "0" ]; then
    export "$var="
    return 0
  fi
  if command -v "$name" >/dev/null 2>&1; then
    export "$var=$(command -v "$name")"
    return 0
  fi
  export "$var="
}

_bb_cad_pick_native_tool BB_CAD_IVERILOG iverilog
_bb_cad_pick_native_tool BB_CAD_VVP vvp
_bb_cad_pick_native_tool BB_CAD_VERILATOR verilator
_bb_cad_pick_native_tool BB_CAD_VERILATOR_COVERAGE verilator_coverage

[ -n "$BB_CAD_IVERILOG" ] && export BB_IVERILOG="${BB_IVERILOG:-$BB_CAD_IVERILOG}"
[ -n "$BB_CAD_VVP" ] && export BB_VVP="${BB_VVP:-$BB_CAD_VVP}"
[ -n "$BB_CAD_VERILATOR" ] && export BB_VERILATOR="${BB_VERILATOR:-$BB_CAD_VERILATOR}"
[ -n "$BB_CAD_VERILATOR_COVERAGE" ] && export BB_VERILATOR_COVERAGE="${BB_VERILATOR_COVERAGE:-$BB_CAD_VERILATOR_COVERAGE}"

# ---------------------------------------------------------------------------
# 5. Python
# ---------------------------------------------------------------------------
# All harness Python invocations must use Babel project's uv-managed venv.
_bb_cad_pick_python() {
  local c="${BB_CAD_PROJECT_ROOT}/.venv/bin/python"
  if [ -x "$c" ]; then
    _bb_cad_prepend "$(dirname "$c")"
    export BB_CAD_PYTHON="$c"
    return 0
  fi
  echo "[cadence_env] ERROR: required Babel uv venv Python not executable: $c" >&2
  export BB_CAD_PYTHON="$c"
  return 1
}
_bb_cad_pick_python || return 1 2>/dev/null || exit 1
export PYTHONDONTWRITEBYTECODE="${PYTHONDONTWRITEBYTECODE:-1}"
export PYTHONNOUSERSITE="${PYTHONNOUSERSITE:-1}"

export BB_CAD_TIMEOUT_DEFAULT="${BB_CAD_TIMEOUT_DEFAULT:-3600}"

# Non-fatal inventory helper. It intentionally reports only command resolution,
# not license variables.
_bb_cad_probe() {
  local t
  for t in iverilog vvp verilator verilator_coverage; do
    local v=""
    case "$t" in
      iverilog) v="${BB_IVERILOG:-}" ;;
      vvp) v="${BB_VVP:-}" ;;
      verilator) v="${BB_VERILATOR:-}" ;;
      verilator_coverage) v="${BB_VERILATOR_COVERAGE:-}" ;;
    esac
    if [ -n "$v" ]; then
      echo "[cadence_env] NATIVE $t -> $v"
    else
      echo "[cadence_env] --     $t NOT pinned to user-native path"
    fi
  done
  for t in genus xrun innovus lec jg jaspergold joules powersi indago verisium_debug tempus voltus quantus pegasus; do
    if command -v "$t" >/dev/null 2>&1; then
      echo "[cadence_env] OK     $t -> $(command -v "$t")"
    else
      echo "[cadence_env] --     $t NOT on PATH"
    fi
  done
}

# Uncomment for interactive debugging:
# _bb_cad_probe

unset _bb_d _bb_v _bb_cad_env_source _bb_cad_env_abs _bb_cad_env_dir _bb_cad_claude_dir _bb_cad_project_root
