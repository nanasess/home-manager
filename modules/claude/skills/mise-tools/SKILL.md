---
name: mise-tools
description: >-
  mise で管理しているツール (PHP / Azure CLI az / Terraform) が見つからない・動かないときの対処と、NixOS ホストで mise の PHP をソースビルドする devShell 手順。Use when php / az / terraform is missing or fails, when mise install fails with "buildconf: autoconf not found" or "missing system dependencies", or when a project needs a different tool version.
---

# mise で管理しているツール

PHP / Azure CLI (`az`) / Terraform は mise で管理していて、Nix からは外してある。見つからないときに pip / uv / `nix shell nixpkgs#…` / apt / 公式インストールスクリプト / zip の手動配置 / tfenv 等で別途入れない (どれが動いているか分からなくなる)。

## 対処の順序

1. `mise ls <tool>` で入っているか確認し、未インストールなら `mise install <tool>` (PHP だけは下記の devShell が要る)。
2. Claude Code の Bash は PATH がセッション開始時に固定されるので、入っていても PATH に無いことがある。そのときは `mise exec -- <cmd> ...` で実行する。
3. それでも動かなければ、自分で直そうとせず状況を報告して指示を待つ。

グローバルのバージョンは `~/.config/home-manager/home.nix` の `programs.mise.globalConfig.tools` で固定している。上げるときは `home.nix` を書き換えて PR にする (グローバル設定は home-manager 管理のシンボリックリンクなので、`mise use -g` / `mise upgrade` で書き換えない)。プロジェクトが別バージョンを要求する場合は、グローバル設定は書き換えず `mise exec <tool>@<ver> -- <cmd> ...` を使う。

| ツール | mise の名前 | Nix から外した理由 |
|---|---|---|
| PHP | `php` (ソースビルド) | NixOS に FHS のツールチェーンが無く、ビルド依存を devShell で渡す必要がある |
| Azure CLI | `pipx:azure-cli` | nixpkgs の `azure-cli` は依存の破損で評価ごと止まる (home-manager#231) |
| Terraform | `aqua:hashicorp/terraform` | unfree (BSL 1.1) で cache.nixos.org に無く、nixpkgs を上げるたびにソースビルドになる (home-manager#241) |

## PHP は NixOS ホスト (k-2 / wsl-nixos) では devShell の外では入らない

`mise run` / `mise exec` / `mise install` が `missing system dependencies` (`cc` / `make` / `autoconf` / `re2c` 等) の警告の後に `buildconf: autoconf not found` → `Failed to run buildconf` で止まるのは、要求バージョンが未インストールで自動インストールが devShell の外で走ったため (設定の不具合ではない)。`hostname` と `mise ls php` で状況を確かめ、次を `run_in_background` で実行してから (数分〜10 分) 元のコマンドを再実行する。`--profile` は GC root なので省略しない。

```bash
nix develop "$HOME/.config/home-manager#php-build" --profile ~/.local/state/nix/profiles/php-build \
  -c mise install php@<要求バージョン>
```

インストール後は `php -v` と `php -r 'echo ini_get("memory_limit"),"\n";'` (`512M` なら home-manager の conf.d が効いている) で確認する。インストール済みの PHP が `error while loading shared libraries` で起動しないときは GC でリンク先が消えているので、同じ devShell で `mise install php@<ver> --force` する。詳細は home-manager リポジトリの README「mise PHP のセットアップ」。
