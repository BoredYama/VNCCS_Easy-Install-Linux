#!/usr/bin/env bash
# ============================================================================
# VNCCS Easy Install — Linux Installer
# Installs VNCCS custom nodes into an existing ComfyUI + conda environment.
# Supports NVIDIA (CUDA) and AMD (ROCm) GPUs.
# ============================================================================

set -euo pipefail

# ─── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;91m'
GREEN='\033[0;92m'
YELLOW='\033[0;93m'
BLUE='\033[0;94m'
CYAN='\033[0;96m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${GREEN}[INFO]${RESET}  $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*"; }
header()  { echo -e "\n${CYAN}═══════════════════════════════════════════════════════════${RESET}"; echo -e "${CYAN}  $*${RESET}"; echo -e "${CYAN}═══════════════════════════════════════════════════════════${RESET}\n"; }

# ─── Banner ──────────────────────────────────────────────────────────────────
echo ""
echo -e "${YELLOW}  ╔═══════════════════════════════════════════╗${RESET}"
echo -e "${YELLOW}  ║                                           ║${RESET}"
echo -e "${YELLOW}  ║   ${GREEN}VNCCS Easy Install — Linux${YELLOW}              ║${RESET}"
echo -e "${YELLOW}  ║   ${BOLD}Visual Novel Character Creation Suite${RESET}${YELLOW}   ║${RESET}"
echo -e "${YELLOW}  ║                                           ║${RESET}"
echo -e "${YELLOW}  ╚═══════════════════════════════════════════╝${RESET}"
echo ""

# ─── Configuration ───────────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${HOME}/.config/vnccs-easy-install"
CONFIG_FILE="${CONFIG_DIR}/config"
CONDA_ENV_NAME="comfy"

# ─── Detect & activate conda ────────────────────────────────────────────────
header "Activating Conda Environment"

CONDA_BASE=""
if command -v conda &>/dev/null; then
    CONDA_BASE="$(conda info --base 2>/dev/null)"
elif [ -d "${HOME}/miniconda3" ]; then
    CONDA_BASE="${HOME}/miniconda3"
elif [ -d "${HOME}/anaconda3" ]; then
    CONDA_BASE="${HOME}/anaconda3"
elif [ -d "${HOME}/mambaforge" ]; then
    CONDA_BASE="${HOME}/mambaforge"
fi

if [ -z "$CONDA_BASE" ]; then
    error "Could not find conda installation."
    error "Please install conda/miniconda first, or activate your env manually."
    exit 1
fi

info "Found conda at: ${BOLD}${CONDA_BASE}${RESET}"

# Source conda.sh so 'conda activate' works in scripts
# shellcheck disable=SC1091
source "${CONDA_BASE}/etc/profile.d/conda.sh"

# Check the env exists
if ! conda env list 2>/dev/null | grep -qw "^${CONDA_ENV_NAME}"; then
    error "Conda environment '${CONDA_ENV_NAME}' not found."
    echo "  Available environments:"
    conda env list 2>/dev/null | grep -v "^#" | sed 's/^/    /'
    exit 1
fi

conda activate "${CONDA_ENV_NAME}"
info "Activated conda env: ${BOLD}${CONDA_ENV_NAME}${RESET}"
info "Python: $(python --version 2>&1) at $(which python)"

# ─── Locate ComfyUI ─────────────────────────────────────────────────────────
header "Locating ComfyUI"

COMFYUI_PATH=""

if [ -n "${1:-}" ]; then
    COMFYUI_PATH="$1"
elif [ -f "$CONFIG_FILE" ]; then
    # shellcheck disable=SC1090
    source "$CONFIG_FILE"
    if [ -n "${COMFYUI_PATH:-}" ]; then
        info "Loaded saved ComfyUI path from config: ${BOLD}${COMFYUI_PATH}${RESET}"
    fi
fi

if [ -n "$COMFYUI_PATH" ]; then
    echo -e "  ComfyUI path: ${BOLD}${COMFYUI_PATH}${RESET}"
    read -rp "  Press Enter to confirm, or type a different path: " user_path
    if [ -n "$user_path" ]; then
        COMFYUI_PATH="$user_path"
    fi
