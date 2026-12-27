---
name: flake-update-pr
description: nix flake update の結果を PR 化する。closure 差分から更新パッケージ一覧を生成し PR 本文に記載する。Use when running or reviewing a flake.lock update in this repository.
---

# flake update の PR 作成

`nix flake update` による `flake.lock` の更新を PR にするまでの手順。
**更新パッケージ一覧を PR 本文に記載することが必須**。lock の revision だけでは何が変わったか分からないため。

## 1. 更新内容の確認

```bash
git diff flake.lock
```

どの input が更新されたかを控える (input 名 / 旧 rev / 新 rev)。
`inputs.nixpkgs.follows` している input は lock に独自の変更が出ないため、PR 本文でその旨に触れる。

## 2. ブランチ作成

`main` にいる場合は必ずブランチを切る。

```bash
git checkout -b chore/flake-update-<YYYYMMDD>
```

## 3. ビルド検証

CI 任せにせず、ローカルで実行できるものは実行する。

```bash
nix flake check
# wsl-nixos (NixOS-WSL): カーネルを持たないので toplevel をビルドする。評価だけでは
# environment.systemPackages 側のビルド失敗を検出できない (PR #287 では python3 の doc 出力が
# 壊れていて、マージ後の switch で落ちた)。CI は system.path までで、toplevel は評価しかしない
nix build '.#nixosConfigurations.wsl-nixos.config.system.build.toplevel' --no-link --print-out-paths
nix build '.#nixosConfigurations.wsl-nixos.config.home-manager.users.nanasess.home.activationPackage' --no-link --print-out-paths
# k-2 (NixOS): 評価 + home-manager 部分。toplevel の丸ごとビルドは k-2 実機で行う
# (linux-t2 カーネルは cache.soopy.moe から取る。README「NixOS (k-2) の更新」のキャッシュ確認を先に)
nix eval --raw '.#nixosConfigurations.k-2.config.system.build.toplevel.drvPath'
# k-2 のシステムパッケージ一式 (カーネル / ファームウェアを含まないので wsl-nixos でもビルドできる)
nix build '.#nixosConfigurations.k-2.config.system.path' --no-link --print-out-paths
nix build '.#nixosConfigurations.k-2.config.home-manager.users.nanasess.home.activationPackage' --no-link
# k-2 の T2 パッチが新しい linux_6_18 に当たるか (パッチ適用 + make config のみで数分、KVM 不要)
nix build '.#nixosConfigurations.k-2.config.boot.kernelPackages.kernel.configfile' --no-link
```

