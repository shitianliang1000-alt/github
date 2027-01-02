# 配るファイルに署名する

署名は「だれが作り、そのあと変わっていないか」を示すしるしです。鍵を GitHub に登録しておくと、`v0.2.0` のような
タグを付けたときに [release.yml](../.github/workflows/release.yml) が自動で署名します。

**鍵がない間は、署名なしのまま今までどおり公開されます。** Windows と macOS は別々なので、片方だけでも始められます。
逆に、鍵を登録したあとで署名に失敗したときは、署名なしで公開せずに止まります。

## 署名するもの

| | 署名するもの | しないもの |
|---|---|---|
| Windows | `osumium.exe`（x64・ARM64。`.zip` とインストーラの両方に入る）、インストーラ `osumium-windows-x64.exe`、アンインストーラ `uninstall.exe` | `install.ps1`：画面から読み込んで動かすので、署名は確かめられません |
| macOS | `Osumium.app`、`osumium-macos.dmg`。`.dmg` は Apple に確認してもらい（公証）、その結果を中に付けます | 中の Node.js：作っている人たちの署名がもう付いていて、Apple の条件も満たしています |

`osumium write` がはじめて使うときに取り込む AI（llama.cpp とモデル）は、ここからは配っていません。作っている人たちの所から
直接取り込み、チェックサムで確かめます。そのため、こちらの署名は付けられません。Windows の「スマート アプリ コントロール」が
オンのパソコンでは、署名のない llama.cpp が止められることがあるかもしれません（試していません）。

## どこに頼むか

2027 年 1 月 2 日に、それぞれのページで調べました。値段と条件は変わるので、申し込む前にもう一度見てください。

### macOS

選べるのは 1 つです。

