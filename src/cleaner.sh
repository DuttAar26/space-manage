#!/usr/bin/env bash
# space-manage: Automated Log & Directory Cleaner

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

# Hardcoded defaults for initial scan testing
TARGET_DIR="./test_project"
DAYS_OLD=7
PATTERNS=("*.class" "*.log")
MATCHED_FILES=()

# Scan file system for matching file patterns and age
scan_files() {
    MATCHED_FILES=()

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

main() {
    scan_files
    echo "Found ${#MATCHED_FILES[@]} stale file(s) in '$TARGET_DIR':"
    for file in "${MATCHED_FILES[@]}"; do
        echo "  - $file"
    done
}

main "$@"