else
    read -rp "  Enter the path to your ComfyUI installation: " COMFYUI_PATH
    if [ -z "$COMFYUI_PATH" ]; then
        error "No path provided. Exiting."
        exit 1
    fi
fi

# Expand ~ if present
COMFYUI_PATH="${COMFYUI_PATH/#\~/$HOME}"

if [ ! -f "${COMFYUI_PATH}/main.py" ]; then
    error "ComfyUI not found at '${COMFYUI_PATH}' (no main.py)."
    exit 1
fi

info "ComfyUI found at: ${BOLD}${COMFYUI_PATH}${RESET}"

CUSTOM_NODES_DIR="${COMFYUI_PATH}/custom_nodes"
mkdir -p "$CUSTOM_NODES_DIR"

# ─── Detect GPU ──────────────────────────────────────────────────────────────
header "Detecting GPU"

GPU_TYPE="cpu"
if command -v nvidia-smi &>/dev/null && nvidia-smi &>/dev/null; then
    GPU_TYPE="nvidia"
    GPU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)
    DRIVER_VER=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null | head -1)
    info "NVIDIA GPU detected: ${BOLD}${GPU_NAME}${RESET} (driver ${DRIVER_VER})"
elif command -v rocminfo &>/dev/null && rocminfo &>/dev/null 2>&1; then
    GPU_TYPE="amd"
    GPU_NAME=$(rocminfo 2>/dev/null | grep -m1 "Marketing Name" | sed 's/.*: *//' || echo "AMD GPU")
    info "AMD ROCm GPU detected: ${BOLD}${GPU_NAME}${RESET}"
else
    warn "No NVIDIA or AMD GPU detected. Installing CPU-only packages."
fi

# ─── Install custom nodes ───────────────────────────────────────────────────
header "Installing VNCCS Custom Nodes"

# Node list: (git_url  folder_name)
declare -a NODES=(
    "https://github.com/Comfy-Org/ComfyUI-Manager|ComfyUI-Manager"
    "https://github.com/AHEKOT/ComfyUI_VNCCS|ComfyUI_VNCCS"
    "https://github.com/AHEKOT/ComfyUI_VNCCS_Utils|ComfyUI_VNCCS_Utils"
    "https://github.com/city96/ComfyUI-GGUF|ComfyUI-GGUF"
    "https://github.com/ltdrdata/ComfyUI-Impact-Pack|ComfyUI-Impact-Pack"
    "https://github.com/ltdrdata/ComfyUI-Impact-Subpack|ComfyUI-Impact-Subpack"
    "https://github.com/numz/ComfyUI-SeedVR2_VideoUpscaler|ComfyUI-SeedVR2_VideoUpscaler"
    "https://github.com/yolain/ComfyUI-Easy-Sam3|ComfyUI-Easy-Sam3"
    "https://github.com/niknah/quick-connections|quick-connections"
)

installed_count=0
skipped_count=0

install_node() {
    local git_url="$1"
    local folder_name="$2"
    local node_dir="${CUSTOM_NODES_DIR}/${folder_name}"

    if [ -d "$node_dir" ] && [ -d "${node_dir}/.git" ]; then
        echo -e "  ${BLUE}[SKIP]${RESET}  ${folder_name} — already installed"
        skipped_count=$((skipped_count + 1))
        return 0
    fi

    echo -e "  ${GREEN}[CLONE]${RESET} ${folder_name}"
    if [ -d "$node_dir" ]; then
        # Directory exists but isn't a git repo — back it up
        mv "$node_dir" "${node_dir}.bak.$(date +%s)"
        warn "Backed up existing non-git directory: ${folder_name}"
    fi

    git clone --depth 1 "$git_url" "$node_dir" 2>&1 | sed 's/^/         /'

    # Install requirements.txt if present and non-empty
    if [ -s "${node_dir}/requirements.txt" ]; then
        echo -e "  ${GREEN}[DEPS]${RESET}  Installing requirements for ${folder_name}"
        pip install -r "${node_dir}/requirements.txt" --no-cache-dir 2>&1 | tail -3 | sed 's/^/         /'
    fi

    # Run install.py if present and non-empty
    if [ -s "${node_dir}/install.py" ]; then
        echo -e "  ${GREEN}[SETUP]${RESET} Running install.py for ${folder_name}"
        python "${node_dir}/install.py" 2>&1 | tail -3 | sed 's/^/         /'
    fi

    installed_count=$((installed_count + 1))
}

