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
error()   { echo -e "\033[31m[OOPS!]\033[0m $1"; }

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$PROJECT_DIR/.dirb-termux.conf"

ENGINE=""
TARGET=""
WORDLIST=""
EXTENSIONS=""
TIMING=0
THREADS=10
OUTPUT_FILE=""
SAVE_OUTPUT=false
SCAN_ARGS=()
TEMP_LIST=""

load_config() {
    if [[ -f "$CONFIG_FILE" ]]; then
        source "$CONFIG_FILE"
    else
        warning "Configuration not found. Run ./setup.sh first."
        exit 1
    fi
}

show_banner() {
    clear || true
    echo "                  DIRB-X"
    echo "=========================================="
    echo " Directory Enumeration Tool (Termux only)"
    echo " Only scan sites you own or may test."
    echo "=========================================="
}

# ========== A. ENGINE ==========
select_engine() {
    local choice
    echo
    echo "         A. ENGINE SELECTION"
    echo "=========================================="
    echo "1. DIRB      (slow, but deeper: scans inside found folders)"
    echo "2. Gobuster  (quick, top level only)"
    echo "0. Cancel"
    read -r -p "Choose engine: " choice
    case "$choice" in
        1) ENGINE="dirb" ;;
        2) ENGINE="gobuster" ;;
        0) exit 0 ;;
        *) error "Invalid selection."; return 1 ;;
    esac
    if ! command -v "$ENGINE" >/dev/null 2>&1; then
        error "$ENGINE is not installed. Run ./setup.sh"
        exit 1
    fi
    success "Engine: $ENGINE"
}

