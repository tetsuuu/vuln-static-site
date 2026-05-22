# Cloudflare Pages デプロイ手順

このリポジトリは 1 リポジトリ複数 Pages 構成です。
`sites/{main,staging,old,admin,api}/public` をそれぞれ別の Pages プロジェクトに紐づけます。

## 1. 事前準備

> 💡 **ホスト名の表記について**: 本ドキュメントとサイト URL の例では `asm-lab.example.com` をプレースホルダとして使います (実運用では自分の所有ドメインに置き換える)。一方、リポジトリ内のダミーファイル (`.env` / `db.sql` / `swagger.json` など) では参照ホスト名として `asm-lab.invalid` (RFC 2606 予約 TLD) を使っています。前者は「あなたが Pages にデプロイする URL」、後者は「ダミーコンテンツ内の絶対に到達しない参照」を表す慣習です。`verify-content.sh` は `*.invalid` を許可リストに登録しています。

- Cloudflare アカウントと、検証用ドメイン (本物の所有ドメインを推奨。サブドメインを切って使う) があること
- このリポジトリを GitHub などに push して Pages から参照できるようにしておくこと
- `wrangler` CLI を使う場合は `npm i -g wrangler` してログイン (`wrangler login`)。本ドキュメントの `wrangler` コマンドは v3 系で検証。v4 以降は `pages` サブコマンドの仕様変更がある可能性があるため、現行版のドキュメント (https://developers.cloudflare.com/pages/) も併せて確認してください。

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

## 5. `.git/config` 露出シグナルの仕組み

git はパスに `.git/` を含むファイルをトラッキングしません (ハードコードされた安全機構)。
そのため、リポジトリ内では `sites/main/public/git-config.txt` / `git-head.txt` として保存し、
`_redirects` で HTTP パスを `/.git/config` / `/.git/HEAD` に書き換えています (status 200)。

デプロイ後の確認:

```bash
curl -i https://asm-lab.example.com/.git/config
# 200 OK + git config 形式のテキストが返ればシグナル成立
```

もし 404 になる場合は Pages の `_redirects` が反映されていない可能性があります。
Pages ダッシュボードの Deployments → 最新ビルドのログで `_redirects` が認識されているか確認してください。

## 6. デプロイ前チェック

```bash
bash scripts/verify.sh
```

すべて OK になることを確認してからデプロイしてください。

`verify.sh` は 3 つのチェックを順に実行します:

- `verify-files.sh` — 各サイトに必要なダミーファイルが揃っているか (33 ファイル)
- `verify-headers.sh` — `_headers` の構文が壊れていないか (4 サイト)
- `verify-content.sh` — 実在ドメイン / 実在 AWS キー形式 / DUMMY マーカー欠落の混入チェック

## 7. デプロイ実行

`verify.sh: ALL OK` を確認したら、5 つのプロジェクトそれぞれにデプロイします。

**ダッシュボード経由 (Git 連携あり):** リポジトリに push すれば自動でビルドが走ります。プロジェクト個別の "Re-deploy" ボタンでも実行可。

**`wrangler` 経由 (ローカルからの直接アップロード):**

```bash
wrangler pages deploy sites/main/public    --project-name asm-lab-main
wrangler pages deploy sites/staging/public --project-name asm-lab-staging
wrangler pages deploy sites/old/public     --project-name asm-lab-old
wrangler pages deploy sites/admin/public   --project-name asm-lab-admin
wrangler pages deploy sites/api/public     --project-name asm-lab-api
```

Pages Functions (`sites/main/functions/`, `sites/api/functions/`) は対応する `public/` のデプロイ時に Pages 側が自動で取り込みます (リポジトリ構成が `<project>/public` + `<project>/functions` だと検出される)。

**動作確認のオススメ:**

```bash
curl -i https://asm-lab.example.com/.git/config       # 200 + INI 形式
curl -i https://asm-lab.example.com/.env              # 200 + DUMMY env
curl -i https://asm-lab.example.com/api/cors-demo \
     -H "Origin: https://evil.invalid"                # 200 + ACAO:* + ACAC:true
curl -i https://staging.asm-lab.example.com/          # 200 + X-Debug-Mode: true
```

> ⚠️ ダッシュボードと `wrangler` を同時に使う必要はありません。Git 連携で運用する場合は `wrangler pages deploy` を実行する必要は通常ありません。
