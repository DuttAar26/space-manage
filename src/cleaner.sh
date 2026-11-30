#!/usr/bin/env bash
# space-manage: Automated Log & Directory Cleaner
# Flow: Start -> Parse CLI & Config -> Scan -> Calculate Size -> Dry-Run? -> Preview OR Delete -> Log -> End

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="$REPO_ROOT/config/cleaner.conf"
LOG_FILE="$REPO_ROOT/logs/cleaner.log"

TARGET_DIR=""
DAYS_OLD=""
DRY_RUN=false
PATTERNS=("*.class" "*.log")
MATCHED_FILES=()

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  -p <path>   Target directory to scan (default from config/cleaner.conf)
  -d <days>   Minimum file age in days (default from config/cleaner.conf)
  -n          Dry-run mode: print preview and size summary without deleting
  -h          Display this help message
EOF
    exit 1
}

load_config() {
    if [[ -f "$CONFIG_FILE" ]]; then
        # shellcheck source=/dev/null
        source "$CONFIG_FILE"
        TARGET_DIR="${DEFAULT_TARGET_DIR:-./test_project}"
        DAYS_OLD="${DEFAULT_DAYS:-7}"

        if [[ -n "${TARGET_PATTERNS:-}" ]]; then
            read -r -a PATTERNS <<< "$TARGET_PATTERNS"
        fi
    fi
}

parse_args() {
    while getopts ":p:d:nh" opt; do
        case "$opt" in
            p) TARGET_DIR="$OPTARG" ;;
            d) DAYS_OLD="$OPTARG" ;;
            n) DRY_RUN=true ;;
            h) usage ;;
            \?)
                echo "Error: Invalid option -$OPTARG" >&2
                usage
                ;;
            :)
                echo "Error: Option -$OPTARG requires an argument." >&2
                usage
                ;;
        esac
    done
}

# Validate directory existence and integer age threshold
validate_inputs() {
    if [[ -z "$TARGET_DIR" || ! -d "$TARGET_DIR" ]]; then
        echo "Error: Target directory '$TARGET_DIR' does not exist." >&2
        exit 1
    fi

    if ! [[ "$DAYS_OLD" =~ ^[0-9]+$ ]]; then
        echo "Error: Age threshold (-d) must be a non-negative integer. Got '$DAYS_OLD'." >&2
        exit 1
    fi
}

scan_files() {
    MATCHED_FILES=()

    local name_expr=()
    for pattern in "${PATTERNS[@]}"; do
        if [[ ${#name_expr[@]} -gt 0 ]]; then
            name_expr+=("-o")
        fi
        name_expr+=("-name" "$pattern")
    done

    while IFS= read -r -d '' file; do
        MATCHED_FILES+=("$file")
    done < <(find "$TARGET_DIR" -type f \( "${name_expr[@]}" \) -mtime +"$DAYS_OLD" -print0 2>/dev/null)
}

calculate_total_kb() {
    local total_kb=0
    local file_kb=0

    for file in "${MATCHED_FILES[@]}"; do
        file_kb=$(du -k "$file" | awk '{print $1}')
        total_kb=$((total_kb + file_kb))
    done

    echo "$total_kb"
}

# Append execution summary to logs/cleaner.log
log_action() {
    local message="$1"
    mkdir -p "$(dirname "$LOG_FILE")"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $message" >> "$LOG_FILE"
}

main() {
    load_config
    parse_args "$@"
    validate_inputs
    scan_files

    local count=${#MATCHED_FILES[@]}
    local total_kb=0
    local log_summary=""

    if [[ "$count" -eq 0 ]]; then
        echo "No stale files found in '$TARGET_DIR' older than $DAYS_OLD day(s)."
        log_action "Target: $TARGET_DIR | Age: >${DAYS_OLD}d | Dry-Run: $DRY_RUN | Matched: 0 files (0 KB)"
        exit 0
    fi

    total_kb=$(calculate_total_kb)

    if [[ "$DRY_RUN" == true ]]; then
        echo "[DRY-RUN] Previewing $count stale file(s) in '$TARGET_DIR' (older than $DAYS_OLD days):"
        for file in "${MATCHED_FILES[@]}"; do
            local size_kb
            size_kb=$(du -k "$file" | awk '{print $1}')
            echo "  - $file (${size_kb} KB)"
        done
        echo "Total recoverable size: ${total_kb} KB"
        echo "No files were deleted."
        log_summary="Mode: DRY-RUN | Target: $TARGET_DIR | Age: >${DAYS_OLD}d | Previewed: $count files (${total_kb} KB)"
    else
        for file in "${MATCHED_FILES[@]}"; do
            rm -f "$file"
        done

        echo "Cleanup complete. Deleted $count file(s) from '$TARGET_DIR' (${total_kb} KB freed)."
        log_summary="Mode: DELETE | Target: $TARGET_DIR | Age: >${DAYS_OLD}d | Deleted: $count files (${total_kb} KB)"
    fi

    log_action "$log_summary"
    exit 0
}

main "$@"
