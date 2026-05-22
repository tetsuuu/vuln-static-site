#!/usr/bin/env bash
# Verify that expected dummy-vuln signal files exist in each site's public/ tree.
# Prints PASS/FAIL per file and exits non-zero if any expected file is missing.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0

check_file() {
    local path="$1"
    if [[ -f "$ROOT/$path" ]]; then
        printf "  PASS  %s\n" "$path"
    else
        printf "  FAIL  %s (missing)\n" "$path"
        FAIL=1
    fi
}

echo "[main] sanity check"
check_file "sites/main/public/index.html"
check_file "sites/main/public/robots.txt"
check_file "sites/main/public/security.txt"
check_file "sites/main/public/.env"
check_file "sites/main/public/git-config.txt"
check_file "sites/main/public/git-head.txt"
check_file "sites/main/public/backup.zip"
check_file "sites/main/public/db.sql"
check_file "sites/main/public/config.json"
check_file "sites/main/public/swagger.json"
check_file "sites/main/public/phpinfo.php"
check_file "sites/main/public/server-status"
check_file "sites/main/public/admin/index.html"
check_file "sites/main/public/old-admin/index.html"
check_file "sites/main/public/login/index.html"
check_file "sites/main/public/dashboard/index.html"
check_file "sites/main/public/wp-login.php"
check_file "sites/main/public/wp-admin/index.html"
check_file "sites/main/public/wp-includes/js/jquery/jquery.js"
check_file "sites/main/public/wp-content/plugins/vulnerable-demo-plugin/readme.txt"
check_file "sites/main/public/files/index.html"
check_file "sites/main/functions/api/cors-demo.ts"

echo "[staging] sanity check"
check_file "sites/staging/public/index.html"
check_file "sites/staging/public/_headers"
check_file "sites/staging/public/robots.txt"

echo "[old] sanity check"
check_file "sites/old/public/index.html"
check_file "sites/old/public/_headers"

echo "[admin] sanity check"
check_file "sites/admin/public/index.html"
check_file "sites/admin/public/login/index.html"
check_file "sites/admin/public/_headers"
check_file "sites/admin/public/disabled/index.html"

echo "[api] sanity check"
check_file "sites/api/public/index.html"
check_file "sites/api/public/swagger.json"
check_file "sites/api/functions/api/cors-demo.ts"

if [[ $FAIL -ne 0 ]]; then
    echo "verify-files.sh: FAILED"
    exit 1
fi
echo "verify-files.sh: OK"
