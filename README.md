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
