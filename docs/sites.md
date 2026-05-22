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