**`kernel.configfile` が `Hunk #N FAILED` で落ちたら nixpkgs は上げない。**
upstream の nixos-hardware の `apple/t2/pkgs/linux-t2/stable.json` (T2 パッチ集) は nixpkgs の
`linux_6_18` の patch リリースに追従しておらず、nixpkgs を上げるとパッチが当たらなくなる
(nixos-hardware#2027)。nixos-hardware#1934 (2026-11-24 マージ) でカーネルのバージョンも
`stable.json` で固定されるようになったので起きにくいが、nixos-hardware が上がったときは同じ確認をする。
カーネルの drv は nixpkgs のツールチェーンにも依存するため、nixpkgs の rev によっては
cache.soopy.moe に無く自前ビルドになる。上記のキャッシュ確認は省略しない。
落ちたら原因になった input を戻す:
- **nixos-hardware を上げて落ちた** → apple/t2 はカーネルソースとパッチ集を `stable.json` でまとめて
  固定しているので、nixpkgs を据え置いても直らない。nixos-hardware を直前に成功した rev に戻す
  (`nix flake lock --override-input nixos-hardware github:NixOS/nixos-hardware/<前の rev>`)。
- **nixpkgs を上げて落ちた / キャッシュに無い** → `nix flake update home-manager` のように nixpkgs
  以外に絞るか、nixpkgs を現 rev に戻す
  (`nix flake update nixpkgs --override-input nixpkgs github:nixos/nixpkgs/<現 rev>`)。
実例: PR #202 で 6.18.46 → 6.18.54 に上がり `3001-applesmc-*.patch` が当たらず、PR #205 で戻した。

CI の build 対象 (`.github/workflows/check.yml` の `HM_TARGETS` / `NIXOS_HOSTS`) と `flake.nix` の
`nixosConfigurations` が一致しているとは限らない。**PR 本文に検証状況を書く前に workflow を読んで確認する**こと。

- 時間がかかるのでバックグラウンド実行を推奨。
- 対象は `x86_64-linux` のみ (macOS / wsl-gentoo / ubuntu の設定は削除済み)。両ホストの home-manager
  部分はどこでも検証できる。k-2 の toplevel (カーネル / ファームウェア) はキャッシュとホスト制約があるので実機で確認する。

### `nix flake check` が上流の破壊的変更で落ちた場合

`nix flake check` は**実行中のシステムに関係なく flake の全出力 (`nixosConfigurations` を含む) を評価する**。
そのため、あるホストが使えなくなったプラットフォームを参照していると Linux ランナー上でも失敗する。

過去の実例: nixpkgs 26.11 が x86_64-darwin のサポートを打ち切り、
`legacyPackages.x86_64-darwin` へのアクセス自体が throw するようになった (PR #122)。

```
error: Nixpkgs 26.11 has dropped support for x86_64-darwin.
… while evaluating the attribute 'legacyPackages.x86_64-darwin'
```

lock を戻して回避せず、**該当ホスト設定を整理するか別 input に固定するか**を判断すること。
実機で使っているかどうかはユーザーに確認する (CI の matrix に無い = 使っていない、とは限らない)。

### ビルド結果を Cachix に push する

PR を作る前に、ローカルでビルドした両ホストの home-manager 部分を `nanasess.cachix.org` に push する。
CI (`check.yml` の cachix-action) がそれを substituter から取るので、yaskkserv2 / xremap-gnome /
wakatime-cli 等を PR でソースからビルドし直さずに済む (#270 では build ジョブの約 7 分がこれだった)。
cachix は cache.nixos.org にあるパスを既定で除外するので、送るのは自前ビルド物だけ (1 回数十 MiB)。

```bash
CACHIX_AUTH_TOKEN="$(op read 'op://Personal/nanasess.cachenix.org-pat-home-manager/credential' </dev/null)" \
  cachix push nanasess \
  "$(nix build --no-link --print-out-paths '.#nixosConfigurations.wsl-nixos.config.home-manager.users.nanasess.home.activationPackage')" \
  "$(nix build --no-link --print-out-paths '.#nixosConfigurations.k-2.config.home-manager.users.nanasess.home.activationPackage')"
```

- k-2 の toplevel (linux-t2 カーネル、chatgpt 等) は CI がビルドしないので push しない (無料枠 5GB を圧迫する)。
- push できなくても PR は作ってよい。CI が自分でビルドして push する。
- PR 本文の Test plan に push したかを書き、CI のログで `from 'https://nanasess.cachix.org'` を確認する。

## 4. コミット

Conventional Commits + 日本語。本文に input の rev 変化を書く。

```
chore(deps): nix flake update (nixpkgs, home-manager)

- nixpkgs: <old> -> <new> (nixos-unstable)
- home-manager: <old> -> <new> (master)
```

## 5. 更新パッケージ一覧の生成 [必須]

新旧両方の `activationPackage` をビルドして `nix store diff-closures` で比較する。
比較対象は代表ホストとして wsl-nixos の home-manager 部分を使う。

```bash
# 旧 lock 側は main の worktree を一時的に作って評価する
git worktree add /tmp/hm-old main
OLD=$(nix build --no-link --print-out-paths \
  '/tmp/hm-old#nixosConfigurations.wsl-nixos.config.home-manager.users.nanasess.home.activationPackage')
NEW=$(nix build --no-link --print-out-paths \
  '.#nixosConfigurations.wsl-nixos.config.home-manager.users.nanasess.home.activationPackage')

# closure サイズの比較
nix path-info -Sh "$OLD" "$NEW"

# パッケージ差分 (ANSI 除去してファイルへ)
nix store diff-closures "$OLD" "$NEW" | sed -e 's/\x1b\[[0-9;]*m//g' > /tmp/diff-closures.txt

git worktree remove /tmp/hm-old
```

**落とし穴**: `nix store diff-closures ... | head -N` は SIGPIPE で出力が途中で切れる。
必ず全量をファイルへ書き出してから絞り込むこと。

### 宣言パッケージとの突き合わせ

差分は数百件になるため、`home.packages` で宣言しているパッケージを抜き出して表にする。

```bash
nix eval --raw '.#nixosConfigurations.wsl-nixos.config.home-manager.users.nanasess.home.packages' \
  --apply 'ps: builtins.concatStringsSep "\n" (map (p: p.name or "?") ps)' \
  | sed -E 's/-(unstable.*|[0-9].*)$//' | sort -u > /tmp/declared-names.txt

grep ' → ' /tmp/diff-closures.txt | grep -v '^python3' > /tmp/vchanges.txt
while read -r n; do grep -E "^${n}: " /tmp/vchanges.txt; done < /tmp/declared-names.txt | sort -u
```

### closure が大きく増えた場合

原因パッケージの参照経路を必ず特定して PR 本文に書く。

```bash
P=$(nix path-info -r "$NEW" | grep -E '<pkg>-<version>$' | head -1)
nix why-depends "$NEW" "$P"
```

上流由来かこのリポジトリの変更由来かを切り分け、対処するかどうかの判断材料を残す。

## 6. PR 本文

このリポジトリに PR テンプレートは無い。以下の構成で書く。

```markdown
## Summary
<input の rev 変化を表で>

## Changes
<変更ファイル>

## Test plan
<実行したコマンドと結果のチェックリスト。未検証項目は理由付きで未チェックのまま残す>

---

## 更新パッケージ一覧 (closure 差分)

<計測方法: 比較した store path と closure サイズ>

### 内訳
<バージョン変更 / 追加 / 削除 / サイズのみ の件数表>

### 宣言パッケージ (`home.packages`) のバージョン変更
<before / after の表>

### 注意点
<closure サイズの増減とその原因、why-depends の結果など>

<details>
<summary>closure 差分 全 N 件 (nix store diff-closures)</summary>

（全量をコードブロックで）

</details>
```

- **一覧は PR コメントではなく PR 本文に書く。** 後から履歴を追う際に本文だけで完結させるため。
- 全量リストは `<details>` で折りたたむ。GitHub の本文上限は 65536 文字なので、超える場合は `<details>` 内を「非 python の変更のみ」等に絞り、絞った旨を明記する。
- `python3.13-*` → `python3.14-*` のような系統移行は追加/削除の件数を押し上げる。まとめて 1 行で説明する。

## 7. PR 作成

```bash
gh pr create --base main --title "chore(deps): nix flake update (<inputs>)" --body-file <body.md>
```

本文が長いので `--body-file` を使う。作成後に本文を差し替える場合は `gh pr edit <n> --body-file <body.md>`。

**注意**: `gh` を scratchpad 等の git 管理外ディレクトリから実行するとリポジトリ解決に失敗する。
リポジトリルートで実行するか `--repo nanasess/home-manager` を付ける。
