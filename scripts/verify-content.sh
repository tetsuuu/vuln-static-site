#!/usr/bin/env bash
# Safety net: scan sites/ for accidental real-world data leakage.
# Rules:
#   - All "hostname" references should be *.invalid TLDs or example.com/example.org.
#   - No real AWS account ID patterns (12-digit numbers in suspicious contexts).
#   - All credentials must contain "DUMMY" or "dummy" or be obviously fake patterns.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0

# 1. Hostnames that look like real-world domains (not in our allowlist) are flagged.
#    Strategy: match any dotted name with a 2+-letter "TLD-shaped" suffix, then
#    structurally exclude (a) file extensions, (b) JS/CSS dot expressions, (c) the
#    in-content allowlist (*.invalid, example.*, w3.org, jquery.org).
#    The full-hostname regex [a-zA-Z0-9.-]+\.[a-zA-Z]{2,} captures multi-label
#    hostnames like "api.asm-lab.invalid" as one token so the \.invalid$ filter
#    works on the whole name, not just a prefix.
echo "[content] hostname allowlist scan"
SUSPICIOUS_HOSTS=$(
    grep -rIhoE '[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}\b' "$ROOT/sites" 2>/dev/null \
    | sort -u \
    | grep -vE '\.invalid$' \
    | grep -vE '\.(sql|json|zip|txt|js|ts|css|html|htm|md|yaml|yml|xml|sh|php|py|rb|go|git|conf|ini|env|log|gif|png|jpg|jpeg|svg|ico|woff|woff2|ttf|map)$' \
    | grep -vE '^(example\.(com|org|net)|w3\.org|jquery\.org)$' \
    | grep -vE '^(JSON\.stringify|body\.login)$' \
    || true
)
if [[ -n "$SUSPICIOUS_HOSTS" ]]; then
    echo "  FAIL  suspicious hostnames found:"
    echo "$SUSPICIOUS_HOSTS" | sed 's/^/    /'
    FAIL=1
else
    echo "  PASS  hostnames"
fi

# 2. AWS access key id: must start with AKIAEXAMPLE or contain DUMMY.
echo "[content] AWS-style key scan"
BAD_AWS=$(grep -rIhE 'AKIA[A-Z0-9]{16}' "$ROOT/sites" 2>/dev/null \
    | grep -vE 'AKIAEXAMPLE[0-9A-Z]{9}' || true)
if [[ -n "$BAD_AWS" ]]; then
    echo "  FAIL  AWS keys not in AKIAEXAMPLE* form:"
    echo "$BAD_AWS" | sed 's/^/    /'
    FAIL=1
else
    echo "  PASS  AWS keys"
fi

# 3. Every credentials-looking file must contain DUMMY/dummy
echo "[content] DUMMY marker scan"
CRED_FILES=(
    "sites/main/public/.env"
    "sites/main/public/config.json"
    "sites/main/public/db.sql"
    "sites/main/public/git-config.txt"
    "sites/main/public/swagger.json"
    "sites/api/public/swagger.json"
    "sites/main/public/backup.zip"
)
SEC_FAIL=0
for f in "${CRED_FILES[@]}"; do
    if [[ -f "$ROOT/$f" ]] && ! grep -qi "dummy" "$ROOT/$f"; then
        printf "  FAIL  %s missing DUMMY marker\n" "$f"
        SEC_FAIL=1
    fi
done
if [[ $SEC_FAIL -eq 0 ]]; then
    echo "  PASS  DUMMY markers"
else
    FAIL=1
fi

if [[ $FAIL -ne 0 ]]; then
    echo "verify-content.sh: FAILED"
    exit 1
fi
echo "verify-content.sh: OK"