for node_entry in "${NODES[@]}"; do
    IFS='|' read -r url folder <<< "$node_entry"
    install_node "$url" "$folder"
done

echo ""
info "Nodes installed: ${BOLD}${installed_count}${RESET}, skipped (already present): ${BOLD}${skipped_count}${RESET}"

# ─── Install extra Python packages ──────────────────────────────────────────
header "Installing Extra Python Packages"

PIP_ARGS="--no-cache-dir --no-warn-script-location"

info "Installing common dependencies..."
pip install $PIP_ARGS \
    chardet==5.2.0 \
    scikit-build-core \
    flet \
    pywebview \
    stringzilla==3.12.6 \
    transformers==4.57.6 \
    descript-audio-codec \
    2>&1 | tail -5

# Install onnx — prefer pre-built wheel, fall back to source build
info "Installing onnx..."
if ! pip install $PIP_ARGS --only-binary onnx onnx 2>&1 | tail -3; then
    warn "Pre-built onnx wheel not available. Attempting source build..."
    warn "This requires cmake and protobuf-compiler. Checking..."
    if ! command -v cmake &>/dev/null || ! command -v protoc &>/dev/null; then
        echo ""
        if command -v apt-get &>/dev/null; then
            echo -e "  Install build deps: ${BOLD}sudo apt-get install cmake protobuf-compiler${RESET}"
        elif command -v dnf &>/dev/null; then
            echo -e "  Install build deps: ${BOLD}sudo dnf install cmake protobuf-compiler${RESET}"
        elif command -v pacman &>/dev/null; then
            echo -e "  Install build deps: ${BOLD}sudo pacman -S cmake protobuf${RESET}"
        fi
        read -rp "  Install build dependencies now? [y/N]: " install_build_deps
        if [[ "$install_build_deps" =~ ^[Yy]$ ]]; then
            if command -v apt-get &>/dev/null; then
                sudo apt-get install -y cmake protobuf-compiler
            elif command -v dnf &>/dev/null; then
                sudo dnf install -y cmake protobuf-compiler
            elif command -v pacman &>/dev/null; then
                sudo pacman -S --noconfirm cmake protobuf
            fi
        fi
    fi
    pip install $PIP_ARGS onnx 2>&1 | tail -5 || warn "onnx installation failed — some VNCCS features may not work."
fi

# GPU-specific packages
if [ "$GPU_TYPE" = "nvidia" ]; then
    info "Installing NVIDIA-specific packages..."
    pip install $PIP_ARGS onnxruntime-gpu 2>&1 | tail -3
    pip install $PIP_ARGS llama-cpp-python 2>&1 | tail -3

    # Triton (Linux native, not triton-windows)
    info "Installing Triton..."
    pip install $PIP_ARGS triton 2>&1 | tail -3

elif [ "$GPU_TYPE" = "amd" ]; then
    info "Installing AMD ROCm-specific packages..."

    # onnxruntime for ROCm
    # Try the ROCm version; fall back to CPU if unavailable
    if pip install $PIP_ARGS onnxruntime-rocm 2>/dev/null; then
        info "onnxruntime-rocm installed successfully."
    else
        warn "onnxruntime-rocm not available, installing CPU onnxruntime instead."
        pip install $PIP_ARGS onnxruntime 2>&1 | tail -3
    fi

    # llama-cpp-python with ROCm/HIP support
    info "Installing llama-cpp-python with ROCm support..."
    CMAKE_ARGS="-DGGML_HIPBLAS=on" pip install $PIP_ARGS llama-cpp-python --no-binary llama-cpp-python 2>&1 | tail -5 || {
        warn "ROCm build of llama-cpp-python failed. Installing CPU version..."
        pip install $PIP_ARGS llama-cpp-python 2>&1 | tail -3
    }

    # Triton for ROCm
    info "Installing Triton for ROCm..."
    pip install $PIP_ARGS triton 2>&1 | tail -3

