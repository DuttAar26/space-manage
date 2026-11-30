#!/usr/bin/env bash
# space-manage: Automated Log & Directory Cleaner

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="$REPO_ROOT/config/cleaner.conf"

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
  -n          Dry-run mode: print preview without deleting
  -h          Display this help message
EOF
    exit 1
}

# Read config/cleaner.conf for default path, days, and patterns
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

# Parse CLI arguments (-p path, -n dry-run, -d days)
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

main() {
    load_config
    parse_args "$@"
    scan_files

    echo "Found ${#MATCHED_FILES[@]} stale file(s) in '$TARGET_DIR' (dry-run=$DRY_RUN):"
    for file in "${MATCHED_FILES[@]}"; do
        echo "  - $file"
    done
}

main "$@"
