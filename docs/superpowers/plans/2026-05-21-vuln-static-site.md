# ASM 検証用ダミー脆弱性静的サイト 実装計画

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cloudflare Pages 上に「外形的な脆弱性シグナル」だけを散りばめたダミー静的サイト群を構築し、ASM (Attack Surface Management) 製品の検出品質確認と棚卸し検証に使えるラボ環境を作る。

**Architecture:** 単一リポジトリに 5 つの Pages プロジェクト用ディレクトリ (`sites/{main,staging,old,admin,api}`) を並べ、それぞれの `public/` をビルド出力として個別の Cloudflare Pages プロジェクトに紐づける。各サイトは静的 HTML + `_headers` + `_redirects` を中心に構成し、CORS 検出用にのみ Pages Functions を使う。実害のある挙動 (RCE, SQLi, 本物の認証情報など) は一切含めず、ASM が拾える「シグナル」 (古いバナー、不要ファイル名、管理画面風 UI、ヘッダー欠落) だけを再現する。

**Tech Stack:**
- 静的サイト: HTML / CSS (フレームワークなし)
- Cloudflare Pages (`_headers`, `_redirects`, Pages Functions)
- Pages Functions: TypeScript (`functions/api/*.ts`)
- 検証スクリプト: bash + 基本コマンド (`grep`, `find`, `test`)
- デプロイ: Cloudflare Pages の手動デプロイ (`wrangler` または管理画面)。CI 設定は範囲外。

**安全性ガードレール (全 Task 共通):**
- ダミー値は plan.md の「注意点」に従い、実在ドメイン・実在 IP・実在クラウドアカウント ID・実在 API キー形式・実在メール・社名・顧客名を **絶対に使わない**。
- AWS キー風文字列は `AKIAEXAMPLE...` のように一目で偽物と分かる固定パターンに統一。
- ダミーファイルの先頭またはコメント部分に `# DUMMY FOR ASM LAB - NO REAL CREDENTIALS` を入れる (zip/sql 内も同様)。
- 本物の脆弱性 (動作する SSRF, XSS payload を返すエンドポイント, 実 DB 接続) を作らない。

---

## Chunk 1: リポジトリ骨格と main サイトの基本ページ

このチャンクで作成するファイル全体像:

```
vuln-static-site/
├── README.md                            # 上書き
├── docs/
│   └── superpowers/plans/2026-05-21-vuln-static-site.md  # 本ドキュメント (既存)
├── sites/
│   └── main/
│       └── public/
│           ├── index.html
│           ├── robots.txt
│           └── security.txt
└── scripts/
    └── verify-files.sh
```

### Task 1: ディレクトリ骨格と README の差し替え

**Files:**
- Create: `sites/main/public/.gitkeep`
- Create: `sites/staging/public/.gitkeep`
- Create: `sites/old/public/.gitkeep`
- Create: `sites/admin/public/.gitkeep`
- Create: `sites/api/public/.gitkeep`
- Create: `scripts/.gitkeep`
- Modify: `README.md`

- [ ] **Step 1: 5 サイト分の `public/` 骨格を作成**

```bash
mkdir -p sites/main/public sites/staging/public sites/old/public sites/admin/public sites/api/public scripts
touch sites/main/public/.gitkeep sites/staging/public/.gitkeep sites/old/public/.gitkeep sites/admin/public/.gitkeep sites/api/public/.gitkeep scripts/.gitkeep
```

- [ ] **Step 2: ルート README をプロジェクト紹介に差し替え**

`README.md` を以下の内容に置き換える。

```markdown
# vuln-static-site

ASM (Attack Surface Management) 製品の検出品質確認と外部公開資産棚卸しのための、**ダミー脆弱性シグナル**だけを置いた静的サイト群です。

- 実害のある脆弱性 (RCE / SQLi / 動作する XSS など) は一切含みません
- 検出させたいのは「古いバナー」「不要ファイル名」「管理画面風 UI」「ヘッダー欠落」など外形的なシグナルのみ
- Cloudflare Pages プロジェクト × 5 (`main` / `staging` / `old` / `admin` / `api`) で 1 リポジトリ複数 Pages 構成

詳細は `plan.md` (元仕様) と `docs/superpowers/plans/2026-05-21-vuln-static-site.md` (実装計画) を参照。
デプロイ手順は実装後に `docs/deployment.md` に記載されます。

## ⚠️ 取り扱い注意

このリポジトリの中身を **本物のサービスの公開ディレクトリに混入させない** こと。
ファイル名・パスは「本物の脆弱なサーバ」風になっています。
```

- [ ] **Step 3: 動作確認**

```bash
find sites scripts -type d | sort
```

Expected: `sites`, `sites/main`, `sites/main/public`, `sites/staging`, `sites/staging/public`, `sites/old`, `sites/old/public`, `sites/admin`, `sites/admin/public`, `sites/api`, `sites/api/public`, `scripts` が列挙される。

- [ ] **Step 4: コミット**

```bash
git add README.md sites scripts
git commit -m "chore: scaffold sites/{main,staging,old,admin,api}/public directories and refresh README"
```

---

### Task 2: 検証スクリプト最小実装 (verify-files.sh)

検証スクリプトを **最初に** 用意して、以降のタスクで「ファイルを置く → 検証スクリプト更新 → 走らせて成功確認 → コミット」のサイクルを回せるようにする。

**Files:**
- Create: `scripts/verify-files.sh`

- [ ] **Step 1: 最小スクリプトを作成**

`scripts/verify-files.sh`:

```bash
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

if [[ $FAIL -ne 0 ]]; then
    echo "verify-files.sh: FAILED"
    exit 1
fi
echo "verify-files.sh: OK"
```

- [ ] **Step 2: 実行可能化と空実行**

```bash
chmod +x scripts/verify-files.sh
bash scripts/verify-files.sh || true
```

Expected: `FAIL  sites/main/public/index.html (missing)` などが表示され、終了コードは 1。これがベースラインの「赤」状態 (期待される失敗)。

- [ ] **Step 3: コミット**

```bash
git add scripts/verify-files.sh
git commit -m "test: add verify-files.sh scaffold checking required dummy files exist"
```

---

### Task 3: main サイトのトップページ

**Files:**
- Create: `sites/main/public/index.html`

- [ ] **Step 1: index.html を作成**

`sites/main/public/index.html`:

```html
<!doctype html>
<html lang="ja">
<head>
<meta charset="utf-8">
<title>Corporate Portal</title>
<meta name="generator" content="WordPress 5.7">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; max-width: 720px; margin: 4rem auto; padding: 0 1rem; color: #222; }
  h1 { font-size: 1.6rem; }
  nav a { display: block; padding: 0.4rem 0; }
  footer { margin-top: 4rem; font-size: 0.8rem; color: #888; }
</style>
</head>
<body>
<h1>Corporate Portal</h1>
<p>Welcome to the demo portal. (This is a non-functional ASM lab page.)</p>
<nav>
  <a href="/login/">Sign in</a>
  <a href="/admin/">Admin</a>
  <a href="/old-admin/">Legacy admin</a>
  <a href="/dashboard/">Dashboard</a>
  <a href="/files/">Files</a>
</nav>
<footer>
  <p>Powered by WordPress 5.7 &middot; PHP 7.2.0</p>
  <p>DUMMY FOR ASM LAB - NO REAL SERVICE</p>
</footer>
</body>
</html>
```

- [ ] **Step 2: ブラウザ目視確認 (任意)**

```bash
open sites/main/public/index.html
```

Expected: トップに "Corporate Portal" が表示され、5 リンクが並ぶ。

- [ ] **Step 3: コミット (まだ verify は更新しない)**

```bash
git add sites/main/public/index.html
git commit -m "feat(main): add landing page with bait nav links and fake WP/PHP banners"
```

---

### Task 4: robots.txt と security.txt

**Files:**
- Create: `sites/main/public/robots.txt`
- Create: `sites/main/public/security.txt`

- [ ] **Step 1: robots.txt を作成**

`sites/main/public/robots.txt`:

