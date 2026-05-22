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

## 新しいシグナルファイルを追加するときの規約

シグナル追加時に **同時に更新が必要なファイル** をパターン別にまとめます。これを忘れるとサイレントに ASM 信号品質が劣化します (例: 検出されない、HTTP 400 で返る、verify がパスするのに実態は壊れている)。

### 新しいログインフォーム / 管理画面を追加する場合

フォームの `action` は `/disabled` を指してください。その上で、対象サブドメインに以下が揃っているか確認:

1. `sites/<name>/public/_redirects` に `/disabled        /disabled/   308` ルール
2. `sites/<name>/public/disabled/index.html` (本物の認証は行わない旨を伝える着地ページ)
3. `scripts/verify-files.sh` の対応サイトブロックに `check_file "sites/<name>/public/disabled/index.html"`

例: `main` と `admin` サブドメインは既にこの三点セットを揃えています。`staging`/`old`/`api` にフォームを追加する場合は同じ追加が必要です。

### 新しい `.php` ファイルを追加する場合

Cloudflare Pages はデフォルトで `.php` を `application/x-httpd-php` や `application/octet-stream` として返すため、ASM がレスポンスを HTML として解釈しないことがあります。`sites/<name>/public/_headers` に `Content-Type: text/html; charset=UTF-8` ブロックを追加してください。既存例: `/wp-login.php`, `/phpinfo.php`。

### 拡張子のないファイルを追加する場合

`.php` と同じ理由で `Content-Type: text/html; charset=UTF-8` を `_headers` で明示。既存例: `/server-status`。

### 新しい認証情報 (credential) を含むファイルを追加する場合

1. ファイルに `DUMMY` または `dummy` を含むマーカーコメントを必ず入れる
2. `scripts/verify-content.sh` の `CRED_FILES=( ... )` 配列にパスを追加
3. ホスト名 / メール / API キー風文字列は必ず `*.invalid` / `AKIAEXAMPLE000000000` 等の無効パターンに

### 新しい外部 (本物ではない) ドメインを参照する場合

`verify-content.sh` のホスト名スキャンが `.invalid` 以外をすべて FAIL させます。許可リスト (`example.*` / `w3.org` / `jquery.org` 等) は手動で広げる方針 — false positive が出たら個別に評価し、本当に安全 (コメント / ライセンス銘記 / 仕様参照) なら正規表現に追加。

### security.txt の `Canonical` について

`sites/main/public/security.txt` の `Canonical:` フィールドは `https://asm-lab.invalid/security.txt` を指しています。実運用では Canonical はサーブされている URL と一致するべき (RFC 9116) ですが、本ラボでは「ダミーコンテンツ内の参照は `*.invalid`」という規約を優先しています。ASM スキャナによってはこの不一致を追加シグナルとして拾うことがあり、それは設計上の意図です。実 URL に合わせたい場合は `Canonical:` の行のみを置き換えてください。
