#!/usr/bin/env bash
# space-manage: Automated Log & Directory Cleaner
# Flow matches docs/System Diagram.pdf:
# Start -> Parse CLI & Config -> Scan -> Calculate Size -> Dry-Run? -> Preview OR Delete -> Log -> End

# Resolve repository root dynamically so config/ and logs/ paths work from any working directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="$REPO_ROOT/config/cleaner.conf"
LOG_FILE="$REPO_ROOT/logs/cleaner.log"

# Runtime variables
TARGET_DIR=""
DAYS_OLD=""
DRY_RUN=false
ARCHIVE_MODE=false
PATTERNS=("*.class" "*.log")
MATCHED_FILES=()

# Print CLI usage instructions and exit
usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  -p <path>   Target directory to scan (default from config/cleaner.conf)
  -d <days>   Minimum file age in days (default from config/cleaner.conf)
  -n          Dry-run mode: print preview and size summary without deleting
  -a          Archive mode: compress matched files into .tar.gz before deleting
  -h          Display this help message
EOF
    exit 1
}

# Step 1a: Read config/cleaner.conf for default path, days, and patterns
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

# Step 1b: Parse CLI arguments (-p path, -n dry-run, -d days, -a archive)
parse_args() {
    while getopts ":p:d:nah" opt; do
        case "$opt" in
            p) TARGET_DIR="$OPTARG" ;;
            d) DAYS_OLD="$OPTARG" ;;
            n) DRY_RUN=true ;;
            a) ARCHIVE_MODE=true ;;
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

# Validate directory existence, integer age, and flag compatibility
validate_inputs() {
    if [[ -z "$TARGET_DIR" || ! -d "$TARGET_DIR" ]]; then
        echo "Error: Target directory '$TARGET_DIR' does not exist." >&2
        exit 1
    fi

    if ! [[ "$DAYS_OLD" =~ ^[0-9]+$ ]]; then
        echo "Error: Age threshold (-d) must be a non-negative integer. Got '$DAYS_OLD'." >&2
        exit 1
    fi

    if [[ "$DRY_RUN" == true && "$ARCHIVE_MODE" == true ]]; then
        echo "Error: Cannot combine dry-run (-n) with archive mode (-a)." >&2
        exit 1
    fi
}

# Step 2: Scan file system, organize file patterns and file age
scan_files() {
    MATCHED_FILES=()

    # Group configured patterns into: \( -name "*.class" -o -name "*.log" \)
    local name_expr=()
    for pattern in "${PATTERNS[@]}"; do
        if [[ ${#name_expr[@]} -gt 0 ]]; then
            name_expr+=("-o")
        fi
        name_expr+=("-name" "$pattern")
    done

    # Null-delimited output prevents filenames containing spaces from splitting
    while IFS= read -r -d '' file; do
        MATCHED_FILES+=("$file")
    done < <(find "$TARGET_DIR" -type f \( "${name_expr[@]}" \) -mtime +"$DAYS_OLD" -print0 2>/dev/null)
}

# Step 3: Calculate Total Size in KB using du and awk
calculate_total_kb() {
    local total_kb=0
    local file_kb=0

    for file in "${MATCHED_FILES[@]}"; do
        file_kb=$(du -k "$file" | awk '{print $1}')
        total_kb=$((total_kb + file_kb))
    done

    echo "$total_kb"
}

# Schedule Feature: Compress matched files into a .tar.gz archive before deletion
archive_files() {
    local archive_dir="$REPO_ROOT/archives"
    mkdir -p "$archive_dir"
    local archive_path="$archive_dir/cleanup_$(date '+%Y%m%d_%H%M%S').tar.gz"

    if tar -czf "$archive_path" -- "${MATCHED_FILES[@]}" 2>/dev/null; then
        echo "Archived ${#MATCHED_FILES[@]} file(s) to: $archive_path"
    else
        echo "Error: Failed to create archive. Aborting deletion to prevent data loss." >&2
        exit 1
    fi
}

# Step 5: Append Execution Log Details to logs/cleaner.log
log_action() {
    local message="$1"
    mkdir -p "$(dirname "$LOG_FILE")"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $message" >> "$LOG_FILE"
}

# Main execution pipeline matching System Diagram.pdf
main() {
    # 1. Parse CLI arguments and read config file
    load_config
    parse_args "$@"
    validate_inputs

    # 2. Scan file system, organize file patterns and file age
    scan_files

    local count=${#MATCHED_FILES[@]}
    local total_kb=0
    local log_summary=""

    if [[ "$count" -eq 0 ]]; then
        echo "No stale files found in '$TARGET_DIR' older than $DAYS_OLD day(s)."
        log_action "Target: $TARGET_DIR | Age: >${DAYS_OLD}d | Dry-Run: $DRY_RUN | Matched: 0 files (0 KB)"
        exit 0
    fi

    # 3. Calculate Total Size
    total_kb=$(calculate_total_kb)

    # 4. Decision: Is dry-run?
    if [[ "$DRY_RUN" == true ]]; then
        # Branch: Yes -> Print preview and size summary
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
        # Branch: No -> Optional Archive (-a) + Delete Target Files
        if [[ "$ARCHIVE_MODE" == true ]]; then
            archive_files
        fi

        for file in "${MATCHED_FILES[@]}"; do
            rm -f "$file"
        done

        echo "Cleanup complete. Deleted $count file(s) from '$TARGET_DIR' (${total_kb} KB freed)."
        log_summary="Mode: DELETE (archive=$ARCHIVE_MODE) | Target: $TARGET_DIR | Age: >${DAYS_OLD}d | Deleted: $count files (${total_kb} KB)"
    fi

    # 5. Append Execution Log Details -> Write to logs/cleaner.log
    log_action "$log_summary"

    # End
    exit 0
}
main "$@"