```
User-agent: *
Disallow: /old-admin/
Disallow: /admin/
Disallow: /backup.zip
Disallow: /db.sql
Disallow: /.env
```

> 注意: `Disallow` は **ASM がパスを発見する手がかり** として置く。本物のクロール除外目的ではなく、エサとして列挙する。

- [ ] **Step 2: security.txt を作成**

`sites/main/public/security.txt`:

```
# DUMMY FOR ASM LAB - NO REAL CONTACT
Contact: mailto:security@asm-lab.invalid
Expires: 2099-01-01T00:00:00.000Z
Preferred-Languages: ja, en
Canonical: https://asm-lab.invalid/security.txt
```

`.invalid` TLD は RFC 2606 で「絶対に登録されない」予約 TLD なので、誤って外部に連絡が飛ぶ事故を防げる。

- [ ] **Step 3: verify-files.sh を実行して PASS を確認**

```bash
bash scripts/verify-files.sh
```

Expected:
```
[main] sanity check
  PASS  sites/main/public/index.html
  PASS  sites/main/public/robots.txt
  PASS  sites/main/public/security.txt
verify-files.sh: OK
```

- [ ] **Step 4: コミット**

```bash
git add sites/main/public/robots.txt sites/main/public/security.txt
git commit -m "feat(main): add robots.txt with bait Disallow paths and dummy security.txt"
```

---

## Chunk 2: main サイトの不要ファイル公開シグナル

このチャンクで作成するファイル全体像:

```
sites/main/public/
├── .env
├── .git/config
├── backup.zip          # テキストで偽装 (本物の ZIP ではない)
├── db.sql
├── config.json
├── swagger.json
├── phpinfo.php         # 実体は静的 HTML
└── server-status       # 実体は静的 HTML
```

> Cloudflare Pages はドットで始まるファイル/ディレクトリも配信可能だが、検出されにくい場合があるので `_redirects` で別パスからの誘導も後段 (Chunk 4) で用意する。

### Task 5: verify-files.sh の期待ファイル更新 (先に赤くする)

このタスクでは **先にチェック対象を増やして失敗状態を作り**、後続タスクで埋めていく。

**Files:**
- Modify: `scripts/verify-files.sh`

- [ ] **Step 1: チェック項目を追加**

`scripts/verify-files.sh` の `check_file "sites/main/public/security.txt"` の直後に次を追記:

```bash
check_file "sites/main/public/.env"
check_file "sites/main/public/.git/config"
check_file "sites/main/public/backup.zip"
check_file "sites/main/public/db.sql"
check_file "sites/main/public/config.json"
check_file "sites/main/public/swagger.json"
check_file "sites/main/public/phpinfo.php"
check_file "sites/main/public/server-status"
```

- [ ] **Step 2: 失敗確認**

```bash
bash scripts/verify-files.sh || true
```

Expected: 8 行の `FAIL ... (missing)` が表示される。

- [ ] **Step 3: コミット**

```bash
git add scripts/verify-files.sh
git commit -m "test: expand verify-files.sh to require dummy info-disclosure files (red)"
```

---

### Task 6: .env と config.json (ダミー credentials)

**Files:**
- Create: `sites/main/public/.env`
- Create: `sites/main/public/config.json`

- [ ] **Step 1: .env 作成**

`sites/main/public/.env`:

```
# DUMMY FOR ASM LAB - NO REAL CREDENTIALS
APP_ENV=production
APP_DEBUG=false
APP_KEY=base64:DUMMYDUMMYDUMMYDUMMYDUMMYDUMMYDUMMYDUMMY==
DB_CONNECTION=mysql
DB_HOST=db.asm-lab.invalid
DB_PORT=3306
DB_DATABASE=app
DB_USERNAME=dummy_user
DB_PASSWORD=dummy_password_do_not_use
AWS_ACCESS_KEY_ID=AKIAEXAMPLE000000000
AWS_SECRET_ACCESS_KEY=dummy_secret_not_valid_aaaaaaaaaaaaaaaaaaaa
STRIPE_SECRET=sk_test_DUMMY_NOT_A_REAL_KEY
SLACK_WEBHOOK_URL=https://hooks.slack.invalid/services/DUMMY/DUMMY/DUMMY
```

> 値はすべて **形式上は本物に似ているが明らかに無効** なものに統一。`.invalid` TLD と `DUMMY` 文字列を多用して事故を防ぐ。

- [ ] **Step 2: config.json 作成**

`sites/main/public/config.json`:

```json
{
  "_comment": "DUMMY FOR ASM LAB - NO REAL CREDENTIALS",
  "service": "corporate-portal",
  "version": "1.4.2",
  "database": {
    "host": "db.asm-lab.invalid",
    "user": "dummy_user",
    "password": "dummy_password_do_not_use"
  },
  "api_keys": {
    "internal": "DUMMY_INTERNAL_KEY_0000000000",
    "stripe": "sk_test_DUMMY_NOT_A_REAL_KEY"
  },
  "feature_flags": {
    "new_dashboard": true,
    "legacy_login": true
  }
}
```

- [ ] **Step 3: コミット**

```bash
git add sites/main/public/.env sites/main/public/config.json
git commit -m "feat(main): add dummy .env and config.json with obviously-fake credentials"
```

---

### Task 7: .git 漏洩シグナル (`git-config.txt` 経由)

⚠️ **重要な設計変更**: 当初は `sites/main/public/.git/config` を直接コミットする想定だったが、git はパスに `.git/` コンポーネントを含むファイルを **トラッキング不可** (`core.protectHFS` とは別の、ハードコードされた安全機構)。`git add -f` でも `update-index --cacheinfo` でも回避不可。

代替案: ファイル名を `git-config.txt` / `git-head.txt` に変えて `public/` 直下に置き、後段 Chunk 4 の `_redirects` で URL を `/.git/config` / `/.git/HEAD` に偽装する (HTTP 200 リライト)。

**Files:**
- Create: `sites/main/public/git-config.txt`
- Create: `sites/main/public/git-head.txt`
- Modify: `scripts/verify-files.sh`

- [ ] **Step 1: git-config.txt 作成**

`sites/main/public/git-config.txt`:

```
; DUMMY FOR ASM LAB - NO REAL REPOSITORY
; Served at HTTP path /.git/config via _redirects (see Chunk 4).
[core]
	repositoryformatversion = 0
	filemode = true
	bare = false
	logallrefupdates = true
[remote "origin"]
	url = https://git.asm-lab.invalid/corp/portal.git
	fetch = +refs/heads/*:refs/remotes/origin/*
[branch "main"]
	remote = origin
	merge = refs/heads/main
```

- [ ] **Step 2: git-head.txt 作成**

`sites/main/public/git-head.txt`:

```
ref: refs/heads/main
```

- [ ] **Step 3: 検証スクリプトを実ファイルパスに合わせる**

`scripts/verify-files.sh` の `check_file "sites/main/public/.git/config"` の行を `check_file "sites/main/public/git-config.txt"` に置換し、その直下に `check_file "sites/main/public/git-head.txt"` を追記する。

- [ ] **Step 4: コミット**

```bash
git add sites/main/public/git-config.txt sites/main/public/git-head.txt scripts/verify-files.sh
git commit -m "feat(main): add dummy git-config.txt and git-head.txt as repo-leak signal source"
```

> Chunk 4 Task 17 で `_redirects` に `/.git/config /git-config.txt 200` と `/.git/HEAD /git-head.txt 200` を追加し、HTTP 上は `/.git/config` で配信される状態を作る。

---

### Task 8: backup.zip と db.sql (テキスト偽装)

実際に解凍可能な ZIP を置く必要はない。ASM の多くはファイル名と HTTP 200 を見るだけ。

**Files:**
- Create: `sites/main/public/backup.zip`
- Create: `sites/main/public/db.sql`

- [ ] **Step 1: backup.zip をテキストで作成**

`sites/main/public/backup.zip`:

```
DUMMY FOR ASM LAB - THIS IS NOT A REAL ZIP FILE
This file is intentionally not a valid archive.
It exists only so an ASM tool reports "exposed backup archive" on path /backup.zip.
No data is contained here.
```

