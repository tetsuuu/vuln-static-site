#!/usr/bin/env bash
# Verify that any site whose HTML posts to /disabled also ships:
#   - a _redirects rule for /disabled
#   - a disabled/index.html landing page
# Catches the class of bug fixed in commit 9a39e10 (admin site had a form
# posting to /disabled but no redirect/landing — submissions 404'd silently).
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0

check_site() {
    local site="$1"
    local public_dir="$ROOT/sites/$site/public"
    if [[ ! -d "$public_dir" ]]; then return 0; fi

    # find HTML files in this site that POST to /disabled
    local has_form
    has_form=$(grep -rl 'action="/disabled"' "$public_dir" 2>/dev/null || true)
    if [[ -z "$has_form" ]]; then
        printf "  SKIP  %s (no /disabled forms)\n" "$site"
        return 0
    fi

    local issues=0
    if [[ ! -f "$public_dir/_redirects" ]] || ! grep -q '^/disabled\b' "$public_dir/_redirects"; then
        printf "  FAIL  %s has /disabled forms but no /disabled rule in _redirects\n" "$site"
        issues=$((issues + 1))
    fi
    if [[ ! -f "$public_dir/disabled/index.html" ]]; then
        printf "  FAIL  %s has /disabled forms but no disabled/index.html landing page\n" "$site"
        issues=$((issues + 1))
    fi
    if [[ $issues -eq 0 ]]; then
        printf "  PASS  %s (form -> _redirects -> disabled/index.html chain intact)\n" "$site"
    else
        FAIL=1
    fi
}

echo "[redirects] /disabled form-chain check"
for site in main staging old admin api; do
    check_site "$site"
done

if [[ $FAIL -ne 0 ]]; then
    echo "verify-redirects.sh: FAILED"
    exit 1
fi
echo "verify-redirects.sh: OK"