| | |
|---|---|
| 頼む先 | [Apple Developer Program](https://developer.apple.com/support/enrollment/)（個人） |
| 費用 | 年 99 ドル。国によっては、その国のお金での値段になります。アプリから申し込むと自動で更新されます |
| 条件 | 住んでいる地域で成人であること、2 ファクタ認証、本名。[アプリで申し込む](https://developer.apple.com/jp/support/app-account/)ときは、運転免許証かパスポートなどの写真。できない国もあります |
| GitHub だけでできるか | できます。公証も GitHub の Mac で行います。[ふつうは 15 分以内](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)に終わります |
| 警告 | 「開発元を確かめられない」という警告はなくなり、「インターネットからダウンロードした」という確認だけになります |

### Windows

どれを選んでも、**署名しただけでは青い画面（SmartScreen）はすぐには消えません**。Microsoft は、
[はっきりした基準はないが、数週間と、数百回の問題のない導入が要ることがある](https://learn.microsoft.com/windows/apps/package-and-deploy/smartscreen-reputation)と
書いています。「不明な発行元」という表示は、署名した日からなくなります。同じ名前で署名を続けると、次の版にも信用が引き継がれやすくなります。

| 頼む先 | 費用 | 個人で使えるか | この PR のしくみで |
|---|---|---|---|
| [Certum Open Source Code Signing in the Cloud](https://shop.certum.eu/open-source-code-signing-on-simplysign.html) | 49 ユーロ。有効期間はページになく、証明書の上限は 459 日 | 使えます。[本人確認の書類、公共料金の請求書、あなたとのつながりが分かる公開中のプロジェクトのページ](https://support.certum.eu/en/code-signing-required-documents/)が要ります。国と年齢の条件は、ページに書かれていません | 使えます |
| [Azure Artifact Signing](https://learn.microsoft.com/azure/artifact-signing/quickstart) | [月 9.99 ドルくらい](https://learn.microsoft.com/windows/apps/package-and-deploy/code-signing-options) | **アメリカかカナダに住む人だけ**。日本は会社などの組織だけです。[有料の Azure と、住所の載った身分証](https://learn.microsoft.com/azure/artifact-signing/faq)が要ります。請求先の氏名と住所の情報が証明書に載ります | 使えます |
| [SSL.com の個人向け証明書](https://ssl.com/products/software-integrity/code-signing/iv/)と [eSigner](https://ssl.com/guide/esigner-pricing-for-code-signing/) | 年 129 ドルと、年 180 ドル | 使えます。国の条件は、ページに書かれていません | 使えます |
| [SignPath Foundation](https://signpath.org/terms) | 無料 | オープンソースだけ。プロジェクトの評判の審査があります。[星の数や外の記事が足りずに断られた](https://github.com/getdictus/dictus-desktop/issues/38)例があり、できたばかりの Osumium では通りにくそうです。本名は出ず、発行元は「SignPath Foundation」になります | 別の手順を足す必要があります |
| [Microsoft Store](https://learn.microsoft.com/windows/apps/package-and-deploy/code-signing-options)（MSIX） | 無料 | Store から入れる人には警告が出ません。今の `.exe` とは別の形のファイルを作り、審査を受けます。GitHub から `.exe` を入れる人には効きません | 別の作業です |
| ふつうの証明書（OV・EV） | OV は年 150〜300 ドル、EV は年 400 ドル以上 | 会社向けが中心です。EV でも、警告がすぐ消える利点は 2024 年になくなりました | サービスによります |

Certum の値段と条件は住む国で分かれておらず、いちばん安いので、まず Certum をおすすめします。アメリカに住んでいて、
住所の情報が載ってもよければ、Microsoft 自身のサービスである Azure も選べます。

### 申し込む前に知っておくこと

**証明書には本名が載り、ダウンロードした人はだれでも見られます。** Apple と Certum と SSL.com は氏名、Azure は氏名と住所の情報です。
Certum は氏名の前に「Open Source Developer」と付けます。ハンドルネームでは申し込めません。

## iPad のブラウザでの手順

Mac も Windows も要りません。途中で鍵を作る所だけ、ブラウザの中で動く Linux（GitHub Codespaces）を使います。

鍵とパスワードは、チャットにも、リポジトリのファイルにも書かないでください。入れる場所は GitHub の Secrets だけです。

### 1. GitHub に、鍵を入れる場所を作る

1. リポジトリの **Settings** → **Environments** → **New environment** を開き、名前を `signing` にします。
2. **Deployment branches and tags** を **Selected branches and tags** にして、2 つ足します。
   - ブランチ（Branch）`main`
   - タグ（Tag）`v*`

こうすると、ほかのブランチや PR から鍵を使うことはできません。このあとの「登録する」は、この画面の **Add environment secret** のことです。

### 2. macOS

1. App Store の「Apple Developer」アプリか [developer.apple.com](https://developer.apple.com/programs/enroll/) で、個人として申し込みます。本名で、最後まで同じ iPad で進めます。
2. リポジトリの **Code** → **Codespaces** → **Create codespace on main** を開き、下のターミナルで鍵と申請書を作ります。

   ```sh
   sh bootstrap/packages/macos/certificate.sh request
   cp ~/osumium-signing/osumium.certSigningRequest .
   ```

   左のファイルの一覧で `osumium.certSigningRequest` を長押しして **Download** を選びます。鍵は Codespace の中に残ります。
3. [Certificates](https://developer.apple.com/account/resources/certificates/list) の **＋** で **Developer ID Application** を選びます。中間証明書を聞かれたら **G2 Sub-CA** を選び、申請書を渡して、できた `.cer` をダウンロードします。
4. `.cer` を Codespace の画面に入れて（ファイルの一覧を長押しして **Upload**）、こう書きます。

   ```sh
   sh bootstrap/packages/macos/certificate.sh finish developerID_application.cer
   code ~/osumium-signing/MACOS_CERTIFICATE.txt ~/osumium-signing/MACOS_CERTIFICATE_PASSWORD.txt
   ```

   開いた 2 つのファイルの中身を、ファイルと同じ名前で登録します。
5. [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api) の **ユーザとアクセス** → **統合** → **App Store Connect API** → **チームキー** で、アクセスが **Developer** のキーを作ります。「個人のキー」では[公証ができません](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)。キーは 1 回しかダウンロードできません。

| 登録する名前 | 中身 |
|---|---|
| `MACOS_CERTIFICATE` | `MACOS_CERTIFICATE.txt` の中身 |
| `MACOS_CERTIFICATE_PASSWORD` | `MACOS_CERTIFICATE_PASSWORD.txt` の中身 |
| `APPLE_API_KEY` | ダウンロードした `AuthKey_….p8` の中身。`-----BEGIN` の行から `-----END` の行まで |
| `APPLE_API_KEY_ID` | キーの横に出る「キー ID」 |
| `APPLE_API_ISSUER` | 同じ画面の上に出る「Issuer ID」 |

`.cer` と `.p8` は Codespace の画面に入れて開くと、中身をコピーできます。（`.gitignore` にあるので、まちがえてコミットされることはありません。）

6. 登録が終わったら、その Codespace を消します。鍵も一緒に消えます。

### 3. Windows（Certum の場合）

1. [Certum の店](https://shop.certum.eu/open-source-code-signing-on-simplysign.html)で「Open Source Code Signing in the Cloud」を買い、画面のとおりに書類を出します。プロジェクトのページには `https://github.com/shitianliang1000-alt/osumium` を書きます。GitHub のプロフィールなどで、あなたのものだと分かるようにしておきます。
2. 証明書ができたら、鍵の置き場所（SimplySign）を使えるようにします。App Store の「Certum SimplySign」アプリを入れ、案内に出る QR コードを読み取る前に、画面を写真に撮っておきます（スクリーンショット）。
3. その QR コードの中に、自動で署名するための合い言葉が入っています。Codespace にスクリーンショットを入れて読み取ります。QR コードを読み取るサイトには渡さないでください。

   ```sh
   sudo apt-get update && sudo apt-get install -y zbar-tools
   zbarimg -q --raw スクリーンショット.png
   ```

   `otpauth://totp/…?secret=ABC…&…` と出ます。要るのは `secret=` のあと、`&` の前までです。

| 登録する名前 | 中身 |
|---|---|
| `WINDOWS_SIGN_STORETYPE` | `CERTUMCLOUD` |
| `WINDOWS_SIGN_STOREPASS` | `Certum のメールアドレス\|合い言葉`（間に縦棒。空白は入れない） |

4. スクリーンショットと Codespace を消します。この合い言葉があれば、だれでもあなたの名前で署名できます。もれたときは、QR コードを作り直してもらいます。

この自動化には [Jsign](https://ebourg.github.io/jsign/) を使います。Certum が作った道具ではありません。

### 3'. Windows（ほかのサービスの場合）

| 登録する名前 | Azure Artifact Signing | SSL.com eSigner |
|---|---|---|
| `WINDOWS_SIGN_STORETYPE` | `TRUSTEDSIGNING` | `ESIGNER` |
| `WINDOWS_SIGN_KEYSTORE` | `eus.codesigning.azure.net` のような場所の名前 | 要りません |
| `WINDOWS_SIGN_ALIAS` | `アカウント名/プロファイル名` | 資格情報の ID |
| `WINDOWS_SIGN_STOREPASS` | `テナントID\|クライアントID\|クライアントシークレット` | `ユーザー名\|パスワード` |
| `WINDOWS_SIGN_KEYPASS` | 要りません | TOTP の秘密の値 |

### 4. 公開する前に試す

リポジトリの **Actions** → **Release** → **Run workflow** で `main` を選んで動かします。本物の鍵で署名して、Windows と Mac で確かめる
所まで進み、公開はしません。全部緑になったら、次の版のタグを付けます。

はじめて署名した版を公開したら、[README.md](../README.md) と [README.en.md](../README.en.md) の「まだ開発元の署名がありません」の所も直します。
Release の説明文は、署名があるかどうかで自動で変わります。

## うまくいかないとき

- **`these must be set too: …`**：登録が足りません。続けて出る名前を足します。
- **`Apple has not accepted the disk image`**：続けて Apple の答えが出ます。Apple Developer Program の新しい規約に同意していないと止まることがあります。時間切れのときは、**Re-run failed jobs** でもう一度動かします。
- **`could not be signed`**：Windows の証明書の期限と、`WINDOWS_SIGN_STOREPASS` を見直します。
- **署名なしで公開したい**：`signing` から、その OS の分を全部消します。一部だけ残すと止まります。

## まだ確かめていないこと

本物の鍵がないので、Apple の公証、Certum・Azure・SSL.com での署名、時刻のしるしは、まだ動かしていません。Codespaces の
手順も、iPad の上では試していません。PR のたびに動くテストでは、その場で作った練習用の証明書で署名し、Windows と Mac が
署名を正しいと見るかまで確かめています。
