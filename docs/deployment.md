# Cloudflare Pages デプロイ手順

このリポジトリは 1 リポジトリ複数 Pages 構成です。
`sites/{main,staging,old,admin,api}/public` をそれぞれ別の Pages プロジェクトに紐づけます。

## 1. 事前準備

> 💡 **ホスト名の表記について**: 本ドキュメントとサイト URL の例では `asm-lab.example.com` をプレースホルダとして使います (実運用では自分の所有ドメインに置き換える)。一方、リポジトリ内のダミーファイル (`.env` / `db.sql` / `swagger.json` など) では参照ホスト名として `asm-lab.invalid` (RFC 2606 予約 TLD) を使っています。前者は「あなたが Pages にデプロイする URL」、後者は「ダミーコンテンツ内の絶対に到達しない参照」を表す慣習です。`verify-content.sh` は `*.invalid` を許可リストに登録しています。

- Cloudflare アカウントと、検証用ドメイン (本物の所有ドメインを推奨。サブドメインを切って使う) があること
- このリポジトリを **GitHub に push** すること (Pages の Git 連携が参照します)
- (任意) ローカルプレビューしたい場合のみ `wrangler` CLI: `npm i -g wrangler` + `wrangler login`。デプロイ自体は GitHub 連携が担当するので `wrangler pages deploy` は通常不要です。

## 2. Pages プロジェクト作成 (5 つ) — GitHub 連携で作成

各サブドメインに 1 つずつ、計 5 つの Cloudflare Pages プロジェクトをダッシュボードから作ります。1 リポジトリを 5 プロジェクトが参照する構成です (build output directory だけが各プロジェクトで違う)。

推奨命名と紐づけ (好みで置き換えてください):

| Pages プロジェクト名 | Build output directory          | Functions directory     | 紐づけるドメイン例           |
| -------------------- | ------------------------------- | ----------------------- | ---------------------------- |
| `vuln-lab-main`       | `sites/main/public`             | `sites/main/functions`  | `asm-lab.example.com`        |
| `vuln-lab-staging`    | `sites/staging/public`          | (なし)                  | `staging.asm-lab.example.com`|
| `vuln-lab-old`        | `sites/old/public`              | (なし)                  | `old.asm-lab.example.com`    |
| `vuln-lab-admin`      | `sites/admin/public`            | (なし)                  | `admin.asm-lab.example.com`  |
| `vuln-lab-api`        | `sites/api/public`              | `sites/api/functions`   | `api.asm-lab.example.com`    |

**各プロジェクトの作成手順 (5 回繰り返し):**

1. Cloudflare ダッシュボード → **Workers & Pages** → **Create** → **Pages** タブ → **Connect to Git**
2. このリポジトリを選択
3. **Project name**: 上記表の値 (例: `vuln-lab-main`)
4. **Production branch**: `main` (or 運用ブランチ)
5. Build settings:
    - **Framework preset**: None
    - **Build command**: (空欄のまま)
    - **Build output directory**: 上記表の値 (例: `sites/main/public`)
    - **Root directory** (Advanced): 既定の `/` のまま
6. **Save and Deploy** で初回ビルドが走ります

> 💡 Functions ディレクトリ (`sites/main/functions`, `sites/api/functions`) は明示設定不要です。Pages は build output directory の **隣接** に `functions/` があれば自動検出します (`sites/<name>/public` と `sites/<name>/functions` のペア)。
>
> ⚠️ Root directory を `sites/main` 等に指定する案も考えられますが、その場合 `functions/` パスは `public/` の隣ではなく Root 直下扱いになるため検出経路が変わります。シンプルさのため Root は `/` のまま、Build output directory にフル相対パスを書く構成を推奨します。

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

`verify.sh` は 4 つのチェックを順に実行します:

- `verify-files.sh` — 各サイトに必要なダミーファイルが揃っているか
- `verify-headers.sh` — `_headers` の構文が壊れていないか (main / staging / old / admin)
- `verify-content.sh` — 実在ドメイン / 実在 AWS キー形式 / DUMMY マーカー欠落の混入チェック
- `verify-redirects.sh` — `action="/disabled"` フォームを持つサイトに `_redirects` ルールと `disabled/` 着地ページが揃っているか

## 7. デプロイ実行 (git push トリガー)

`verify.sh: ALL OK` を確認したら **`git push`** するだけです。Git 連携した 5 つの Pages プロジェクトすべてで自動的にビルドが走り、それぞれの build output directory が公開されます。

```bash
bash scripts/verify.sh   # ALL OK を確認
git push origin main     # 5 プロジェクトが並列でデプロイ開始
```

進捗確認: 各プロジェクトの **Deployments** タブに `Building` → `Success` と並びます。1 サイトあたり通常 30-60 秒。

### 個別 Re-deploy

シグナルファイルだけ変更してすべてのプロジェクトを再ビルドしたくない場合 (例: `sites/main/public/_headers` だけ更新) でも、Pages はリポジトリの変更を検知して **5 プロジェクトすべてを再ビルド** します (build output directory が違うだけで参照リポジトリは同一のため)。コストや実行時間が気になる場合のみ、対象プロジェクトの **Deployments** → **View details** → **Retry deployment** から個別操作してください。

### 動作確認 (デプロイ後 curl)

`asm-lab.example.com` の部分は実際にカスタムドメインで紐づけたホスト名に置き換えてください。

```bash
# main サイト: .git/config と .env が 200 で返るか
curl -i https://asm-lab.example.com/.git/config       # 200 + INI 形式
curl -i https://asm-lab.example.com/.env              # 200 + DUMMY env

# main サイト: CORS ミス設定が両ヘッダー揃って返るか
curl -i https://asm-lab.example.com/api/cors-demo \
     -H "Origin: https://evil.invalid"                # 200 + ACAO:* + ACAC:true

# staging サイト: debug ヘッダーが付与されているか
curl -i https://staging.asm-lab.example.com/          # 200 + X-Debug-Mode: true

# old サイト: 古い PHP/Apache バナーが付与されているか
curl -i https://old.asm-lab.example.com/              # X-Powered-By: PHP/5.6.40

# admin サイト: Tomcat 風 Server バナーが付与されているか
curl -i https://admin.asm-lab.example.com/            # Server: Apache-Coyote/1.1
```

### (任意) ローカルプレビュー

GitHub に push する前に手元でレンダリングを見たい場合のみ `wrangler` を使います。実際のデプロイは GitHub 連携が担当するので、ローカルでの `wrangler pages deploy` は不要です。

```bash
# main サイトのローカルプレビュー (Pages Functions も含めて)
wrangler pages dev sites/main/public --compatibility-date=2025-01-01

# api サイトのローカルプレビュー
wrangler pages dev sites/api/public --compatibility-date=2025-01-01
```
