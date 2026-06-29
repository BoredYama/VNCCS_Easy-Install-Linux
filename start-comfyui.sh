#!/usr/bin/env bash
# ============================================================================
# VNCCS Easy Install — Start ComfyUI (Linux)
# Activates conda env and launches ComfyUI.
# ============================================================================

set -euo pipefail

# ─── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;91m'
GREEN='\033[0;92m'
YELLOW='\033[0;93m'
CYAN='\033[0;96m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${GREEN}[INFO]${RESET}  $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*"; }

# ─── Load config ─────────────────────────────────────────────────────────────
CONFIG_FILE="${HOME}/.config/vnccs-easy-install/config"

if [ ! -f "$CONFIG_FILE" ]; then
    error "Config file not found at ${CONFIG_FILE}"
    error "Please run ./install-vnccs.sh first."
    exit 1
fi

# shellcheck disable=SC1090
source "$CONFIG_FILE"

COMFYUI_PATH="${COMFYUI_PATH:?'COMFYUI_PATH not set in config'}"
CONDA_ENV_NAME="${CONDA_ENV_NAME:-comfy}"
CONDA_BASE="${CONDA_BASE:-}"
PORT="${1:-8188}"

# ─── Banner ──────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}  ╔═══════════════════════════════════════════╗${RESET}"
echo -e "${GREEN}  ║   VNCCS — Starting ComfyUI                ║${RESET}"
echo -e "${GREEN}  ╚═══════════════════════════════════════════╝${RESET}"
echo ""

# ─── Activate conda ─────────────────────────────────────────────────────────
if [ -z "$CONDA_BASE" ]; then
    if command -v conda &>/dev/null; then
        CONDA_BASE="$(conda info --base 2>/dev/null)"
    elif [ -d "${HOME}/miniconda3" ]; then
        CONDA_BASE="${HOME}/miniconda3"
    elif [ -d "${HOME}/anaconda3" ]; then
        CONDA_BASE="${HOME}/anaconda3"
    fi
fi

if [ -z "$CONDA_BASE" ]; then
    error "Cannot find conda. Please activate your '${CONDA_ENV_NAME}' env manually and run:"
    echo "  cd ${COMFYUI_PATH} && python main.py --listen --port ${PORT}"
    exit 1
fi

# shellcheck disable=SC1091
source "${CONDA_BASE}/etc/profile.d/conda.sh"
conda activate "${CONDA_ENV_NAME}"
info "Activated conda env: ${BOLD}${CONDA_ENV_NAME}${RESET}"

# ─── Check if port is in use ────────────────────────────────────────────────
if ss -tlnp 2>/dev/null | grep -q ":${PORT} " || \
   netstat -tlnp 2>/dev/null | grep -q ":${PORT} "; then
    warn "Port ${PORT} is already in use!"
    echo -e "  ComfyUI may already be running. Check: ${CYAN}http://localhost:${PORT}${RESET}"
    echo ""
    read -rp "  Press Enter to start anyway, or Ctrl+C to cancel: "
fi

# ─── Start ComfyUI ──────────────────────────────────────────────────────────
info "Starting ComfyUI from: ${BOLD}${COMFYUI_PATH}${RESET}"
info "Access at: ${CYAN}http://localhost:${PORT}${RESET}"
echo ""

cd "$COMFYUI_PATH"
python -W ignore::FutureWarning main.py --listen --port "$PORT"