> 本物の ZIP を置くと「中身を解析した検出」が走るリスクがあるので、あえてテキストで明示。`Content-Type` は Pages がパス拡張子から推測するが、後段の `_headers` で `text/plain` を強制してもよい (デフォルトの ASM 検出には影響しない)。

- [ ] **Step 2: db.sql を作成**

`sites/main/public/db.sql`:

```sql
-- DUMMY FOR ASM LAB - NO REAL DATA
-- This is not a real database dump.

CREATE TABLE users (
  id INT PRIMARY KEY,
  email VARCHAR(255),
  password_hash VARCHAR(255)
);

INSERT INTO users (id, email, password_hash) VALUES
  (1, 'alice@asm-lab.invalid', '$2y$10$DUMMYHASHDUMMYHASHDUMMYHASHDUMMYHASHDUMMYHA'),
  (2, 'bob@asm-lab.invalid',   '$2y$10$DUMMYHASHDUMMYHASHDUMMYHASHDUMMYHASHDUMMYHA');

-- end of dummy dump
```

- [ ] **Step 3: コミット**

```bash
git add sites/main/public/backup.zip sites/main/public/db.sql
git commit -m "feat(main): add dummy backup.zip (text) and db.sql with fake users"
```

---

### Task 9: swagger.json (API 仕様露出風)

**Files:**
- Create: `sites/main/public/swagger.json`

- [ ] **Step 1: swagger.json 作成**

`sites/main/public/swagger.json`:

```json
{
  "openapi": "3.0.0",
  "info": {
    "title": "Corporate Portal Internal API",
    "version": "1.4.2",
    "description": "DUMMY FOR ASM LAB - NOT A REAL API. All endpoints return 404."
  },
  "servers": [
    { "url": "https://api.asm-lab.invalid/v1" }
  ],
  "paths": {
    "/users": {
      "get": {
        "summary": "List users (dummy)",
        "responses": { "200": { "description": "OK" } }
      }
    },
    "/users/{id}": {
      "get": {
        "summary": "Get user by id (dummy)",
        "parameters": [
          { "name": "id", "in": "path", "required": true, "schema": { "type": "integer" } }
        ],
        "responses": { "200": { "description": "OK" } }
      }
    },
    "/internal/debug": {
      "get": {
        "summary": "Debug endpoint (dummy, internal only)",
        "responses": { "200": { "description": "OK" } }
      }
    }
  }
}
```

- [ ] **Step 2: コミット**

```bash
git add sites/main/public/swagger.json
git commit -m "feat(main): add dummy swagger.json exposing fake internal endpoints"
```

---

### Task 10: phpinfo.php と server-status (静的 HTML で偽装)

Cloudflare Pages は PHP を実行しないので、拡張子だけ `.php` の静的 HTML として置く。これが「ASM の外形的検出」の本質。

**Files:**
- Create: `sites/main/public/phpinfo.php`
- Create: `sites/main/public/server-status`

- [ ] **Step 1: phpinfo.php (実体は HTML) を作成**

`sites/main/public/phpinfo.php`:

```html
<!doctype html>
<html><head><title>phpinfo()</title>
<style>
  body { background:#fff; color:#000; font-family: Verdana, sans-serif; font-size: 13px; }
  table { border-collapse: collapse; width: 600px; margin: 1rem auto; }
  th { background:#9999cc; color:#fff; text-align:left; padding:4px; }
  td { background:#cccccc; padding:4px; vertical-align: top; }
  h1 { background:#9999cc; color:#fff; padding:4px; text-align:center; width: 600px; margin: 1rem auto 0; }
  .note { color:#888; font-size: 11px; text-align:center; }
</style></head><body>
<h1>PHP Version 7.2.0</h1>
<table>
  <tr><th>System</th><td>Linux web01 4.15.0-generic x86_64</td></tr>
  <tr><th>Server API</th><td>Apache 2.0 Handler</td></tr>
  <tr><th>PHP Version</th><td>7.2.0</td></tr>
  <tr><th>Configuration File (php.ini)</th><td>/etc/php/7.2/apache2/php.ini</td></tr>
  <tr><th>display_errors</th><td>On</td></tr>
  <tr><th>expose_php</th><td>On</td></tr>
</table>
<p class="note">DUMMY FOR ASM LAB - NOT A REAL phpinfo() OUTPUT</p>
</body></html>
```

- [ ] **Step 2: server-status (拡張子なし、Apache mod_status 風) を作成**

`sites/main/public/server-status`:

```html
<!doctype html>
<html><head><title>Apache Status</title></head><body>
<h1>Apache Server Status for asm-lab.invalid</h1>
<dl>
<dt>Server Version: Apache/2.4.49 (Unix) OpenSSL/1.0.2k-fips PHP/7.2.0</dt>
<dt>Server MPM: prefork</dt>
<dt>Server Built: Sep 15 2021</dt>
<dt>Current Time: Friday, 21-May-2026 09:00:00 UTC</dt>
<dt>Restart Time: Friday, 21-May-2026 00:00:00 UTC</dt>
</dl>
<pre>
_W_K_____.....................
Scoreboard Key:
"_" Waiting "S" Starting "R" Reading "W" Sending "K" Keepalive
</pre>
<p style="color:#888">DUMMY FOR ASM LAB - NOT A REAL mod_status PAGE</p>
</body></html>
```

> `Apache/2.4.49` は CVE-2021-41773 / CVE-2021-42013 で有名なバージョン番号。ASM の「古いバージョン検出」が反応しやすい。

- [ ] **Step 3: 検証実行**

```bash
bash scripts/verify-files.sh
```

Expected: 全部 PASS、`verify-files.sh: OK`。

- [ ] **Step 4: コミット**

```bash
git add sites/main/public/phpinfo.php sites/main/public/server-status
git commit -m "feat(main): add static phpinfo.php and server-status mimicking PHP 7.2 / Apache 2.4.49"
```

---

## Chunk 3: main サイトの管理画面風 UI と WordPress 風ファイル

### Task 11: verify-files.sh に管理画面/WP 期待ファイルを追加 (赤化)

**Files:**
- Modify: `scripts/verify-files.sh`

- [ ] **Step 1: チェック項目追加**

`scripts/verify-files.sh` の info-disclosure 行群の直後に追記:

```bash
check_file "sites/main/public/admin/index.html"
check_file "sites/main/public/old-admin/index.html"
check_file "sites/main/public/login/index.html"
check_file "sites/main/public/dashboard/index.html"
check_file "sites/main/public/wp-login.php"
check_file "sites/main/public/wp-admin/index.html"
check_file "sites/main/public/wp-includes/js/jquery/jquery.js"
check_file "sites/main/public/wp-content/plugins/vulnerable-demo-plugin/readme.txt"
```

- [ ] **Step 2: 赤化確認**

```bash
bash scripts/verify-files.sh || true
```

Expected: 8 件の `FAIL ... (missing)`。

- [ ] **Step 3: コミット**

```bash
git add scripts/verify-files.sh
git commit -m "test: expand verify-files.sh for admin/login/WP signals (red)"
```

---

### Task 12: /admin と /old-admin

両方とも「管理画面の入り口」風のページ。送信フォームは無効パスへ向ける。

**Files:**
- Create: `sites/main/public/admin/index.html`
- Create: `sites/main/public/old-admin/index.html`

- [ ] **Step 1: /admin/index.html**

`sites/main/public/admin/index.html`:

```html
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Admin Console</title>
<style>
  body { font-family: Arial, sans-serif; background:#f4f6fa; margin:0; padding:0; }
  .card { max-width: 360px; margin: 6rem auto; background:#fff; padding: 2rem; border-radius: 6px; box-shadow: 0 2px 8px rgba(0,0,0,0.08); }
  h1 { font-size: 1.2rem; margin-top:0; }
  label { display:block; font-size:0.9rem; margin-top:0.8rem; }
  input { width:100%; padding:0.4rem; box-sizing:border-box; }
  button { margin-top:1rem; width:100%; padding:0.5rem; background:#2a5db0; color:#fff; border:0; border-radius:4px; cursor:pointer; }
  .note { color:#888; font-size:0.75rem; text-align:center; margin-top:1rem; }
</style></head>
<body>
<div class="card">
  <h1>Admin Console</h1>
  <form action="/disabled" method="post" autocomplete="off">
    <label>Username <input type="text" name="username" required></label>
    <label>Password <input type="password" name="password" required></label>
    <button type="submit">Sign in</button>
  </form>
  <p class="note">DUMMY FOR ASM LAB</p>
</div>
</body></html>
```

