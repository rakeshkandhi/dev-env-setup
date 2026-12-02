#!/usr/bin/env bash
# ==============================================================================
# install_fonts.sh — Install OpenMono and OpenMono Nerd
# ==============================================================================
# Downloads OpenMono (editors) and OpenMono Nerd (terminals, with icons) from
# the anomalyco/openmono releases (https://openmono.com) and installs the .ttf
# files to the platform-appropriate font directory.
#   macOS : ~/Library/Fonts/
#   Linux : ~/.local/share/fonts/
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---------------------------------------------------------------------------
# Color helpers
# ---------------------------------------------------------------------------
_info()  { printf '\033[1;34m[INFO]\033[0m  %s\n' "$*"; }
_ok()    { printf '\033[1;32m[ OK ]\033[0m  %s\n' "$*"; }
_warn()  { printf '\033[1;33m[WARN]\033[0m  %s\n' "$*"; }
_err()   { printf '\033[1;31m[ ERR]\033[0m  %s\n' "$*"; }

# ---------------------------------------------------------------------------
# Source OS detection if needed
# ---------------------------------------------------------------------------
if [[ -z "${OS_TYPE:-}" ]]; then
    # shellcheck disable=SC1091
    source "${SCRIPT_DIR}/detect_os.sh"
fi

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
OPENMONO_VERSION="1.001"
RELEASE_URL="https://github.com/anomalyco/openmono/releases/download/v${OPENMONO_VERSION}"
# Release zips to install; each has its fonts under <zip>-<version>/ttf/.
FONT_PACKAGES=(OpenMono OpenMonoNerd)

# Platform-specific font directory
case "${OS_TYPE}" in
    macos) FONT_DIR="${HOME}/Library/Fonts" ;;
    linux) FONT_DIR="${HOME}/.local/share/fonts" ;;
    *)     _err "Unsupported OS: ${OS_TYPE}"; exit 1 ;;
esac

# ---------------------------------------------------------------------------
# Check if a package is already installed (its Regular face is present)
# ---------------------------------------------------------------------------
is_font_installed() {
    [[ -f "${FONT_DIR}/$1-Regular.ttf" ]]
}

# ---------------------------------------------------------------------------
# Download one release zip and copy its .ttf files into FONT_DIR
# ---------------------------------------------------------------------------
install_package() {
    local package="$1" tmp_dir="$2"
    local zip="${tmp_dir}/${package}.zip"

    _info "Downloading ${package} ${OPENMONO_VERSION} …"
    curl -fsSL -o "${zip}" "${RELEASE_URL}/${package}-${OPENMONO_VERSION}.zip"
    unzip -qo "${zip}" -d "${tmp_dir}/${package}"

    local font_count=0
    while IFS= read -r -d '' font_file; do
        cp "${font_file}" "${FONT_DIR}/"
        font_count=$((font_count + 1))
    done < <(find "${tmp_dir}/${package}" -type f -path '*/ttf/*.ttf' -print0)

    _ok "Installed ${font_count} ${package} font files to ${FONT_DIR}"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    _info "Checking for OpenMono fonts …"

    local missing=()
    local package
    for package in "${FONT_PACKAGES[@]}"; do
        if is_font_installed "${package}"; then
            _ok "${package} already installed in ${FONT_DIR}"
        else
            missing+=("${package}")
        fi
    done
    [[ ${#missing[@]} -eq 0 ]] && return 0

    mkdir -p "${FONT_DIR}"

    local tmp_dir
    tmp_dir="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap "rm -rf '${tmp_dir}'" EXIT

    for package in "${missing[@]}"; do
        install_package "${package}" "${tmp_dir}"
    done

    # Rebuild font cache on Linux
    if [[ "${OS_TYPE}" == "linux" ]]; then
        _info "Rebuilding font cache …"
        if command -v fc-cache &>/dev/null; then
            fc-cache -fv "${FONT_DIR}" >/dev/null 2>&1
            _ok "Font cache rebuilt"
        else
            _warn "fc-cache not found — install fontconfig to rebuild the font cache"
        fi
    fi

    _ok "OpenMono installation complete"
}

main "$@"
