#!/usr/bin/env bash
# Lightweight syntax check for Cloudflare Pages _headers files.
# Rules:
#   - Path lines start with '/' and have no indentation.
#   - Header lines are indented (2+ spaces) and contain ':'.
#   - Comments start with '#' and are allowed anywhere.
#   - Blank lines are allowed.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0

check_headers_file() {
    local file="$1"
    local lineno=0
    local in_block=0
    local issues=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        lineno=$((lineno + 1))
        # blank or comment
        if [[ -z "${line// /}" ]]; then in_block=0; continue; fi
        if [[ "$line" =~ ^[[:space:]]*# ]]; then continue; fi
        if [[ "$line" =~ ^/ ]]; then
            in_block=1
            continue
        fi
        # header line must be SPACE-indented (NOT tab) and contain a colon.
        # Cloudflare Pages parses tab-indented headers as broken — fail explicitly.
        if [[ "$in_block" -eq 1 ]]; then
            if [[ "$line" == *$'\t'* ]]; then
                printf "  FAIL  %s:%d  tab in header line (Cloudflare requires spaces): %s\n" "$file" "$lineno" "$line"
                issues=$((issues + 1))
            elif [[ ! "$line" =~ ^\ +[A-Za-z0-9_-]+:.* ]]; then
                printf "  FAIL  %s:%d  not a valid header line: %s\n" "$file" "$lineno" "$line"
                issues=$((issues + 1))
            fi
        else
            printf "  FAIL  %s:%d  header outside of a path block: %s\n" "$file" "$lineno" "$line"
            issues=$((issues + 1))
        fi
    done < "$ROOT/$file"
    if [[ $issues -eq 0 ]]; then
        printf "  PASS  %s\n" "$file"
    else
        FAIL=1
    fi
}

echo "[main] _headers syntax check"
check_headers_file "sites/main/public/_headers"

echo "[staging] _headers syntax check"
check_headers_file "sites/staging/public/_headers"

echo "[old] _headers syntax check"
check_headers_file "sites/old/public/_headers"

echo "[admin] _headers syntax check"
check_headers_file "sites/admin/public/_headers"

if [[ $FAIL -ne 0 ]]; then
    echo "verify-headers.sh: FAILED"
    exit 1
fi
echo "verify-headers.sh: OK"
