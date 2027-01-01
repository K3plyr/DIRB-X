#!/data/data/com.termux/files/usr/bin/sh

# ==========================================
# DIRB-X
# Bash Bootstrap Loader (works from bash, zsh or fish)
# ==========================================

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"

# Check Termux
if ! command -v pkg >/dev/null 2>&1; then
    echo "[ERROR] Termux package manager not found. So Sad "
    exit 1
fi

# Locate Bash
BASH_BIN="$(command -v bash 2>/dev/null || true)"

# Install Bash if missing
if [ -z "$BASH_BIN" ]; then
    echo "[INFO] Bash not found... :-( "
    echo "[INFO] Installing Bash... :-D "
    pkg update -y || exit 1
    pkg install bash -y || exit 1
    BASH_BIN="$(command -v bash 2>/dev/null || true)"
fi

# Verify Bash
if [ -z "$BASH_BIN" ] || [ ! -x "$BASH_BIN" ]; then
    echo "[ERROR] Oh no. Unable to locate Bash. :-( "
    exit 1
fi

# Relaunch using Bash (only once)
if [ "${DIRB_BASH_LOADED:-0}" != "1" ]; then
    export DIRB_BASH_LOADED=1
    exec "$BASH_BIN" "$0" "$@"
fi
unset DIRB_BASH_LOADED

# ==========================================
# Bash environment loaded
# ==========================================

set -Eeuo pipefail

info()    { echo -e "\033[36m[INFO]\033[0m $1"; }
success() { echo -e "\033[32m[SUCCESS]\033[0m $1"; }
warning() { echo -e "\033[33m[WARNING]\033[0m $1"; }
error()   { echo -e "\033[31m[ERROR]\033[0m $1"; }

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="$PROJECT_DIR/output"
SYSTEM_WORDLIST_DIR="$PREFIX/share/dirb/wordlists"

trap 'error "Installation failed at line $LINENO. TwT"' ERR

clear || true
echo "=========================================="
echo "           DIRB-X INSTALLER"
echo "=========================================="
echo

success "Yay! Termux environment detected."

info "Updating package information..."
pkg update -y

# command_name:package_name  (the "go" command comes from "golang")
PACKAGES=( "dirb:dirb" "go:golang" "git:git" )

for ENTRY in "${PACKAGES[@]}"; do
    CMD="${ENTRY%%:*}"
    PACKAGE="${ENTRY##*:}"
    if command -v "$CMD" >/dev/null 2>&1; then
        success "$PACKAGE is already installed. NOICE >:-) "
    else
        info "Installing $PACKAGE..."
        pkg install -y "$PACKAGE"
    fi
done

# Gobuster is built with Go. GOBIN puts it in Termux's PATH for every shell.
if command -v gobuster >/dev/null 2>&1; then
    success "gobuster is already installed."
else
    info "Building Gobuster (needs internet, may take a few minutes)..."
    GOBIN="$PREFIX/bin" go install github.com/OJ/gobuster/v3@latest
fi

for CMD in dirb gobuster; do
    if ! command -v "$CMD" >/dev/null 2>&1; then
        error "$CMD installation could not be verified."
        exit 1
    fi
    success "$CMD is ready."
done

# Wordlists shipping with dirb package; repair if missing
if [[ ! -s "$SYSTEM_WORDLIST_DIR/common.txt" ]]; then
    warning "common.txt missing. Reinstalling dirb..."
    pkg reinstall -y dirb
fi

if [[ ! -s "$SYSTEM_WORDLIST_DIR/common.txt" ]]; then
    error "Wordlists not found in $SYSTEM_WORDLIST_DIR"
    exit 1
fi
success "Wordlists found: $SYSTEM_WORDLIST_DIR"

mkdir -p "$OUTPUT_DIR"

{
    printf 'SYSTEM_WORDLIST_DIR=%q\n' "$SYSTEM_WORDLIST_DIR"
    printf 'OUTPUT_DIR=%q\n' "$OUTPUT_DIR"
} > "$PROJECT_DIR/.dirb-termux.conf"
success "Configuration generated."

if [[ -f "$PROJECT_DIR/scan.sh" ]]; then
    chmod +x "$PROJECT_DIR/scan.sh"
fi

echo
echo "=========================================="
echo "        INSTALLATION COMPLETED"
echo "=========================================="
echo "Next Run: ./scan.sh"
