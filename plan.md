以下の構成がよさそうです。

方針

本物の攻撃可能な脆弱性は置かない。
代わりに、ASMが検出しやすい「外形的な脆弱性シグナル」を置きます。

Cloudflare Pagesなら、_headers でレスポンスヘッダーを調整できます。_redirects でパスやリダイレクトも作れます。Pages Functionsを使えば軽い動的レスポンスも作れます。 ￼

推奨構成

asm-lab.example.com
├── /
│   └── 普通の静的HTML
├── /old-admin/
│   └── 管理画面っぽいページ
├── /login/
│   └── 古いUI風ログイン画面
├── /phpinfo.php
│   └── phpinfo風のダミーHTML
├── /server-status
│   └── Apache status風のダミーHTML
├── /.git/config
│   └── ダミーのGit設定ファイル
├── /.env
│   └── ダミー環境変数
├── /backup.zip
│   └── ダミー圧縮ファイル
├── /swagger.json
│   └── ダミーAPI仕様
├── /robots.txt
│   └── Disallow: /old-admin/
└── /security.txt

検出させたい項目

1. 不要ファイルの公開

ASMで検出されやすいです。

/.env
/.git/config
/backup.zip
/db.sql
/config.json

中身は必ずダミーにします。

例：

APP_ENV=production
DB_HOST=example.invalid
DB_USER=dummy_user
DB_PASSWORD=dummy_password_do_not_use
AWS_ACCESS_KEY_ID=AKIAEXAMPLE000000000
AWS_SECRET_ACCESS_KEY=dummy_secret_not_valid

実在するキー形式に寄せすぎると事故るので、値は明確に無効化してください。

2. セキュリティヘッダー不足

_headers であえて不足状態を作ります。

例：

/*
  X-Powered-By: Express
  Server: Apache/2.4.49
  X-Frame-Options: 
  Content-Security-Policy:

ただしCloudflare側で上書き・付与されるヘッダーもあります。
なので、ASMによっては意図通り見えない可能性があります。

3. 古いミドルウェア風のバナー

Server: Apache/2.4.49
X-Powered-By: PHP/7.2.0
X-Generator: WordPress 5.7

静的サイトなので実際にはApacheやPHPは動いていません。
でもASMの中にはヘッダーやHTMLメタ情報を見て検出するものがあります。

4. WordPress風の静的ファイル

/wp-login.php
/wp-admin/
/wp-content/plugins/old-plugin/readme.txt
/wp-includes/js/jquery/jquery.js

中身はダミーでOKです。

readme.txt にこう書きます。

=== Vulnerable Demo Plugin ===
Stable tag: 1.0.0
Requires at least: 5.0
Tested up to: 5.7

5. 管理画面露出

/admin/
/old-admin/
/dashboard/
/login/

ログイン機能は作らない方が安全です。
フォームだけ置いて、送信先は無効にします。

<form action="/disabled" method="post">

6. CORS設定ミス風

Pages Functionsを使うなら、特定パスだけ以下を返せます。

Access-Control-Allow-Origin: *
Access-Control-Allow-Credentials: true

これはASMが拾いやすいです。
ただし、実データは返さないようにします。

7. ディレクトリリスティング風

Cloudflare Pages自体で本物のディレクトリリスティングは出しづらいです。
なのでHTMLで再現します。

/files/
<h1>Index of /files/</h1>
<a href="backup.zip">backup.zip</a>
<a href="db.sql">db.sql</a>

ドメイン構成

asm-lab.example.com
staging.asm-lab.example.com
old.asm-lab.example.com
admin.asm-lab.example.com
api.asm-lab.example.com

Cloudflare PagesはカスタムドメインをPagesプロジェクトに紐づけられます。 ￼

ASMの観点では、サブドメインが複数ある方が検出確認しやすいです。

おすすめのリポジトリ構成

asm-vuln-static-site/
├── public/
│   ├── index.html
│   ├── robots.txt
│   ├── security.txt
│   ├── _headers
│   ├── _redirects
│   ├── .env
│   ├── .git/
│   │   └── config
│   ├── backup.zip
│   ├── db.sql
│   ├── phpinfo.php
│   ├── server-status
│   ├── swagger.json
│   ├── admin/
│   │   └── index.html
│   ├── old-admin/
│   │   └── index.html
│   ├── wp-login.php
│   └── wp-content/
│       └── plugins/
│           └── vulnerable-demo-plugin/
│               └── readme.txt
└── functions/
    └── api/
        └── cors-demo.ts

メリット

* 実害のある脆弱性を置かずにASM検証ができる
* 静的サイト中心なので運用が楽
* Cloudflare Pagesなので無料〜低コストで始めやすい
* サブドメイン、ヘッダー、公開ファイル、管理画面露出などを再現しやすい
* 検出ロジックのデモや回帰テストに使いやすい

デメリット

* 本物のRCEやSQLiは再現できない
* Cloudflareのヘッダーや挙動により、意図したバナーが出ない場合がある
* ASM製品によっては「静的な偽物」と判定して拾わない
* WAF/CDN配下なので、オリジン露出系の検証には向かない
* 実在CVEの再現には限界がある

注意点

/.env や backup.zip は、本物っぽくしすぎない方がいいです。

特に以下は避けるべきです。

実在ドメイン
実在メールアドレス
実在IP
実在クラウドアカウントID
実在APIキー形式
本物の認証情報
顧客名
社内名

結論

最初はこの4種類を置くのがよいです。

1. 管理画面露出
2. 不要ファイル公開
3. 古いOSS/ミドルウェア風バナー
4. セキュリティヘッダー不足

この構成なら、ASMの「外部公開資産の棚卸し」と「検出品質の確認」にかなり使いやすいです。