# ========== B. TARGET ==========
validate_target() {
    local candidate authority host port
    local url_regex='^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~:/?#%+@!$&()*+,;=-]*)?$'

    echo
    echo "           B. TARGET INPUT"
    echo "=========================================="
    echo "Example: example.com or http://127.0.0.1:8080  (q = quit)"

    while true; do
        read -r -p "Domain or URL: " candidate
        [[ "$candidate" == "q" ]] && exit 0

        # Add https:// if the user typed only a domain
        [[ "$candidate" == *"://"* ]] || candidate="https://$candidate"

        if [[ ! "$candidate" =~ $url_regex ]]; then
            error "Invalid URL."
            continue
        fi

        authority="${candidate#*://}"
        authority="${authority%%/*}"
        host="${authority%%:*}"

        # Needs a dot (or localhost), no empty or dash-edged labels
        if [[ "$host" != "localhost" ]] &&
           [[ ! "$host" =~ ^([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$ ]]; then
            error "Invalid hostname."
            continue
        fi

        if [[ "$authority" == *:* ]]; then
            port="${authority##*:}"
            if (( 10#$port < 1 || 10#$port > 65535 )); then
                error "Invalid port."
                continue
            fi
        fi

        TARGET="$candidate"
        success "Target: $TARGET"
        return 0
    done
}

# ========== C. WORDLIST ==========
select_wordlist() {
    local candidate name choice index custom_path
    local -a labels=() paths=()

    echo
    echo "         C. WORDLIST SELECTION"
    echo "=========================================="

    for candidate in "$SYSTEM_WORDLIST_DIR"/*.txt "$SYSTEM_WORDLIST_DIR"/*/*.txt; do
        [[ -s "$candidate" ]] || continue
        name="${candidate#"$SYSTEM_WORDLIST_DIR"/}"
        labels+=("${name%.txt}")
        paths+=("$candidate")
    done

    for ((index=0; index<${#labels[@]}; index++)); do
        printf '%2d) %-22s' "$((index+1))" "${labels[$index]}"
        if (( index % 2 == 1 )); then echo; fi
    done
    echo
    echo "$(( ${#labels[@]} + 1 ))) Custom wordlist"
    echo " 0) Cancel"

    read -r -p "Choose wordlist [Enter = common]: " choice

    if [[ -z "$choice" ]]; then
        WORDLIST="$SYSTEM_WORDLIST_DIR/common.txt"
    elif [[ "$choice" == "0" ]]; then
        exit 0
    elif [[ ! "$choice" =~ ^[0-9]{1,3}$ ]]; then
        error "Invalid selection."; return 1
    elif (( 10#$choice >= 1 && 10#$choice <= ${#paths[@]} )); then
        WORDLIST="${paths[$((10#$choice-1))]}"
    elif (( 10#$choice == ${#paths[@]} + 1 )); then
        read -r -p "Enter wordlist path: " custom_path
        custom_path="${custom_path/#\~/$HOME}"
        WORDLIST="$custom_path"
    else
        error "Invalid selection."; return 1
    fi

    if [[ ! -f "$WORDLIST" || ! -s "$WORDLIST" ]]; then
        error "Invalid or empty wordlist."; return 1
    fi
    success "Wordlist: $WORDLIST"
}

# ========== D. EXTENSIONS ==========
select_extensions() {
    local choice item ext
    local -a available=( .php .html .htm .txt .bak .zip .old .conf .json .xml .js .asp )
    local -a selected=() choices=()

    echo
    echo "         D. EXTENSION SELECTION"
    echo "=========================================="
    for ((item=0; item<${#available[@]}; item++)); do
        printf '%2d) %-10s' "$((item+1))" "${available[$item]}"
        if (( item % 3 == 2 )); then echo; fi
    done
    echo "13) Select ALL"
    echo "14) Custom extensions"
    echo " 0) None"
    read -r -p "Pick one or more (e.g. 1 or 1,3): " choice
    choice="${choice//[[:space:]]/}"

    case "$choice" in
        0) EXTENSIONS=""; info "Extensions disabled."; return 0 ;;
        13) selected=("${available[@]}") ;;
        14)
            read -r -p "Custom (e.g. .php,.bak): " choice
            IFS=',' read -r -a choices <<< "${choice//[[:space:]]/}"
            for ext in "${choices[@]}"; do
                if [[ ! "$ext" =~ ^\.[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]]; then
                    error "Invalid extension: $ext"; return 1
                fi
                [[ " ${selected[*]} " == *" $ext "* ]] || selected+=("$ext")
            done
            ;;
        *)
            IFS=',' read -r -a choices <<< "$choice"
            for item in "${choices[@]}"; do
                if [[ ! "$item" =~ ^[0-9]{1,2}$ ]] ||
                   (( 10#$item < 1 || 10#$item > ${#available[@]} )); then
                    error "Invalid extension number: $item"; return 1
                fi
                ext="${available[$((10#$item-1))]}"
                [[ " ${selected[*]} " == *" $ext "* ]] || selected+=("$ext")
            done
            ;;
    esac

    if (( ${#selected[@]} == 0 )); then
        error "Nothing selected."; return 1
    fi

    EXTENSIONS="$(IFS=','; echo "${selected[*]}")"
    success "Extensions: $EXTENSIONS"
}

# ========== E. TIMING / THREADS ==========
select_timing() {
    local choice value

    echo
    echo "         E. TIMING CONFIGURATION"
    echo "=========================================="
    echo "1. No delay"
    echo "2. 500 ms"
    echo "3. 1000 ms"
    echo "4. 2000 ms"
    echo "5. Custom delay"
    read -r -p "Choose timing: " choice

    case "$choice" in
        1) TIMING=0 ;;
        2) TIMING=500 ;;
        3) TIMING=1000 ;;
        4) TIMING=2000 ;;
        5)
            read -r -p "Delay in ms (250-60000): " value
            if [[ ! "$value" =~ ^[0-9]{3,5}$ ]] ||
               (( 10#$value < 250 || 10#$value > 60000 )); then
                error "Enter 250 to 60000."; return 1
            fi
            TIMING=$((10#$value))
            ;;
        *) error "Invalid timing selection."; return 1 ;;
    esac

    # Only Gobuster supports threads
    if [[ "$ENGINE" == "gobuster" ]]; then
        read -r -p "Threads 1-50 [Enter = 10]: " value
        value="${value:-10}"
        if [[ ! "$value" =~ ^[0-9]{1,2}$ ]] ||
           (( 10#$value < 1 || 10#$value > 50 )); then
            error "Enter 1 to 50."; return 1
        fi
        THREADS=$((10#$value))
        info "Delay is per thread, so more threads = more requests."
    fi
    success "Timing set."
}

# ========== F. OUTPUT ==========
select_output() {
    local choice

    echo
    echo "          F. OUTPUT OPTIONS"
    echo "=========================================="
    read -r -p "Save results to a file? [y/n]: " choice

    case "$choice" in
        y|Y)
            mkdir -p "$OUTPUT_DIR" && [[ -w "$OUTPUT_DIR" ]] || {
                error "Output directory is not writable."; exit 1
            }
            SAVE_OUTPUT=true
            OUTPUT_FILE="$OUTPUT_DIR/${ENGINE}_$(date +%Y%m%d_%H%M%S)_$$.txt"
            info "Report: $OUTPUT_FILE"
            ;;
        n|N) SAVE_OUTPUT=false ;;
        *) error "Invalid selection."; return 1 ;;
    esac
}

# ========== G. CONFIRM & BUILD COMMAND ==========
validate_configuration() {
    local confirmation

    echo
    echo "        G. CONFIRM CONFIGURATION"
    echo "=========================================="
    echo "Engine     : $ENGINE"
    echo "Target     : $TARGET"
    echo "Wordlist   : $WORDLIST"
    echo "Extensions : ${EXTENSIONS:-None}"
    echo "Delay      : ${TIMING}ms"
    [[ "$ENGINE" == "gobuster" ]] && echo "Threads    : $THREADS"
    echo "Save       : $SAVE_OUTPUT"
    echo
    warning "Only test websites you own or have permission to assess."
    read -r -p "Type YES to confirm authorization: " confirmation
    if [[ "$confirmation" != "YES" ]]; then
        error "Authorization not confirmed."
        exit 1
    fi

    if [[ "$ENGINE" == "dirb" ]]; then
        SCAN_ARGS=( "$TARGET" "$WORDLIST" )
        # DIRB's -X tests ONLY the extensions, so build a temporary list
        # containing each plain word plus word+extension instead
        if [[ -n "$EXTENSIONS" ]]; then
            TEMP_LIST="$(mktemp)"
            trap 'rm -f "$TEMP_LIST"' EXIT
            awk -v exts="$EXTENSIONS" '
                BEGIN { n = split(exts, e, ",") }
                { sub(/\r$/, "") }
                $0 == "" || /^#/ { next }
                { print; for (i = 1; i <= n; i++) print $0 e[i] }
            ' "$WORDLIST" > "$TEMP_LIST"
            SCAN_ARGS=( "$TARGET" "$TEMP_LIST" )
        fi
        if (( TIMING > 0 )); then SCAN_ARGS+=( -z "$TIMING" ); fi
    else
        SCAN_ARGS=( dir -u "$TARGET" -w "$WORDLIST" -t "$THREADS" )
        # Gobuster wants extensions without the leading dot
        if [[ -n "$EXTENSIONS" ]]; then
            local list=",$EXTENSIONS"
            list="${list//,./,}"
            SCAN_ARGS+=( -x "${list#,}" )
        fi
        if (( TIMING > 0 )); then SCAN_ARGS+=( --delay "${TIMING}ms" ); fi
    fi

    if [[ "$SAVE_OUTPUT" == true ]]; then
        SCAN_ARGS+=( -o "$OUTPUT_FILE" )
    fi
}

execute_scan() {
    local status=0 start_time duration

    echo
    info "Starting $ENGINE... (Ctrl+C to stop)"
    start_time="$(date +%s)"

    trap 'echo; warning "Scan interrupted."; exit 130' INT
    "$ENGINE" "${SCAN_ARGS[@]}" || status=$?
    trap - INT

    duration=$(( $(date +%s) - start_time ))

    echo
    echo "             SCAN FINISHED"
    echo "=========================================="
    if (( status == 0 )); then
        success "$ENGINE completed."
    else
        error "$ENGINE exited with status: $status (read its message above)"
    fi
    echo "Duration: ${duration} seconds"

    if [[ "$SAVE_OUTPUT" == true ]]; then
        if [[ -s "$OUTPUT_FILE" ]]; then
            echo "Report: $OUTPUT_FILE"
        else
            warning "No report data was saved."
        fi
    fi
    return "$status"
}

main() {
    load_config
    show_banner

    # Repeat each menu until the answer is valid
    until select_engine;     do :; done
    validate_target
    until select_wordlist;   do :; done
    until select_extensions; do :; done
    until select_timing;     do :; done
    until select_output;     do :; done

    validate_configuration
    execute_scan
}

main "$@"