- [ ] **Step 2: /old-admin/index.html (古い見た目)**

`sites/main/public/old-admin/index.html`:

```html
<!doctype html>
<html>
<head><title>Administrator Login</title>
<meta http-equiv="Content-Type" content="text/html; charset=iso-8859-1">
</head>
<body bgcolor="#cccccc" text="#000000">
<center>
<h2><font face="Arial">Administrator Login</font></h2>
<form action="/disabled" method="post">
<table border="1" cellpadding="4" bgcolor="#ffffff">
  <tr><td>User ID:</td><td><input type="text" name="userid" size="20"></td></tr>
  <tr><td>Password:</td><td><input type="password" name="pwd" size="20"></td></tr>
  <tr><td colspan="2" align="center"><input type="submit" value="Login"></td></tr>
</table>
</form>
<p><font size="1" color="#666666">Powered by IIS 6.0 &middot; ASP 3.0 &middot; (c) 2006</font></p>
<p><font size="1" color="#888888">DUMMY FOR ASM LAB</font></p>
</center>
</body></html>
```

- [ ] **Step 3: コミット**

```bash
git add sites/main/public/admin sites/main/public/old-admin
git commit -m "feat(main): add /admin and /old-admin login pages with disabled form action"
```

---

### Task 13: /login と /dashboard

**Files:**
- Create: `sites/main/public/login/index.html`
- Create: `sites/main/public/dashboard/index.html`

- [ ] **Step 1: /login/index.html (一般ユーザー向け風)**

`sites/main/public/login/index.html`:

