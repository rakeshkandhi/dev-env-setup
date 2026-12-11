#!/usr/bin/env bash
# ==============================================================================
# setup_agy.sh — Antigravity CLI (agy) status line
# ==============================================================================
# • Symlinks repo agy/statusline.sh → ~/.gemini/antigravity-cli/statusline.sh
# • Points "statusLine" in ~/.gemini/antigravity-cli/settings.json at it, keeping every other
#   setting (needs jq or python3)
#
# Windows is not handled here: copy agy/statusline.ps1 to
# %USERPROFILE%\.gemini\antigravity-cli\ and set the statusLine command by hand (see README).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# ---------------------------------------------------------------------------
# Color helpers
# ---------------------------------------------------------------------------
_info()  { printf '\033[1;34m[INFO]\033[0m  %s\n' "$*"; }
_ok()    { printf '\033[1;32m[ OK ]\033[0m  %s\n' "$*"; }
_warn()  { printf '\033[1;33m[WARN]\033[0m  %s\n' "$*"; }
_err()   { printf '\033[1;31m[ ERR]\033[0m  %s\n' "$*"; }

AGY_DIR="${HOME}/.gemini/antigravity-cli"
STATUSLINE_SRC="${REPO_DIR}/agy/statusline.sh"
STATUSLINE_DST="${AGY_DIR}/statusline.sh"
SETTINGS="${AGY_DIR}/settings.json"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"

safe_symlink() {
    local src="$1"
    local dst="$2"

    if [[ ! -e "${src}" ]]; then
        _err "Source does not exist: ${src}"
        return 1
    fi

    mkdir -p "$(dirname "${dst}")"

    if [[ -L "${dst}" ]]; then
        local current_target
        current_target="$(readlink "${dst}")"
        if [[ "${current_target}" == "${src}" ]]; then
            _ok "Symlink already correct: ${dst} → ${src}"
            return 0
        fi
        _warn "Removing stale symlink: ${dst} → ${current_target}"
        rm "${dst}"
    elif [[ -e "${dst}" ]]; then
        local backup="${dst}.backup.${TIMESTAMP}"
        _warn "Backing up existing ${dst} → ${backup}"
        mv "${dst}" "${backup}"
    fi

    ln -s "${src}" "${dst}"
    _ok "Symlinked ${dst} → ${src}"
}

# Set .statusLine in settings.json, leaving every other key untouched.
set_statusline_setting() {
    local cmd="${STATUSLINE_DST}"

    mkdir -p "${AGY_DIR}"
    [[ -s "${SETTINGS}" ]] || echo '{}' > "${SETTINGS}"

    local current=""
    if command -v jq &>/dev/null; then
        current="$(jq -r '.statusLine.command // ""' "${SETTINGS}")"
    elif command -v python3 &>/dev/null; then
        current="$(python3 -c 'import json,sys; print((json.load(open(sys.argv[1])).get("statusLine") or {}).get("command",""))' "${SETTINGS}")"
    else
        _err "Need jq or python3 to edit ${SETTINGS}"
        return 1
    fi

    if [[ "${current}" == "${cmd}" ]]; then
        _ok "settings.json statusLine already points at ${cmd}"
        return 0
    fi

    cp "${SETTINGS}" "${SETTINGS}.backup.${TIMESTAMP}"
    _info "Backed up ${SETTINGS} → ${SETTINGS}.backup.${TIMESTAMP}"

    local tmp
    tmp="$(mktemp)"
    if command -v jq &>/dev/null; then
        jq --arg c "${cmd}" '.statusLine = {type: "command", command: $c}' "${SETTINGS}" > "${tmp}"
    else
        python3 - "${SETTINGS}" "${cmd}" > "${tmp}" <<'PYEOF'
import json, sys
path, cmd = sys.argv[1], sys.argv[2]
with open(path) as f:
    data = json.load(f)
data["statusLine"] = {"type": "command", "command": cmd}
print(json.dumps(data, indent=2))
PYEOF
    fi
    cat "${tmp}" > "${SETTINGS}"
    rm -f "${tmp}"
    _ok "settings.json statusLine → ${cmd}"
}

main() {
    _info "Setting up Antigravity CLI (agy) status line …"

    if ! command -v jq &>/dev/null; then
        _warn "jq not found — the agy status line needs it (install jq)"
    fi
    if ! command -v agy &>/dev/null; then
        _warn "agy not found on PATH — the status line takes effect once it is installed"
    fi

    chmod +x "${STATUSLINE_SRC}"
    safe_symlink "${STATUSLINE_SRC}" "${STATUSLINE_DST}"
    set_statusline_setting

    _ok "agy status line setup complete — it shows from the next refresh"
}

main "$@"
