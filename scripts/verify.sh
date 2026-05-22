#!/usr/bin/env bash
# Run all verifications for the ASM lab repo.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
FAIL=0

bash "$HERE/verify-files.sh"     || FAIL=1
bash "$HERE/verify-headers.sh"   || FAIL=1
bash "$HERE/verify-content.sh"   || FAIL=1
bash "$HERE/verify-redirects.sh" || FAIL=1

if [[ $FAIL -ne 0 ]]; then
    echo "verify.sh: FAILED"
    exit 1
fi
echo "verify.sh: ALL OK"
