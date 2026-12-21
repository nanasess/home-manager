---
name: onepassword-cli
description: 1Password CLI (op) でクレデンシャルを扱う作業の規約と落とし穴。op run / op read / op inject の使い分け、op item edit を非対話で使う方法、Service Account、1Password Terraform provider、社内 Business アカウントの vault 規約。Use when running op commands, adding op:// references, editing 1Password items, or writing Terraform/CI that reads 1Password.
---

# 1Password CLI の規約

クレデンシャル (API キー、トークン、本番 DB パスワード、SSH 秘密鍵等) は **1Password に集約し、復号値をファイルに残さない**。設定ファイルやテンプレートには `op://<vault>/<item>/<field>` の参照を埋め込み、実行時にだけ解決する。

## コマンドの使い分け

`op run` と `op read` はいずれもディスクに復号値を残さない安全な選択肢で、用途で選ぶ。`op inject` のみ最終手段。

- **`op run`** — テンプレート (`.env.tpl` 等) を介して複数の秘密をまとめて env に注入。継続的に使うコマンド (開発サーバー、デプロイスクリプト) や CI 向け。テンプレート整備が前提。
  ```bash
  op run --env-file=.env.tpl -- <command>
  ```
- **`op read`** — テンプレートを用意できない環境、レガシーシステム連携、単発で 1〜2 値だけ必要な場合の単発取得。
  ```bash
  TOKEN=$(op read 'op://vault/item/field') gh api ...
  ```
- **`op inject`** — 出力ファイルに復号値が残るため最終手段。ファイル経由でしか設定を受け取れないツールに限り、`.gitignore` 除外と実行後削除 (`shred -u`) を徹底する。

**避けるべきパターン:** 生クレデンシャルの `.env` 書き込み・ハードコード・ログへの echo (2025年5月レポートの Azure 認証情報露出事例)・`cat secret > file` 形式の上書き。

**例外 (平文許容):** ローカル開発 DB の漏洩リスクのない定数、Azure Vault 等に未対応のレガシーサーバーの接続情報。**例外運用時はコメントで理由を明記し、将来 Claude が「セキュリティ向上のため」と称して変更しないようにする**。

**補足:** CI/CD では Service Account トークン (`OP_SERVICE_ACCOUNT_TOKEN`) を使う。Docker は `-e` 渡しを優先。Item/フィールド名変更時は `grep -r 'op://'` で参照を一括更新する。

## 社内 (Business アカウント) の vault 構成と Service Account の運用

公開リポジトリにあるこのファイルには書かない。1Password の Business アカウントや Service Account、共通 vault を扱う作業の前に、次の secure note を読んで従う。

```bash
op read --account skirnir 'op://skirnir-common/claude-1password-conventions/notesPlain' </dev/null
```

## `op` を非対話で使うときの注意 (op 2.30 で確認)

- **`op item edit` は代入形式 (`'field=value'`) を使わない。** 非対話環境 (スクリプト / CI / Claude Code の Bash ツール) では標準入力を JSON テンプレートとして読むため、`</dev/null` 付きなら `invalid JSON provided` で失敗し、標準入力を継承すると EOF 待ちで止まる。JSON を標準入力で渡す。値はコマンドライン引数に書かず (`ps` / シェル履歴 / トランスクリプトに残る) 環境変数経由で jq に渡す:
  ```bash
  V="$(op read 'op://vault/item/field')" sh -c \
    'op item get <id> --format json | jq "(.fields[] | select(.label == \"x\")).value = env.V" | op item edit <id>'
  ```
  `op item get --format json` は秘匿フィールドの値も出力するので、パイプせずに実行しない。
- `while read` ループの中で `op` を呼ぶときは `</dev/null` を付ける (`op` がループの標準入力を読み込んでしまう)。
- Service Account のトークン item (`Service Account Auth Token: <name>`) はタイトルに `:` を含み、`op://` で `invalid character in secret reference` になる。item ID で参照する。

## 1Password Terraform provider

- セクション外のカスタムフィールドを読めない。カテゴリ組み込みのフィールド (`username` / `password` / `hostname` / `database` / `credential`) だけを直下に置き、カスタムフィールドはラベル `fields` の単一セクションに集約する (provider からは `section_map["fields"].field_map["<label>"]`)。`op://` 参照にはセクション名を書かない。
- `1Password/onepassword` 3.x は `OP_ACCOUNT` を `account` 設定として読むため、`service_account_token` と併用すると `Config conflict` で失敗する。home-manager がグローバルに `OP_ACCOUNT` を設定しているので、Service Account で動かす Terraform は `env -u OP_ACCOUNT terraform ...` で実行する (op CLI 自体は `OP_SERVICE_ACCOUNT_TOKEN` があれば `OP_ACCOUNT` を無視する)。