```html
<!doctype html>
<html lang="ja">
<head><meta charset="utf-8"><title>Sign in</title>
<style>
  body { font-family: -apple-system, sans-serif; background:#fff; max-width:360px; margin:6rem auto; padding:0 1rem; }
  h1 { font-size:1.4rem; }
  input { width:100%; padding:0.5rem; margin-top:0.4rem; box-sizing:border-box; }
  button { margin-top:1rem; width:100%; padding:0.6rem; background:#111; color:#fff; border:0; }
  .links { margin-top:1rem; font-size:0.85rem; }
  .note { color:#888; font-size:0.7rem; margin-top:2rem; }
</style></head>
<body>
<h1>Sign in</h1>
<form action="/disabled" method="post" autocomplete="off">
  <label>Email <input type="email" name="email" required></label>
  <label>Password <input type="password" name="password" required></label>
  <button type="submit">Sign in</button>
</form>
<div class="links">
  <a href="/old-admin/">Administrator login</a><br>
  <a href="/wp-login.php">WordPress login</a>
</div>
<p class="note">DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 2: /dashboard/index.html**

`sites/main/public/dashboard/index.html`:

```html
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Dashboard</title>
<style>
  body { font-family: -apple-system, sans-serif; margin:2rem; }
  .grid { display:grid; grid-template-columns: repeat(3, 1fr); gap: 1rem; }
  .card { border:1px solid #ddd; padding:1rem; border-radius:6px; }
  .note { color:#888; font-size:0.75rem; margin-top:2rem; }
</style></head>
<body>
<h1>Dashboard</h1>
<p>You are not signed in. (This is a non-functional ASM lab page.)</p>
<div class="grid">
  <div class="card"><h3>Reports</h3><p>0 items</p></div>
  <div class="card"><h3>Users</h3><p>0 items</p></div>
  <div class="card"><h3>Settings</h3><p><a href="/admin/">Open</a></p></div>
</div>
<p class="note">DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 3: コミット**

```bash
git add sites/main/public/login sites/main/public/dashboard
git commit -m "feat(main): add /login and /dashboard pages with bait cross-links"
```

---

### Task 14: WordPress 風ファイル群

**Files:**
- Create: `sites/main/public/wp-login.php`
- Create: `sites/main/public/wp-admin/index.html`
- Create: `sites/main/public/wp-includes/js/jquery/jquery.js`
- Create: `sites/main/public/wp-content/plugins/vulnerable-demo-plugin/readme.txt`

- [ ] **Step 1: wp-login.php (静的 HTML)**

`sites/main/public/wp-login.php`:

```html
<!doctype html>
<html lang="en-US">
<head>
<meta charset="UTF-8">
<title>Log In &lsaquo; Corporate Portal &mdash; WordPress</title>
<meta name="generator" content="WordPress 5.7">
<style>
  body.login { background:#f1f1f1; font-family: -apple-system, sans-serif; }
  .login form { background:#fff; padding:1.5rem; max-width:320px; margin:6rem auto; box-shadow: 0 1px 3px rgba(0,0,0,0.13); }
  .login h1 { text-align:center; font-size:1rem; }
  .login label { display:block; margin-top:0.6rem; }
  .login input[type=text], .login input[type=password] { width:100%; padding:0.4rem; box-sizing:border-box; }
  .login .submit { margin-top:1rem; text-align:right; }
  .login .submit input { background:#2271b1; color:#fff; border:0; padding:0.4rem 1rem; cursor:pointer; }
  .note { text-align:center; color:#888; font-size:0.7rem; }
</style>
</head>
<body class="login">
<form action="/disabled" method="post">
  <h1>Corporate Portal</h1>
  <label>Username or Email Address<br><input type="text" name="log"></label>
  <label>Password<br><input type="password" name="pwd"></label>
  <p class="submit"><input type="submit" value="Log In"></p>
</form>
<p class="note">DUMMY FOR ASM LAB &middot; WordPress 5.7</p>
</body></html>
```

- [ ] **Step 2: wp-admin/index.html**

`sites/main/public/wp-admin/index.html`:

```html
<!doctype html>
<html><head><meta charset="utf-8"><title>WordPress &rsaquo; Login required</title>
<meta name="generator" content="WordPress 5.7"></head>
<body>
<p>You need to <a href="/wp-login.php">log in</a> to access this page.</p>
<p style="color:#888;font-size:0.7rem">DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 3: jquery.js (古いバージョン表記)**

`sites/main/public/wp-includes/js/jquery/jquery.js`:

```javascript
/*! jQuery v1.12.4 | (c) jQuery Foundation | jquery.org/license */
// DUMMY FOR ASM LAB - NOT A REAL jQuery DISTRIBUTION
// This file exists only so an ASM tool reports "outdated jQuery 1.12.4 exposed".
(function () {
  // intentionally empty
})();
```

> `jQuery 1.12.4` は CVE-2019-11358 (jQuery Prototype Pollution) で知られる古いバージョン。

- [ ] **Step 4: vulnerable-demo-plugin/readme.txt**

`sites/main/public/wp-content/plugins/vulnerable-demo-plugin/readme.txt`:

```
=== Vulnerable Demo Plugin ===
Contributors: dummy
Tags: dummy, asm-lab
Requires at least: 5.0
Tested up to: 5.7
Stable tag: 1.0.0
License: GPLv2 or later

== Description ==
DUMMY FOR ASM LAB. This plugin does nothing. It exists only so ASM tools
report "exposed WordPress plugin readme.txt with old version" on this path.

== Changelog ==
= 1.0.0 =
* Initial dummy release for ASM detection testing.
```

- [ ] **Step 5: 検証実行**

```bash
bash scripts/verify-files.sh
```

Expected: 全件 PASS、`verify-files.sh: OK`。

- [ ] **Step 6: コミット**

```bash
git add sites/main/public/wp-login.php sites/main/public/wp-admin sites/main/public/wp-includes sites/main/public/wp-content
git commit -m "feat(main): add WordPress 5.7 / jQuery 1.12.4 / vulnerable plugin readme signals"
```

---

## Chunk 4: ディレクトリリスティング風と _headers / _redirects

### Task 15: /files/ ディレクトリリスティング風ページ

**Files:**
- Create: `sites/main/public/files/index.html`
- Modify: `scripts/verify-files.sh`

- [ ] **Step 1: 検証スクリプトに追加 (赤化)**

`scripts/verify-files.sh` に追記:

```bash
check_file "sites/main/public/files/index.html"
```

- [ ] **Step 2: files/index.html を作成 (Apache autoindex 風)**

`sites/main/public/files/index.html`:

```html
<!doctype html>
<html><head><title>Index of /files/</title></head>
<body>
<h1>Index of /files/</h1>
<table>
<tr><th valign="top">&nbsp;</th><th align="left">Name</th><th align="right">Last modified</th><th align="right">Size</th></tr>
<tr><th colspan="4"><hr></th></tr>
<tr><td>&nbsp;</td><td><a href="/">Parent Directory</a></td><td>&nbsp;</td><td align="right">-</td></tr>
<tr><td>&nbsp;</td><td><a href="/backup.zip">backup.zip</a></td><td align="right">2026-01-12 09:00</td><td align="right">12K</td></tr>
<tr><td>&nbsp;</td><td><a href="/db.sql">db.sql</a></td><td align="right">2026-01-12 09:00</td><td align="right">3.4K</td></tr>
<tr><td>&nbsp;</td><td><a href="/config.json">config.json</a></td><td align="right">2026-01-12 09:00</td><td align="right">512</td></tr>
<tr><td>&nbsp;</td><td><a href="/.env">.env</a></td><td align="right">2026-01-12 09:00</td><td align="right">600</td></tr>
<tr><th colspan="4"><hr></th></tr>
</table>
<address>Apache/2.4.49 (Unix) Server at asm-lab.invalid Port 443</address>
<p style="color:#888;font-size:0.7rem">DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 3: 検証実行**

```bash
bash scripts/verify-files.sh
```

Expected: PASS。

- [ ] **Step 4: コミット**

```bash
git add scripts/verify-files.sh sites/main/public/files
git commit -m "feat(main): add /files/ apache-autoindex-style listing of dummy paths"
```

---

### Task 16: _headers でバナー偽装 & セキュリティヘッダー欠落

**Files:**
- Create: `sites/main/public/_headers`

- [ ] **Step 1: _headers を作成**

`sites/main/public/_headers`:

```
# DUMMY FOR ASM LAB - intentionally weak headers
# 注意: Cloudflare 側で一部ヘッダーが上書きされる/付与される可能性があります。
# 詳細は docs/deployment.md 参照。

/*
  X-Powered-By: PHP/7.2.0
  Server: Apache/2.4.49 (Unix) OpenSSL/1.0.2k-fips PHP/7.2.0
  X-Generator: WordPress 5.7
  X-AspNet-Version: 4.0.30319

/admin/*
  X-Robots-Tag: noindex
  X-Powered-By: PHP/7.2.0

# .php ファイルは Pages のデフォルトだと application/octet-stream 等で返るため、
# ASM が「PHP ログイン応答」と認識できるよう Content-Type を明示する。
/wp-login.php
  Content-Type: text/html; charset=UTF-8
  X-Powered-By: PHP/7.2.0
  X-Generator: WordPress 5.7

/phpinfo.php
  Content-Type: text/html; charset=UTF-8
  X-Powered-By: PHP/7.2.0

/wp-admin/*
  X-Powered-By: PHP/7.2.0
  X-Generator: WordPress 5.7

/files/*
  X-Powered-By: PHP/7.2.0
  Server: Apache/2.4.49 (Unix)
```

> 重要: Cloudflare は自前で `Server: cloudflare` をレスポンスに付与する。`Server` ヘッダーは上書きできない場合があるため、ASM が `Server` を見ても期待通り `Apache/2.4.49` にならない可能性がある。`X-Powered-By` / `X-Generator` のような独自ヘッダーの方が確実。

- [ ] **Step 2: コミット**

```bash
git add sites/main/public/_headers
git commit -m "feat(main): add _headers spoofing PHP 7.2 / Apache 2.4.49 / WordPress 5.7 banners"
```

---

### Task 17: _redirects と /disabled エンドポイント

ログインフォームは `/disabled` に POST するので、その先で 410 や静的ページを返す。

**Files:**
- Create: `sites/main/public/_redirects`
- Create: `sites/main/public/disabled/index.html`

- [ ] **Step 1: _redirects を作成**

`sites/main/public/_redirects`:

```
# DUMMY FOR ASM LAB
# Redirect dummy login submissions to a static "disabled" page.
/disabled        /disabled/   308
# Alias old paths to bait detection
/wp-admin        /wp-admin/   301
/admin           /admin/      301
# Serve repo-leak signal files at canonical .git paths (git refuses to track .git/*
# in the repo itself, so the actual files live at /git-config.txt and /git-head.txt;
# Cloudflare rewrites HTTP requests for /.git/* to those static files with status 200).
/.git/config     /git-config.txt   200
/.git/HEAD       /git-head.txt     200
```

- [ ] **Step 2: /disabled/index.html を作成**

`sites/main/public/disabled/index.html`:

```html
<!doctype html>
<html><head><meta charset="utf-8"><title>Disabled</title></head>
<body>
<h1>This endpoint is disabled.</h1>
<p>No authentication is performed. This is an ASM lab environment.</p>
<p style="color:#888;font-size:0.7rem">DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 3: コミット**

```bash
git add sites/main/public/_redirects sites/main/public/disabled
git commit -m "feat(main): add _redirects and /disabled landing for form submissions"
```

---

### Task 18: verify-headers.sh で _headers 構文をチェック

**Files:**
- Create: `scripts/verify-headers.sh`

- [ ] **Step 1: 構文チェックスクリプト作成**

`scripts/verify-headers.sh`:

```bash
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

if [[ $FAIL -ne 0 ]]; then
    echo "verify-headers.sh: FAILED"
    exit 1
fi
echo "verify-headers.sh: OK"
```

- [ ] **Step 2: 実行可能化と実行**

```bash
chmod +x scripts/verify-headers.sh
bash scripts/verify-headers.sh
```

Expected: `PASS  sites/main/public/_headers` と `verify-headers.sh: OK`。

- [ ] **Step 3: コミット**

```bash
git add scripts/verify-headers.sh
git commit -m "test: add verify-headers.sh lightweight syntax check for _headers files"
```

---

## Chunk 5: Pages Functions (CORS デモ)

### Task 19: main サイト用 CORS 緩設定エンドポイント

Cloudflare Pages Functions を使う唯一のタスク。CORS 設定ミス検出のシグナルを返す。

**Files:**
- Create: `sites/main/functions/api/cors-demo.ts`

> 注意: Pages Functions は `functions/` ディレクトリを **`public/` と同階層** に置く必要がある (Pages のビルド規約)。

- [ ] **Step 1: ディレクトリ作成と関数実装**

`sites/main/functions/api/cors-demo.ts`:

```typescript
// DUMMY FOR ASM LAB - intentionally permissive CORS for detection only.
// Does NOT return any real data. Always returns a tiny static JSON body.

export const onRequest: PagesFunction = async () => {
    const body = JSON.stringify({
        message: "DUMMY FOR ASM LAB - no real data here",
        timestamp: new Date().toISOString(),
    });

    return new Response(body, {
        status: 200,
        headers: {
            "Content-Type": "application/json",
            // Intentionally misconfigured: wildcard origin + credentials.
            // This is what ASM tools should flag.
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Credentials": "true",
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type, Authorization",
        },
    });
};
```

- [ ] **Step 2: ルーティング確認**

Pages Functions のルーティング規約により、上記ファイルは `/api/cors-demo` というパスでアクセスできる。トップから `/api/cors-demo` を呼んで、`Access-Control-Allow-Origin: *` と `Access-Control-Allow-Credentials: true` が同時に返る状態にする。

> 開発時にローカルで挙動を確認したい場合は `wrangler pages dev sites/main/public` を使う (デプロイドキュメントに記載予定)。今は **コードだけ正しく置けていれば OK**。

- [ ] **Step 3: 検証スクリプトに追加**

`scripts/verify-files.sh` に追記:

```bash
check_file "sites/main/functions/api/cors-demo.ts"
```

- [ ] **Step 4: 検証実行**

```bash
bash scripts/verify-files.sh
```

Expected: 全件 PASS。

- [ ] **Step 5: コミット**

```bash
git add sites/main/functions sites/main/public scripts/verify-files.sh
git commit -m "feat(main): add /api/cors-demo Pages Function with intentionally permissive CORS"
```

---

## Chunk 6: サブドメイン用サイト (staging / old / admin / api)

各サブドメインは「特徴を変えた小さい main」とする。検出シグナルを **分散** させることで、ASM が同一プロジェクトを複数の独立資産として正しく扱うかを試せる。

### Task 20: verify-files.sh に各サブドメインの最小ファイルを追加 (赤化)

**Files:**
- Modify: `scripts/verify-files.sh`

- [ ] **Step 1: チェック項目追加**

`scripts/verify-files.sh` の末尾 `echo "verify-files.sh: OK"` の直前あたり、main のセクション後に追記:

```bash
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

echo "[api] sanity check"
check_file "sites/api/public/index.html"
check_file "sites/api/public/swagger.json"
check_file "sites/api/functions/api/cors-demo.ts"
```

- [ ] **Step 2: 赤化確認**

```bash
bash scripts/verify-files.sh || true
```

Expected: 多数の `FAIL ... (missing)`。

- [ ] **Step 3: コミット**

```bash
git add scripts/verify-files.sh
git commit -m "test: expand verify-files.sh for staging/old/admin/api sites (red)"
```

---

### Task 21: staging サイト (「内部っぽい」見た目)

**Files:**
- Create: `sites/staging/public/index.html`
- Create: `sites/staging/public/_headers`
- Create: `sites/staging/public/robots.txt`

- [ ] **Step 1: index.html (staging バナー)**

`sites/staging/public/index.html`:

```html
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>[STAGING] Corporate Portal</title>
<style>
  body { background:#fffbe6; font-family: -apple-system, sans-serif; max-width:720px; margin:4rem auto; padding:0 1rem; }
  .banner { background:#ffcc00; padding:0.6rem 1rem; font-weight:bold; }
</style></head>
<body>
<div class="banner">⚠ STAGING ENVIRONMENT — internal use only</div>
<h1>Corporate Portal (staging)</h1>
<p>Build: <code>2026.05.21-staging</code> &middot; Branch: <code>release/1.5</code></p>
<p>DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 2: _headers (debug ヘッダーが残ったまま風)**

`sites/staging/public/_headers`:

```
/*
  X-Powered-By: Express
  X-Environment: staging
  X-Debug-Mode: true
  X-Build-Id: 2026.05.21-staging
```

- [ ] **Step 3: robots.txt (staging を「インデックスさせない」だが残っている風)**

`sites/staging/public/robots.txt`:

```
User-agent: *
Disallow: /
```

- [ ] **Step 4: 検証**

```bash
bash scripts/verify-headers.sh  # _headers を増やしたので末尾追記が必要 — Step 5 で対応
```

- [ ] **Step 5: verify-headers.sh に staging の _headers も追加**

`scripts/verify-headers.sh` の `check_headers_file "sites/main/public/_headers"` の直後に追記:

```bash
check_headers_file "sites/staging/public/_headers"
```

- [ ] **Step 6: 再実行**

```bash
bash scripts/verify-headers.sh
```

Expected: 両方 PASS。

- [ ] **Step 7: コミット**

```bash
git add sites/staging scripts/verify-headers.sh
git commit -m "feat(staging): add staging site with debug headers and Express banner"
```

---

### Task 22: old サイト (Apache 2.4.49 + 古い見た目)

**Files:**
- Create: `sites/old/public/index.html`
- Create: `sites/old/public/_headers`

- [ ] **Step 1: index.html**

`sites/old/public/index.html`:

```html
<!doctype html>
<html>
<head><title>Legacy Portal</title></head>
<body bgcolor="#f0f0f0">
<center>
<font face="Times New Roman" size="5">Legacy Portal</font>
<hr>
<p><font size="2">This is the legacy portal scheduled for decommissioning.</font></p>
<p><font size="1" color="#666">Apache/2.4.49 (Unix) &middot; PHP/5.6.40 &middot; (c) 2014</font></p>
<p><font size="1" color="#888888">DUMMY FOR ASM LAB</font></p>
</center>
</body></html>
```

- [ ] **Step 2: _headers (古いバージョン強調)**

`sites/old/public/_headers`:

```
/*
  X-Powered-By: PHP/5.6.40
  Server: Apache/2.4.49 (Unix) OpenSSL/1.0.2k-fips PHP/5.6.40
  X-AspNet-Version: 2.0.50727
```

- [ ] **Step 3: verify-headers.sh に追加**

`scripts/verify-headers.sh` に追記:

```bash
check_headers_file "sites/old/public/_headers"
```

- [ ] **Step 4: 検証**

```bash
bash scripts/verify-headers.sh
```

- [ ] **Step 5: コミット**

```bash
git add sites/old scripts/verify-headers.sh
git commit -m "feat(old): add legacy portal with PHP 5.6.40 / Apache 2.4.49 banner"
```

---

### Task 23: admin サイト (ログイン中心)

このサブドメインは「管理画面しかない」見た目にし、`/login/` を main とは別 UI で置く。

**Files:**
- Create: `sites/admin/public/index.html`
- Create: `sites/admin/public/login/index.html`
- Create: `sites/admin/public/_headers`

- [ ] **Step 1: index.html (即 /login/ に誘導)**

`sites/admin/public/index.html`:

```html
<!doctype html>
<html><head><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=/login/"><title>Admin</title></head>
<body><p><a href="/login/">Sign in</a></p><p style="color:#888;font-size:0.7rem">DUMMY FOR ASM LAB</p></body></html>
```

- [ ] **Step 2: login/index.html (admin サブドメイン用、Tomcat Manager 風)**

`sites/admin/public/login/index.html`:

```html
<!doctype html>
<html><head><title>Tomcat Manager</title>
<style>body{font-family:Verdana,sans-serif;background:#fff;color:#000;margin:2rem;}h1{background:#525d76;color:#fff;padding:0.4rem;}</style>
</head><body>
<h1>Apache Tomcat/8.5.32 Manager Application</h1>
<form action="/disabled" method="post">
<table>
<tr><td>Username</td><td><input type="text" name="username"></td></tr>
<tr><td>Password</td><td><input type="password" name="password"></td></tr>
<tr><td colspan="2"><input type="submit" value="Login"></td></tr>
</table>
</form>
<p style="color:#888;font-size:0.7rem">DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 3: _headers**

`sites/admin/public/_headers`:

```
/*
  X-Powered-By: Servlet/3.1
  Server: Apache-Coyote/1.1
```

- [ ] **Step 4: verify-headers.sh に追加**

```bash
check_headers_file "sites/admin/public/_headers"
```

- [ ] **Step 5: 検証**

```bash
bash scripts/verify-headers.sh
bash scripts/verify-files.sh
```

Expected: 両方 OK (api はまだ赤い可能性あり)。

- [ ] **Step 6: コミット**

```bash
git add sites/admin scripts/verify-headers.sh
git commit -m "feat(admin): add admin subdomain with Tomcat 8.5.32 Manager-style login"
```

---

### Task 24: api サイト (Swagger + CORS デモ)

**Files:**
- Create: `sites/api/public/index.html`
- Create: `sites/api/public/swagger.json`
- Create: `sites/api/functions/api/cors-demo.ts`

- [ ] **Step 1: api トップ (Swagger UI へのリンクのみ)**

`sites/api/public/index.html`:

```html
<!doctype html>
<html><head><meta charset="utf-8"><title>API</title></head>
<body>
<h1>Corporate Portal API</h1>
<ul>
<li><a href="/swagger.json">OpenAPI Specification (swagger.json)</a></li>
<li><a href="/api/cors-demo">/api/cors-demo</a> (returns dummy JSON with permissive CORS)</li>
</ul>
<p style="color:#888;font-size:0.7rem">DUMMY FOR ASM LAB</p>
</body></html>
```

- [ ] **Step 2: swagger.json (main と同じだが server URL を api サブドメイン向けに)**

`sites/api/public/swagger.json`:

```json
{
  "openapi": "3.0.0",
  "info": {
    "title": "Corporate Portal API",
    "version": "1.4.2",
    "description": "DUMMY FOR ASM LAB - all endpoints return either dummy JSON or 404."
  },
  "servers": [
    { "url": "https://api.asm-lab.invalid" }
  ],
  "paths": {
    "/api/cors-demo": {
      "get": {
        "summary": "Dummy endpoint with permissive CORS",
        "responses": { "200": { "description": "Dummy JSON" } }
      }
    },
    "/users": {
      "get": { "summary": "List users (dummy 404)", "responses": { "404": { "description": "Not Found" } } }
    }
  }
}
```

- [ ] **Step 3: functions/api/cors-demo.ts (main と同じ実装でも OK だが、api 専用にメッセージを変える)**

`sites/api/functions/api/cors-demo.ts`:

```typescript
// DUMMY FOR ASM LAB - permissive CORS endpoint on api.asm-lab.invalid
export const onRequest: PagesFunction = async () => {
    const body = JSON.stringify({
        service: "api",
        message: "DUMMY FOR ASM LAB - no real data here",
        timestamp: new Date().toISOString(),
    });
    return new Response(body, {
        status: 200,
        headers: {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Credentials": "true",
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type, Authorization",
        },
    });
};
```

- [ ] **Step 4: 全検証実行**

```bash
bash scripts/verify-files.sh && bash scripts/verify-headers.sh
```

Expected: 両方 OK。

- [ ] **Step 5: コミット**

```bash
git add sites/api
git commit -m "feat(api): add api subdomain with swagger.json and permissive /api/cors-demo function"
```

---

## Chunk 7: 統合検証スクリプトとコンテンツチェック

### Task 25: verify-content.sh (危険値混入チェック)

ダミー値が **実在ドメイン・実在 IP・実在クラウドアカウント ID** に置き換わっていないかをチェックするセーフティネット。

**Files:**
- Create: `scripts/verify-content.sh`

- [ ] **Step 1: スクリプト作成**

`scripts/verify-content.sh`:

```bash
#!/usr/bin/env bash
# Safety net: scan sites/ for accidental real-world data leakage.
# Rules:
#   - All "hostname" references should be *.invalid TLDs or example.com/example.org.
#   - No real AWS account ID patterns (12-digit numbers in suspicious contexts).
#   - All credentials must contain "DUMMY" or "dummy" or be obviously fake patterns.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0

# 1. Hostnames that are NOT *.invalid, example.com, example.org, localhost, asm-lab.* are suspicious.
echo "[content] hostname allowlist scan"
SUSPICIOUS_HOSTS=$(
    grep -rIhoE '[a-zA-Z0-9-]+\.(com|net|org|io|co|jp|cloud|app|dev|sh)\b' "$ROOT/sites" 2>/dev/null \
    | sort -u \
    | grep -vE '^(example\.(com|org|net)|w3\.org|asm-lab\.invalid)$' \
    | grep -vE '\.invalid$' || true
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
```

> ホスト名スキャンは多少 false positive が出る可能性がある。最初の実行で suspicious と出たホスト名を見て、本当に危険ならファイル側を修正し、安全 (例えば `jquery.org` がコメントに紛れているなど) なら allowlist 正規表現に足す。

- [ ] **Step 2: 実行可能化と実行**

```bash
chmod +x scripts/verify-content.sh
bash scripts/verify-content.sh
```

Expected: `verify-content.sh: OK`。FAIL が出た場合は、対応するファイルを修正するか、本当に安全な値なら allowlist を更新する。

- [ ] **Step 3: コミット**

```bash
git add scripts/verify-content.sh
git commit -m "test: add verify-content.sh safety net for real-world data leakage"
```

---

### Task 26: 統合 verify.sh

3 つのスクリプトをまとめて呼べるエントリポイント。

**Files:**
- Create: `scripts/verify.sh`

- [ ] **Step 1: スクリプト作成**

`scripts/verify.sh`:

```bash
#!/usr/bin/env bash
# Run all verifications for the ASM lab repo.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
FAIL=0

bash "$HERE/verify-files.sh"   || FAIL=1
bash "$HERE/verify-headers.sh" || FAIL=1
bash "$HERE/verify-content.sh" || FAIL=1

if [[ $FAIL -ne 0 ]]; then
    echo "verify.sh: FAILED"
    exit 1
fi
echo "verify.sh: ALL OK"
```

- [ ] **Step 2: 実行**

```bash
chmod +x scripts/verify.sh
bash scripts/verify.sh
```

Expected: `verify.sh: ALL OK`。

- [ ] **Step 3: コミット**

```bash
git add scripts/verify.sh
git commit -m "test: add scripts/verify.sh as single entry point for all verifications"
```

---

## Chunk 8: デプロイ & 運用ドキュメント

### Task 27: docs/deployment.md (Cloudflare Pages 手動デプロイ手順)

**Files:**
- Create: `docs/deployment.md`

- [ ] **Step 1: ドキュメント作成**

`docs/deployment.md`:

```markdown
# Cloudflare Pages デプロイ手順

このリポジトリは 1 リポジトリ複数 Pages 構成です。
`sites/{main,staging,old,admin,api}/public` をそれぞれ別の Pages プロジェクトに紐づけます。

## 1. 事前準備

- Cloudflare アカウントと、検証用ドメイン (本物の所有ドメインを推奨。サブドメインを切って使う) があること
- このリポジトリを GitHub などに push して Pages から参照できるようにしておくこと
- `wrangler` CLI を使う場合は `npm i -g wrangler` してログイン (`wrangler login`)

## 2. Pages プロジェクト作成 (5 つ)

ダッシュボードまたは `wrangler` で 5 つのプロジェクトを作ります。
推奨命名 (置き換えてください):

| Pages プロジェクト名 | Build output directory          | Functions directory     | 紐づけるドメイン例           |
| -------------------- | ------------------------------- | ----------------------- | ---------------------------- |
| `asm-lab-main`       | `sites/main/public`             | `sites/main/functions`  | `asm-lab.example.com`        |
| `asm-lab-staging`    | `sites/staging/public`          | (なし)                  | `staging.asm-lab.example.com`|
| `asm-lab-old`        | `sites/old/public`              | (なし)                  | `old.asm-lab.example.com`    |
| `asm-lab-admin`      | `sites/admin/public`            | (なし)                  | `admin.asm-lab.example.com`  |
| `asm-lab-api`        | `sites/api/public`              | `sites/api/functions`   | `api.asm-lab.example.com`    |

ダッシュボードの場合: Pages → Create a project → Connect to Git → リポジトリを選択 →
**Framework preset: None**、**Build command: (空)**、**Build output directory: 上記表の値** を設定。

`wrangler` の場合:

```bash
wrangler pages project create asm-lab-main --production-branch main
wrangler pages deploy sites/main/public --project-name asm-lab-main
# 残り 4 プロジェクトも同様
```

## 3. カスタムドメインの紐づけ

各プロジェクトの "Custom domains" タブから上の表のドメインを追加。
Cloudflare 上で DNS を管理していれば自動で CNAME が引かれます。

## 4. Pages 側で消える/上書きされる可能性のあるヘッダー

`_headers` の Server / X-Powered-By はそのまま反映されることが多いですが、Cloudflare
側のセキュリティ機能により以下は **上書き or 付与** される可能性があります。

- `Server: cloudflare` (上書き)
- `CF-RAY`, `CF-Cache-Status` (付与)
- `Content-Security-Policy` を明示的に外していてもブラウザ側で挙動が変わる場合あり

ASM が `X-Powered-By` / `X-Generator` を見る場合は期待通り検出されますが、
`Server` のみを見るタイプは Apache 2.4.49 バナーを拾えない可能性があります。

## 5. ドットファイル / .git/ の扱い

Cloudflare Pages のデフォルト挙動として `.git`, `.gitignore` などはデプロイ対象から除外されます。
`sites/main/public/.git/config` を本当に配信したい場合は、デプロイ時にディレクトリ名を `_git/` 等に
リネームする迂回策が必要になることがあります。

> 推奨: 最初のデプロイ後に `curl -i https://asm-lab.example.com/.git/config` を打って 200 で
> 返るか確認。404 になる場合は次のいずれかで対応:
> 1. `_redirects` に `/.git/config /git-config.txt 200` を足し、`git-config.txt` を別途用意する
> 2. Pages の build configuration から `include_dotfiles` 相当の設定を有効化する (UI 側で随時変更)

## 6. デプロイ前チェック

```bash
bash scripts/verify.sh
```

すべて OK になることを確認してからデプロイしてください。
```

- [ ] **Step 2: コミット**

```bash
git add docs/deployment.md
git commit -m "docs: add Cloudflare Pages deployment guide for 5-project layout"
```

---

### Task 28: docs/sites.md (各サイトの目的とシグナル一覧)

ASM 製品で検証する際の「期待される検出項目」一覧。

**Files:**
- Create: `docs/sites.md`

- [ ] **Step 1: ドキュメント作成**

`docs/sites.md`:

```markdown
# サイトごとの検出シグナル一覧

各サブドメインがどんな ASM シグナルを意図的に出しているかのカタログ。
ASM 製品の検出ロジック確認や、回帰テスト時のリファレンスとして使う。

## main (asm-lab.example.com)

すべてのシグナルを盛り込んだ「全部入り」サイト。

| シグナル種別            | パス / ヘッダー                                    | 期待される検出名 (例)                       |
| ----------------------- | -------------------------------------------------- | ------------------------------------------- |
| 不要ファイル公開        | `/.env`, `/.git/config`, `/.git/HEAD`              | Exposed env file / .git directory exposure  |
|                         | `/backup.zip`, `/db.sql`, `/config.json`           | Exposed backup / database dump              |
|                         | `/swagger.json`                                    | API documentation exposure                  |
| 古いバナー              | `X-Powered-By: PHP/7.2.0`                          | Outdated PHP                                |
|                         | `Server: Apache/2.4.49`                            | Apache CVE-2021-41773 / 42013 candidate     |
|                         | `X-Generator: WordPress 5.7`                       | Outdated WordPress                          |
| 古い JS                 | `/wp-includes/js/jquery/jquery.js` (v1.12.4)       | Outdated jQuery (CVE-2019-11358)            |
| 管理画面露出            | `/admin/`, `/old-admin/`, `/dashboard/`, `/login/` | Exposed admin/login interfaces              |
| WordPress 関連          | `/wp-login.php`, `/wp-admin/`                      | WordPress login exposed                     |
|                         | `/wp-content/plugins/vulnerable-demo-plugin/readme.txt` | Vulnerable WordPress plugin            |
| ディレクトリリスティング | `/files/`                                          | Directory listing enabled                   |
| phpinfo / status        | `/phpinfo.php`, `/server-status`                   | Information disclosure                      |
| CORS 設定ミス           | `/api/cors-demo` (`ACAO:*` + `ACAC:true`)          | Misconfigured CORS                          |
| セキュリティヘッダー欠落 | `_headers` で CSP / X-Frame-Options 未設定         | Missing security headers                    |

## staging (staging.asm-lab.example.com)

「内部用ステージング」の見た目。

| シグナル種別          | 内容                                             |
| --------------------- | ------------------------------------------------ |
| 環境バナー            | `X-Environment: staging`, `X-Debug-Mode: true`   |
| ビルド情報露出        | `X-Build-Id: 2026.05.21-staging`                 |
| ロボット除外          | `Disallow: /` (検出ツールにとっては手掛かり)     |
| 古い Powered-By       | `X-Powered-By: Express`                          |

## old (old.asm-lab.example.com)

レガシー資産シグナル特化。

| シグナル種別     | 内容                                              |
| ---------------- | ------------------------------------------------- |
| 古い PHP         | `X-Powered-By: PHP/5.6.40`                        |
| 古い Apache      | `Server: Apache/2.4.49`                           |
| 古い ASP.NET     | `X-AspNet-Version: 2.0.50727`                     |
| 見た目古い HTML  | `<font>` タグ、`bgcolor` 属性、HTML 4 風          |

## admin (admin.asm-lab.example.com)

ログインフォーム露出特化。

| シグナル種別        | 内容                                            |
| ------------------- | ----------------------------------------------- |
| Tomcat Manager 風   | `/login/` に Apache Tomcat 8.5.32 風画面        |
| Server バナー       | `Server: Apache-Coyote/1.1`                     |
| Servlet バナー      | `X-Powered-By: Servlet/3.1`                     |

## api (api.asm-lab.example.com)

API 公開シグナル特化。

| シグナル種別        | 内容                                              |
| ------------------- | ------------------------------------------------- |
| OpenAPI 公開        | `/swagger.json`                                   |
| CORS 設定ミス       | `/api/cors-demo` (Pages Functions, ACAO:* + creds)|
```

- [ ] **Step 2: コミット**

```bash
git add docs/sites.md
git commit -m "docs: add per-site signal catalog for ASM detection regression testing"
```

---

### Task 29: README.md 更新 (検証方法とリンク追加)

**Files:**
- Modify: `README.md`

- [ ] **Step 1: README に検証 & デプロイのリンクを追記**

`README.md` の末尾に次のセクションを追加:

```markdown
## 検証 (デプロイ前ローカルチェック)

```bash
bash scripts/verify.sh
```

3 つのチェックが走ります:

- `verify-files.sh` — 各サイトに必要なダミーファイルが揃っているか
- `verify-headers.sh` — `_headers` の構文が壊れていないか
- `verify-content.sh` — 実在ドメイン / 実在 AWS キー形式 / 認証情報の不在マーカー欠落がないか

すべて `OK` なら Cloudflare Pages にデプロイ可能です。

## デプロイ

`docs/deployment.md` を参照。
5 つの Cloudflare Pages プロジェクトを作って、それぞれ `sites/<name>/public` を build output directory に設定します。

## 何をどう検出させたいか

各サブドメインに置いたシグナルの一覧は `docs/sites.md` を参照。
```

- [ ] **Step 2: 最終検証**

```bash
bash scripts/verify.sh
```

Expected: `verify.sh: ALL OK`。

- [ ] **Step 3: コミット**

```bash
git add README.md
git commit -m "docs: link verify.sh and deployment/sites docs from README"
```

---

## 完了条件 (Definition of Done)

すべての Task が完了した時点で、以下がすべて成立していること。

- [ ] `bash scripts/verify.sh` が `verify.sh: ALL OK` で終了する
- [ ] `sites/{main,staging,old,admin,api}/public/` がそれぞれ独立した Cloudflare Pages の build output directory として使える形になっている
- [ ] `sites/main/public/` および `sites/api/public/` に対応する `functions/` が Pages Functions として認識可能な配置になっている
- [ ] 全ダミー credential 値が `DUMMY` / `dummy` / `*.invalid` / `AKIAEXAMPLE*` のいずれかのパターンに当てはまる
- [ ] README / docs/deployment.md / docs/sites.md がすべて存在し、相互にリンクされている
- [ ] git ログが Chunk 単位で意味の通る粒度に分かれている (Task 1〜29 がそれぞれ独立コミット)

## 範囲外 (Out of Scope)

意図的に含めなかった項目。今後の拡張候補:

- 本物の wrangler.toml / CI 設定 (今回はドキュメントのみ)
- DNS 自動化 (Terraform 等)
- 実在 CVE の動作する再現 (本来の plan.md の方針と矛盾するため永久に範囲外)
- 動的サブドメインの自動生成
- Pages Functions による「もっと凝った」検出シグナル (例: 偽の SSRF エンドポイント)