else
    info "Installing CPU-only packages..."
    pip install $PIP_ARGS onnxruntime 2>&1 | tail -3
    pip install $PIP_ARGS llama-cpp-python 2>&1 | tail -3
fi

# Reinstall pydantic cleanly (matches Windows installer behavior)
info "Reinstalling pydantic cleanly..."
pip uninstall -y pydantic pydantic-core 2>/dev/null || true
pip install $PIP_ARGS pydantic 2>&1 | tail -3

# Install ComfyUI manager requirements if present
if [ -s "${COMFYUI_PATH}/manager_requirements.txt" ]; then
    info "Installing ComfyUI Manager requirements..."
    pip install $PIP_ARGS -r "${COMFYUI_PATH}/manager_requirements.txt" 2>&1 | tail -3
elif [ -s "${CUSTOM_NODES_DIR}/ComfyUI-Manager/requirements.txt" ]; then
    # Already handled above in node install, but ensure it's done
    true
fi

# ─── Install SoX ────────────────────────────────────────────────────────────
header "Checking SoX"

if command -v sox &>/dev/null; then
    info "SoX is already installed: $(sox --version 2>&1 | head -1)"
else
    warn "SoX is not installed. It is needed for audio processing in some VNCCS workflows."
    echo ""
    if command -v apt-get &>/dev/null; then
        echo -e "  Install with: ${BOLD}sudo apt-get install sox libsox-fmt-all${RESET}"
    elif command -v dnf &>/dev/null; then
        echo -e "  Install with: ${BOLD}sudo dnf install sox${RESET}"
    elif command -v pacman &>/dev/null; then
        echo -e "  Install with: ${BOLD}sudo pacman -S sox${RESET}"
    elif command -v zypper &>/dev/null; then
        echo -e "  Install with: ${BOLD}sudo zypper install sox${RESET}"
    else
        echo -e "  Please install SoX using your distribution's package manager."
    fi

    echo ""
    read -rp "  Would you like to try installing SoX now? [y/N]: " install_sox
    if [[ "$install_sox" =~ ^[Yy]$ ]]; then
        if command -v apt-get &>/dev/null; then
            sudo apt-get install -y sox libsox-fmt-all
        elif command -v dnf &>/dev/null; then
            sudo dnf install -y sox
        elif command -v pacman &>/dev/null; then
            sudo pacman -S --noconfirm sox
        elif command -v zypper &>/dev/null; then
            sudo zypper install -y sox
        fi
    fi
fi

# ─── Create disabled nodes directory ────────────────────────────────────────
mkdir -p "${CUSTOM_NODES_DIR}/.disabled"

# ─── Save config ─────────────────────────────────────────────────────────────
header "Saving Configuration"

mkdir -p "$CONFIG_DIR"
cat > "$CONFIG_FILE" <<EOF
# VNCCS Easy Install — Linux config
# Generated on $(date -Iseconds)
COMFYUI_PATH="${COMFYUI_PATH}"
CONDA_ENV_NAME="${CONDA_ENV_NAME}"
CONDA_BASE="${CONDA_BASE}"
GPU_TYPE="${GPU_TYPE}"
EOF

info "Config saved to: ${BOLD}${CONFIG_FILE}${RESET}"

# ─── Done ────────────────────────────────────────────────────────────────────
header "Installation Complete!"

echo -e "  ${GREEN}✓${RESET} VNCCS custom nodes installed into: ${BOLD}${CUSTOM_NODES_DIR}${RESET}"
echo -e "  ${GREEN}✓${RESET} GPU type: ${BOLD}${GPU_TYPE}${RESET}"
echo -e "  ${GREEN}✓${RESET} Config saved to: ${BOLD}${CONFIG_FILE}${RESET}"
echo ""
echo -e "  ${BOLD}Next steps:${RESET}"
echo -e "    1. Run ${CYAN}./start-comfyui.sh${RESET} to launch ComfyUI"
echo -e "    2. Open a VNCCS workflow (e.g., VNCCS_3.0_Step1_CharacterCreator.json)"
echo -e "    3. Use ${CYAN}VNCCS Control Center${RESET} to download required models"
echo ""
echo -e "  ${BOLD}To update later:${RESET} ${CYAN}./update-vnccs.sh${RESET}"
echo ""
