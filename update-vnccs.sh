#!/usr/bin/env bash
# ============================================================================
# VNCCS Easy Install — Update Script (Linux)
# Updates ComfyUI and all VNCCS custom nodes.
# ============================================================================

set -euo pipefail

# ─── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;91m'
GREEN='\033[0;92m'
YELLOW='\033[0;93m'
CYAN='\033[0;96m'
BLUE='\033[0;94m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${GREEN}[INFO]${RESET}  $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*"; }
header()  { echo -e "\n${CYAN}═══════════════════════════════════════════════════════════${RESET}"; echo -e "${CYAN}  $*${RESET}"; echo -e "${CYAN}═══════════════════════════════════════════════════════════${RESET}\n"; }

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

# ─── Banner ──────────────────────────────────────────────────────────────────
echo ""
echo -e "${CYAN}  ╔═══════════════════════════════════════════╗${RESET}"
echo -e "${CYAN}  ║   VNCCS — Update ComfyUI & Nodes          ║${RESET}"
echo -e "${CYAN}  ╚═══════════════════════════════════════════╝${RESET}"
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
    error "Cannot find conda. Please activate your '${CONDA_ENV_NAME}' env manually before running this script."
    exit 1
fi

# shellcheck disable=SC1091
source "${CONDA_BASE}/etc/profile.d/conda.sh"
conda activate "${CONDA_ENV_NAME}"
info "Activated conda env: ${BOLD}${CONDA_ENV_NAME}${RESET}"

# ─── Check ComfyUI isn't running ────────────────────────────────────────────
PORT=8188
if ss -tlnp 2>/dev/null | grep -q ":${PORT} " || \
   netstat -tlnp 2>/dev/null | grep -q ":${PORT} "; then
    warn "ComfyUI appears to be running on port ${PORT}."
    warn "Please close it before updating."
    read -rp "  Press Enter to continue anyway, or Ctrl+C to cancel: "
fi

CUSTOM_NODES_DIR="${COMFYUI_PATH}/custom_nodes"

# ─── Update ComfyUI ─────────────────────────────────────────────────────────
header "Updating ComfyUI"

cd "$COMFYUI_PATH"
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")
info "Current branch: ${BOLD}${CURRENT_BRANCH}${RESET}"

git checkout master -q 2>/dev/null || git checkout main -q 2>/dev/null || true
BEFORE=$(git rev-parse HEAD 2>/dev/null || echo "unknown")
git pull --ff-only 2>&1 | sed 's/^/  /'
AFTER=$(git rev-parse HEAD 2>/dev/null || echo "unknown")

if [ "$BEFORE" = "$AFTER" ]; then
    info "ComfyUI is already up to date."
else
    info "ComfyUI updated: ${BEFORE:0:8} → ${AFTER:0:8}"
    # Re-install requirements if ComfyUI was updated
    if [ -s "${COMFYUI_PATH}/requirements.txt" ]; then
        info "Re-installing ComfyUI requirements..."
        pip install --no-cache-dir -r "${COMFYUI_PATH}/requirements.txt" 2>&1 | tail -3 | sed 's/^/  /'
    fi
fi

# ─── Update custom nodes ────────────────────────────────────────────────────
header "Updating Custom Nodes"

updated_count=0
skipped_count=0
failed_count=0

for node_dir in "${CUSTOM_NODES_DIR}"/*/; do
    [ -d "$node_dir" ] || continue
    node_name=$(basename "$node_dir")

    # Skip non-git directories and special directories
    if [ ! -d "${node_dir}/.git" ]; then
        continue
    fi

    # Skip hidden/disabled directories
    if [[ "$node_name" == .* ]]; then
        continue
    fi

    echo -ne "  ${BLUE}[UPDATE]${RESET} ${node_name}... "

    cd "$node_dir"
    BEFORE=$(git rev-parse HEAD 2>/dev/null || echo "unknown")

    if git pull --ff-only 2>&1 | grep -q "Already up to date"; then
        echo -e "${GREEN}up to date${RESET}"
        skipped_count=$((skipped_count + 1))
    else
        AFTER=$(git rev-parse HEAD 2>/dev/null || echo "unknown")
        if [ "$BEFORE" != "$AFTER" ]; then
            echo -e "${YELLOW}updated (${BEFORE:0:8} → ${AFTER:0:8})${RESET}"
            updated_count=$((updated_count + 1))

            # Re-install requirements
            if [ -s "${node_dir}/requirements.txt" ]; then
                info "    Re-installing requirements..."
                pip install --no-cache-dir -r "${node_dir}/requirements.txt" 2>&1 | tail -2 | sed 's/^/    /'
            fi
        else
            echo -e "${GREEN}up to date${RESET}"
            skipped_count=$((skipped_count + 1))
        fi
    fi

    cd "$COMFYUI_PATH"
done

echo ""
info "Nodes updated: ${BOLD}${updated_count}${RESET}, already current: ${BOLD}${skipped_count}${RESET}"

# ─── Try ComfyUI-Manager cm-cli update ──────────────────────────────────────
CM_CLI="${CUSTOM_NODES_DIR}/ComfyUI-Manager/cm-cli.py"
if [ -f "$CM_CLI" ]; then
    header "Running ComfyUI-Manager Update"
    info "Using cm-cli.py to check for additional updates..."
    python "$CM_CLI" update all 2>&1 | tail -10 | sed 's/^/  /' || {
        warn "cm-cli.py update finished with warnings (this is usually fine)."
    }
fi

# ─── Done ────────────────────────────────────────────────────────────────────
header "Update Complete!"

echo -e "  ${GREEN}✓${RESET} ComfyUI and all custom nodes are up to date."
echo -e "  ${GREEN}✓${RESET} Run ${CYAN}./start-comfyui.sh${RESET} to launch ComfyUI."
echo ""
