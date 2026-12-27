# home-manager

Nix Flake ベースの [Home Manager](https://github.com/nix-community/home-manager) 設定リポジトリ。
WSL2 (NixOS-WSL) と NixOS (T2 Mac) の環境を1リポジトリで宣言的に管理する。

## 対応ホスト

| ホスト名 | OS | 適用方法 | 設定ファイル |
|---------|-----|---------|------------|
| `k-2` | NixOS (Intel MacBook Pro 2020, T2) | `nixos-rebuild switch` (home-manager は NixOS モジュール) | `hosts/k-2/` |
| `wsl-nixos` | WSL2 NixOS ([NixOS-WSL](https://github.com/nix-community/NixOS-WSL)) | `nixos-rebuild switch` (home-manager は NixOS モジュール) | `hosts/wsl-nixos/` |

k-2 は Ubuntu から移行した (issue #151)。T2 固有の事情 (linux-t2 カーネル、ファームウェア、
ESP と GRUB) とインストール手順は [docs/nixos-t2.md](docs/nixos-t2.md) にまとめてある。
wsl-nixos は wsl-gentoo から移行した (issue #183)。WSL 固有の home-manager 設定は `modules/wsl` にある。
wsl-gentoo と ubuntu の standalone home-manager 設定は issue #183 で撤去した。

## セットアップ

### 前提条件

- k-2 / wsl-nixos: NixOS 本体。home-manager は `flake.nix` の `nixosConfigurations` に組み込まれているので
  standalone の `home-manager` コマンドは使わない (入っていない)

### 初回適用

```bash
# リポジトリをクローン
git clone https://github.com/nanasess/home-manager.git ~/.config/home-manager
cd ~/.config/home-manager

# 設定を適用（ホスト名は環境に合わせて変更）
sudo nixos-rebuild switch --flake '.#k-2'    # NixOS (home-manager も同時に適用)
sudo nixos-rebuild switch --flake '.#wsl-nixos'
```

k-2 の初回インストール (パーティション作成、`nixos-install`、NVRAM の整理) は
[docs/nixos-t2.md](docs/nixos-t2.md) のランブックに従う。

### NixOS-WSL (wsl-nixos) の初回導入

公式の `nixos.wsl` (既定ユーザー `nixos`) ではなく、この flake の設定を焼き込んだ tarball を
作って導入する。最初から `nanasess` で起動し、home-manager も適用済みの状態になる。
Nix が動く既存の WSL ディストリ (作り直すときは wsl-nixos 自身) で作る。

```bash
# 1. tarball を作る (root が必要。出力先は Windows 側から見える場所)
sudo nix run '.#nixosConfigurations.wsl-nixos.config.system.build.tarballBuilder' -- \
  /mnt/c/Users/nanasess/Downloads/nixos.wsl
```

```powershell
# 2. Windows 側で導入 (ディストリ名は NixOS)。既存ディストリはそのまま残る
wsl --install --from-file $env:USERPROFILE\Downloads\nixos.wsl --name NixOS

# 3. sudo 用のパスワードを設定 (wheelNeedsPassword = true。root は wsl -u root で入れる)
wsl -d NixOS -u root passwd nanasess
```

導入後は `~/.config/home-manager` を clone し、`sudo nixos-rebuild switch --flake '.#wsl-nixos'` で更新する。
Docker Desktop は Settings > Resources > WSL integration で NixOS を有効にする。
問題があれば `wsl --set-default` で既存ディストリに戻し、`wsl --unregister NixOS` で作り直せる。ただし、unregister はディストリのファイルと設定を完全に削除するため、必要なデータは事前にバックアップする（例: `wsl --export NixOS NixOS-backup.tar`）。

### SKK 辞書サーバ (yaskkserv2) のセットアップ（全ホスト共通）

Emacs (nskk) の辞書本体を skkserv (yaskkserv2) に逃がし、nskk が全辞書を起動時にトライ索引へ全件展開することで full GC が 20-50 秒かかる問題を回避します。サーバは `modules/yaskkserv2.nix` が **systemd ユーザーサービス**として管理します（`/etc` も sudo も OpenRC も不要）。

バイナリ (`yaskkserv2` / `yaskkserv2_make_dictionary`) は nixpkgs に無いため `pkgs/yaskkserv2.nix` で **Nix ビルド**し、全ホストで同一バイナリを共有します。配信辞書はユーザーパス `~/.local/share/yaskkserv2/all` に置くため、セットアップは **すべて sudo 不要**です。

```bash
# 1. バイナリ導入 + 設定生成 + ユーザーサービス起動 (home-manager も同時に適用)
#    （<host> は k-2 または wsl-nixos）
sudo nixos-rebuild switch --flake '.#<host>'

# 2. 配信辞書を SKK-JISYO.all.utf8 からビルド（初回 + 辞書更新時のみ再実行）
#    yaskkserv2_make_dictionary は上記で /etc/profiles/per-user/nanasess/bin に入る
mkdir -p ~/.local/share/yaskkserv2
yaskkserv2_make_dictionary \
  --dictionary-filename ~/.local/share/yaskkserv2/all \
  --utf8 "$HOME/OneDrive - Skirnir Inc/emacs/ddskk/SKK-JISYO.all.utf8"

# 3. 辞書生成後にサービスを再起動して読み込ませる
systemctl --user restart yaskkserv2

# 4. 稼働確認
systemctl --user status yaskkserv2

# 5. 変換動作確認（UTF-8 ワイヤ。1/愛/相/... が返れば OK。nc 不要）
python3 -c 'import socket; s=socket.create_connection(("127.0.0.1",1178),2); s.sendall("1あい ".encode()); print(s.recv(8192).decode("utf-8","replace"))'
```

設定 (`modules/yaskkserv2.nix`) を変更したら `nixos-rebuild switch` で自動反映されます（手動再起動が要る場合は `systemctl --user restart yaskkserv2`）。`listen-address = 127.0.0.1`（LAN へ露出しない）ですが、WSL2 では localhostForwarding 経由で Windows からも `localhost:1178` で接続できます。

辞書の元ファイルは OneDrive 上にあるため、辞書が無い間は skkserv が即終了し ibus-skk / nskk とも漢字変換ができない。k-2 初回セットアップでの OneDrive 認可と辞書ビルドの順序は [docs/nixos-t2.md](docs/nixos-t2.md)「起動後」参照。

### mise PHP のセットアップ

mise の php プラグイン (`jdx/vfox-php`) は PHP をソースからビルドする。NixOS (k-2 / wsl-nixos) には
FHS 前提のツールチェーンが無いので、ビルド依存は `nix develop .#php-build` (`shells/php-build.nix`) の
devShell 経由で入れる。

```bash
# PHP インストール (k-2 / wsl-nixos)。--profile で GC root を作り、リンク先ライブラリが
# nix-collect-garbage で消えないようにする (RPATH に /nix/store が焼き込まれる)
nix develop '.#php-build' --profile ~/.local/state/nix/profiles/php-build \
  -c mise install php@8.5

# カスタム設定（memory_limit 等）は home.nix の xdg.configFile."php/conf.d/*.ini" で管理する。
# PHP_INI_SCAN_DIR=":~/.config/php/conf.d" で install 先の conf.d の後に読まれるため、
# install 先 conf.d に同じ設定を書いても上書きされる (同一ディレクトリ内はファイル名の辞書順)

# PECL 拡張の追加 (k-2 では devShell 内で実行する)
pecl install redis
echo "extension=redis.so" > ~/.local/share/mise/installs/php/8.5.9/conf.d/redis.ini

# 確認
php -m | grep redis
php -r 'echo ini_get("memory_limit")."\n";'
```

k-2 の注意点:

- `flake.lock` 更新でライブラリが変わっても、プロファイルの古い世代が残っている間は
  既存の PHP は動く。`nix profile wipe-history --profile ~/.local/state/nix/profiles/php-build`
  や `nix-collect-garbage -d` の後に `error while loading shared libraries` が出たら
  `mise install php@8.5 --force` で再ビルドする。
- gettext / readline / gmp は `configure` が `/usr` 直下しか探さないため、devShell が
  `PHP_EXTRA_CONFIGURE_OPTIONS` でストアパスを渡している (詳細は `shells/php-build.nix`)。
- PHP 8.3 以前は pdo_pgsql の `configure` が `pg_config` を PATH から探さず
  「Cannot find libpq-fe.h」で止まるため、同じく `--with-pdo-pgsql=<pg_config のストアパス>` を渡している。

### Azure CLI のセットアップ（全ホスト共通）

Azure CLI は Nix ではなく mise の `pipx:azure-cli` (uv tool で PyPI の wheel を venv に入れる) で
管理する。バージョンは `home.nix` の `programs.mise.globalConfig.tools` で固定しており、
home-manager の適用だけではインストールされない。初回とバージョンを上げた後に実行する:

```bash
# home.nix で固定したバージョンを入れる
mise install pipx:azure-cli

# 確認 (新しいシェルで。既存のシェルは PATH が古いままなので mise exec -- az version)
az version
```

`with` などのオプションを変えたときは、既存の venv に反映されないので
`mise install --force pipx:azure-cli` で作り直す。

### Terraform のセットアップ（全ホスト共通）

Terraform は Nix ではなく mise の `aqua:hashicorp/terraform` (releases.hashicorp.com の公式 zip を
`SHA256SUMS` で検証して入れる) で管理する。nixpkgs の terraform は unfree (BSL 1.1) で
cache.nixos.org に無く、nixpkgs を上げるたびにソースビルドになるため。バージョンは `home.nix` の
`programs.mise.globalConfig.tools` で固定しており、home-manager の適用だけではインストールされない。
初回とバージョンを上げた後に実行する:

```bash
# home.nix で固定したバージョンを入れる
mise install aqua:hashicorp/terraform

# 確認 (新しいシェルで。既存のシェルは PATH が古いままなので mise exec -- terraform version)
terraform version
```

### ホスト別 ssh 設定のセットアップ（全ホスト共通）

ホスト別の ssh 設定 (`Host` / `HostName` / `User` 等) は private リポジトリ
`nanasess/ssh_conf.d` で管理し、`~/.ssh/config` の `Include ~/.ssh/conf.d/*.conf` で読む。
home-manager の適用では入らないので、ホストごとに 1 回 clone する (未 clone だと
`nixos-rebuild switch` の home-manager activation が警告を出す):

```bash
git clone git@github.com:nanasess/ssh_conf.d.git ~/.ssh/conf.d
```

接続トラブルの切り分けと棚卸しの手順は [docs/ssh-conf-d.md](docs/ssh-conf-d.md)。

### 自作 CLI (worktree / explorer-open) のセットアップ

コマンドと Claude Code の Skill は、`~/git-repos` の clone への symlink として配置される。
ホストごとに 1 回 clone する (未 clone だと activation が警告を出す)。以後の改修は switch なしで反映される:

```bash
git clone --recurse-submodules https://github.com/nanasess/git-worktree-manager.git ~/git-repos/git-worktree-manager
git clone https://github.com/nanasess/explorer-open.git ~/git-repos/explorer-open   # WSL ホストのみ
```

## ディレクトリ構成

```text
flake.nix              -- エントリポイント（inputs、nixosConfigurations、packages、devShells）
home.nix               -- 全ホスト共通設定（パッケージ、git、direnv、環境変数）
hosts/
  k-2/                 -- NixOS (Intel MacBook Pro 2020, T2)。Ubuntu から移行 (docs/nixos-t2.md)
    configuration.nix  -- システム設定（apple-t2、GRUB、GNOME、NetworkManager、usbmuxd、1Password、ibus、nix.settings）
    hardware-configuration.nix -- ディスク (LABEL 参照) / カーネルモジュール
    home.nix           -- ユーザー環境
    scripts/backup-before-install.sh -- インストール前の退避
  wsl-nixos/           -- NixOS-WSL。wsl-gentoo から移行 (issue #183)
    configuration.nix  -- システム設定（NixOS-WSL の wsl.*、Docker Desktop 統合、sudo、Chrome、plocate）
    home.nix           -- ユーザー環境（WSL 共通は modules/wsl、op は /run/wrappers/bin/op）
modules/
  zsh/                 -- Zsh（プラグイン、エイリアス、補完、1Password 連携、Powerlevel10k）
  emacs/               -- Emacs（elpaca でパッケージ管理。init.el / early-init.el / elpaca.lock / init.d / site-lisp）
  ghostty/             -- Ghostty 共有設定（Linux native / noctty / Windows port を同一 attrset から生成）
  claude/              -- Claude Code のユーザー設定（CLAUDE.md、PreToolUse hook）
  wakatime/            -- WakaTime CLI（API キーは 1Password から実行時に解決）
  nixos/common.nix     -- NixOS ホスト共通のシステム設定（zsh、nix-ld + Playwright / mise の dotnet (ICU) 用ライブラリ、1Password、Chrome の 1Password 拡張）
  wsl/                 -- WSL ホスト（Windows 側への noctty / Ghostty 設定・UDEV Gothic・Mackerel・AutoHotkey のコピー、op / wl-paste シム、gpg-agent、WSLg）
  mackerel/            -- LibreHardwareMonitor → Mackerel カスタムメトリック（modules/wsl が Windows 側へ配置）
  autohotkey/          -- Windows 全体の Emacs 風キー割り当て（AutoHotkey v2。modules/wsl が Startup フォルダへ配置、docs/autohotkey.md）
  bluetooth-audio/     -- WirePlumber の HFP 自動切替無効化 + pavucontrol（GNOME ホスト共通）
  ibus-skk/            -- ibus-skk の辞書設定 (dconf)。エンジン登録は hosts/k-2/configuration.nix
  walker/              -- Walker / Elephant ランチャー（GNOME ホスト共通）
  xremap/              -- キーリマッパー（Chrome のタブ移動を Ctrl+H / Ctrl+L に。GNOME ホスト共通）
  onedrive.nix         -- OneDrive クライアント（systemd ユーザーサービス）
  yaskkserv2.nix       -- SKK 辞書サーバ（systemd ユーザーサービス。全ホスト共通）
pkgs/
  yaskkserv2.nix       -- yaskkserv2 の自作 derivation（nixpkgs 未収録）
  ibus-skk.nix         -- ibus-skk 1.4.4 の自作 derivation（nixpkgs 未収録 + Debian は 1.4.3 で停滞）
  mew.nix              -- Mew (Emacs メーラ) の外部コマンド（elisp は elpaca。docs/mew.md）
shells/
  php-build.nix        -- mise php プラグイン (ソースビルド) 用 devShell（NixOS 用）
docs/                  -- 領域別の詳細ドキュメント（EAW 文字幅、Bluetooth、ibus-skk、xremap、NixOS T2 等）
.claude/skills/
  flake-update-pr/     -- nix flake update を PR 化する手順（更新パッケージ一覧の生成を含む）
.github/workflows/
  check.yml            -- CI（flake check、各ホストのビルド、NixOS 評価、Emacs batch test）
```

## パッケージ更新手順

### Nix パッケージの更新 (flake.lock)

`flake.lock` は全ホスト共通。更新は 1 度で済み、各ホストで適用する。
PR 化するときは `flake-update-pr` Skill (`.claude/skills/flake-update-pr/`) を使う
(closure 差分から更新パッケージ一覧を生成して PR 本文に載せる)。

```bash
# 1. flake.lock を更新（nixpkgs, home-manager, nixos-hardware, nixos-wsl の全 inputs を最新化）
nix flake update

# 2. ビルドして問題がないか確認（ドライラン）
nixos-rebuild dry-build --flake '.#wsl-nixos'         # sudo 不要
nixos-rebuild dry-build --flake '.#k-2'               # k-2 (sudo 不要)

# 3. 設定を適用
sudo nixos-rebuild switch --flake '.#wsl-nixos'
sudo nixos-rebuild switch --flake '.#k-2'             # k-2 (下記「NixOS (k-2) の更新」)

# 4. 変更をコミット
git add flake.lock
git commit -m "chore(deps): nix flake update"
```

特定の input のみ更新する場合:

```bash
nix flake update nixpkgs
nix flake update home-manager
nix flake update nixos-hardware   # k-2 の linux-t2 カーネル / ファームウェア
```

### NixOS (k-2) の更新

k-2 では **システムと home-manager を `nixos-rebuild` が一括で適用する**。standalone の
`home-manager switch` は使わない (コマンド自体入っていない)。手順は `flake.lock` の更新 →
ビルド確認 → `switch` → (カーネルが変わっていれば) 再起動。

```bash
cd ~/.config/home-manager

# 1. flake.lock を更新 (上記)。nixpkgs は nixos-unstable を追従している
nix flake update

# 2. 何がビルド / 取得されるかを確認 (実ビルドはしない)
#    「will be built」に linux-t2 が出たら止める (下記「カーネルのキャッシュ」)
nix build --dry-run '.#nixosConfigurations.k-2.config.system.build.toplevel'

# 3. 先にビルドして現行世代との差分を見る (任意。switch が何を変えるか把握できる)
nix build '.#nixosConfigurations.k-2.config.system.build.toplevel'
nix store diff-closures /run/current-system ./result

# 4. 適用 (システム + home-manager)。次回起動の既定世代にもなる
sudo nixos-rebuild switch --flake '.#k-2'

# 5. home-manager 側が失敗していないか確認
#    (システム側が成功すると見落としやすい。失敗するとその世代の dotfiles / autostart が入らない)
systemctl status home-manager-nanasess.service --no-pager

# 6. カーネルが変わっていれば再起動
#    list-generations の Kernel 列と uname -r が違う間は、稼働中カーネルは旧のまま
nixos-rebuild list-generations | head -3
uname -r
sudo reboot

# 7. コミット
git add flake.lock
git commit -m "chore(deps): nix flake update"
```

`switch` の代わりに `sudo nixos-rebuild boot --flake '.#k-2'` を使うと、世代を作って
GRUB の既定に据えるだけで稼働中システムは変えない。カーネル更新のように再起動前提の
変更や、稼働中に切り替えたくない場合はこちら。

#### カーネルのキャッシュ

linux-t2 は nixpkgs のキャッシュに無く、t2linux のコミュニティメンバーが運営する
`https://cache.soopy.moe` から取る (`hosts/k-2/configuration.nix` の `nix.settings.substituters` で宣言済み)。
このキャッシュは以前は Hydra でビルドしていたが、2026-04 に Hydra が止まり、今は運営者が自分の
マシン (nixos-26.05) をビルドして手で push している。そのため新しい `flake.lock` に対応するカーネルが
載るとは限らず、無い状態で `switch` すると **自前ビルド (4 コアで数時間)** になる。
wsl-nixos が起動していれば、k-2 の `nix.buildMachines` で wsl-nixos (32 スレッド) に自動で回り、
30 分程度で済む (`docs/remote-builder.md`)。

自前ビルドにすら失敗することもあった。upstream の nixos-hardware の apple-t2 は T2 パッチ集
を t2linux/linux-t2-patches の特定 commit に固定する一方、カーネル本体は nixpkgs の
`linux_6_18` を使うので、nixpkgs だけが進むとパッチが当たらなくなる
(`4001-asahi-trackpad.patch` が `hid-magicmouse.c` で `Hunk FAILED`、2026-09 の 6.18.46 → 6.18.51 で発生。
[nixos-hardware#2027](https://github.com/NixOS/nixos-hardware/issues/2027))。
その後 [nixos-hardware#1934](https://github.com/NixOS/nixos-hardware/pull/1934)
(2026-11-24 マージ) で、カーネルのバージョンもパッチと一緒に固定されるようになった
(それまでは #1934 の fork に向けていた。issue #227 / #230)。
それでもパッチ適用で落ちた場合は `nix log` で `linux-config-*.drv` の patchPhase を見て、
原因になった input を戻す。apple/t2 は `stable.json` でカーネルソースとパッチ集をまとめて固定して
いるので、**nixos-hardware を上げて落ちたなら
`nix flake lock --override-input nixos-hardware github:NixOS/nixos-hardware/<直前に成功した rev>`
で戻す** (nixpkgs を据え置いても直らない)。
nixpkgs だけを上げて落ちたなら nixpkgs を据え置き、`nix flake update home-manager` のように
他の input だけ更新する (下記)。

```bash
# 目的のカーネルがキャッシュにあるか (200 なら有り)
K=$(nix eval --raw '.#nixosConfigurations.k-2.config.boot.kernelPackages.kernel.outPath')
curl -sI "https://cache.soopy.moe/${K:11:32}.narinfo" | head -1   # store hash 32 文字だけを使う
```

無い場合は数日待つか、`nixpkgs` / `nixos-hardware` を個別に前の rev のまま置いておく
(`nix flake update home-manager` のように input を絞って更新する)。
別ホストから k-2 の toplevel をビルドする場合の substituter 設定は
[docs/nixos-t2.md](docs/nixos-t2.md)「カーネルのバイナリキャッシュ」参照。

#### 世代の確認とロールバック

`boot.loader.grub.configurationLimit = 20` で直近 20 世代が GRUB メニューに残る。

```bash
nixos-rebuild list-generations                                  # 世代一覧 (Current 列が稼働中)
nix profile diff-closures --profile /nix/var/nix/profiles/system   # 世代ごとのパッケージ差分

# 1 つ前の世代に戻す (稼働中のシステムを切り替え、GRUB の既定も戻す)
sudo nixos-rebuild switch --rollback

# 起動しない場合は GRUB メニューの旧世代エントリ (サブメニュー) から選んで起動する
```

#### 古い世代の削除 (GC)

`nix.gc` (`configuration.nix`) が **毎週、30 日より古い世代を自動削除**する。
手動で即時に空ける場合:

```bash
sudo nix-collect-garbage --delete-older-than 30d   # 30 日より古い世代を消す
sudo nix-collect-garbage -d                        # 現行以外の全世代を消す (ロールバック不可になる)
sudo nixos-rebuild boot --flake '.#k-2'            # GRUB メニューから消えた世代を落とす
```

自分のユーザーで実行した `nix-collect-garbage -d` は `~/.local/state/nix/profiles/php-build`
(mise PHP の GC root) の旧世代も消す (sudo 経由は root のプロファイルを見るので対象外)。
PHP が `error while loading shared libraries` で動かなくなったら「mise PHP のセットアップ」の
再ビルドを行う。

#### ブートローダ設定を変えたとき

`boot.loader.grub.*` (`efiInstallAsRemovable` 等) を変えただけでは `switch` は
`grub-install` を再実行しない (`/boot/grub/state` との差分が無いと判定される)。
**`sudo nixos-rebuild switch --flake '.#k-2' --install-bootloader`** で強制する。
NVRAM (`efibootmgr`) は NixOS が管理しないので、エントリの整理は手作業
([docs/nixos-t2.md](docs/nixos-t2.md)「NVRAM の整理」)。

`system.stateVersion` は最初にインストールしたリリース (`26.05`) のまま変えない。
リリース追従は `flake.lock` の nixpkgs で行う。

### Emacs パッケージの更新 (elpaca)

`elpaca-lock-file` は `~/.config/home-manager/modules/emacs/elpaca.lock` を直接指しているため、
`M-x elpaca-write-lock-file` で home-manager ソースに直接書き出される（手動コピー不要）。

elpaca はロックファイルの `:ref` で各パッケージを特定コミットに固定するため、
`~/.emacs.d/elpaca/sources/<pkg>/` は通常 detached HEAD 状態になっている。
そのまま `elpaca-pull-all` を実行すると pull 先ブランチが特定できず失敗するので、
事前にブランチを復元する必要がある（init.el で定義されている `elpaca-checkout-branches` を使う）。

#### 標準手順

```bash
# 1. 全パッケージを pull 先ブランチに戻す（detached HEAD 解消）
M-x elpaca-checkout-branches

# 2. 全パッケージを更新
M-x elpaca-pull-all

# 3. 動作確認後、ロックファイルを書き出し
M-x elpaca-write-lock-file

# 4. 変更をコミット
cd ~/.config/home-manager
git add modules/emacs/elpaca.lock
git commit -m "chore(emacs): elpaca パッケージ更新"

# 5. home-manager に反映 (k-2 は '.#k-2')
sudo nixos-rebuild switch --flake '.#wsl-nixos'
```

#### `elpaca-checkout-branches` のブランチ判定

レシピに `:branch` があればそれを使い、無ければ `origin/HEAD` の指すブランチを使う
(`origin/HEAD` が無ければ `git remote set-head origin --auto` でリモートから取る)。
GNU ELPA mirror の `csv-mode` / `queue` (`externals/<pkg>`) や fork の `web-mode`
(`eccube-engine`) は `origin/HEAD` が無いか初回 fetch まで作られないので、`:branch` で判定する。
checkout できなかったパッケージは `*Warnings*` に出るので、`elpaca-pull-all` の前に解消する。

#### pull 後に `Missing dependency <pkg>` で失敗する場合

上流の更新で `Package-Requires` に新しい依存が増えると、pull の経路では依存が自動で
キューに入らず失敗する (例: nix-mode の `reformatter`)。依存を入れてから merge し直す:

```elisp
(elpaca reformatter)                  ; M-: で評価してから M-x elpaca-process-queues
(elpaca-merge 'nix-mode nil t)        ; status が failed なので rebuild ではなく merge で再処理
```

依存は lock に書き出されるので、`init.el` に `use-package` を足す必要は無い
(新規インストールでは依存として自動で入る)。

#### pull 後に `refusing to merge unrelated histories` で失敗する場合

`--depth 1` で clone されたリポジトリ (elpaca 本体など) は、fetch した先と共通の祖先を
ローカルに持たないため ff-only の merge が拒否される。履歴を取ってから merge し直す:

```bash
git -C ~/.emacs.d/elpaca/sources/<Repo> fetch --unshallow origin
```

#### 上流がデフォルトブランチを変えた場合

`elpaca-checkout-branches` はローカルの `origin/HEAD` を見るが、`origin/HEAD` は clone 時のまま
自動では更新されない。上流が `master` → `main` に移ると、pull で古い `master` の先頭に
**巻き戻る** (2026-11 の Mew がこれだった)。lock の差分で日付が古くなったパッケージがあれば疑い、
対象のリポジトリで `origin/HEAD` を取り直して新しいブランチへ切り替え、merge し直す:

```bash
git -C ~/.emacs.d/elpaca/sources/<Repo> remote set-head origin --auto
git -C ~/.emacs.d/elpaca/sources/<Repo> checkout main
```

```elisp
(elpaca-merge '<pkg> nil t)           ; M-: で評価してから M-x elpaca-process-queues
```

その後 `elpaca-write-lock-file` で lock を書き出し直す。Mew の場合は `pkgs/mew.nix` の
`rev` / `hash` / `version` も lock の `mew` の `:ref` と同じコミットに揃える (`docs/mew.md`)。

#### lock のリビジョンに追従する（composer install / npm ci 相当）

上記「標準手順」はパッケージを最新化して lock を書き直す **更新**手順（`composer update` / `npm update` 相当）。
一方、**lock に固定済みのリビジョンへローカルを合わせたい**場合（別マシンでの再現、
CI や PR で更新された `elpaca.lock` の取り込み等）は手順が異なる。

**注意:** `elpaca-pull-all` は default branch の最新へ更新するため lock 追従には使えない。
`elpaca-checkout-branches` も detached HEAD（= lock 固定状態）を解除してしまうので実行しない。

elpaca には lock 全体を一括復元する専用コマンドが無いため、対象の `builds` / `sources` を
削除して再インストールさせるのが最も確実（`rm -rf node_modules && npm ci` 相当）。
`elpaca-menu-lock-file` が最優先 menu のため、まっさらな状態から入れ直すと各パッケージは
`elpaca.lock` の `:ref` でインストールされる。

```bash
# 1. 最新の init.el / elpaca.lock を反映（PR やブランチを適用済みにしてから）
sudo nixos-rebuild switch --flake '.#wsl-nixos'        # k-2 は '.#k-2'

# 2a. 特定パッケージだけ lock の :ref に合わせる場合（推奨・高速）
rm -rf ~/.emacs.d/elpaca/builds/<pkg> ~/.emacs.d/elpaca/sources/<pkg>
#    例: nskk を elpaca.lock のリビジョンに追従させる
rm -rf ~/.emacs.d/elpaca/builds/nskk ~/.emacs.d/elpaca/sources/nskk

# 2b. 全パッケージを lock の :ref に合わせる場合（elpaca 本体も再 bootstrap される）
rm -rf ~/.emacs.d/elpaca/builds ~/.emacs.d/elpaca/sources

# 3. Emacs を起動
#    elpaca が elpaca.lock の :ref で対象パッケージを clone / checkout し直す
```

削除したパッケージは次回起動時に lock の `:ref`（detached HEAD）で入り直すため、
`M-x elpaca-write-lock-file` は不要（lock は変更しない）。

### Nix + Emacs を一括更新

```bash
nix flake update
# Emacs で M-x elpaca-checkout-branches → M-x elpaca-pull-all → M-x elpaca-write-lock-file
sudo nixos-rebuild switch --flake '.#wsl-nixos'        # k-2 は '.#k-2'
git add flake.lock modules/emacs/elpaca.lock
git commit -m "chore: nix flake update + elpaca パッケージ更新"
```

## 設定変更の反映

Nix の設定ファイル (`*.nix`) や dotfiles を編集した後:

```bash
# ビルドの確認
nixos-rebuild build --flake '.#k-2'                                     # k-2 実機のみ (sudo 不要、./result に toplevel)
# k-2 以外のホストから k-2 の設定を確認するときは評価 + home-manager 部分に留める
# (toplevel を丸ごとビルドすると linux-t2 カーネルと Apple 復旧イメージを抱える。「開発コマンド」参照)
nix eval --raw '.#nixosConfigurations.k-2.config.system.build.toplevel.drvPath'
nix build '.#nixosConfigurations.k-2.config.home-manager.users.nanasess.home.activationPackage'
# wsl-nixos はカーネルを持たないので toplevel をそのままビルドできる
nix build '.#nixosConfigurations.wsl-nixos.config.system.build.toplevel'

# 設定を適用
sudo nixos-rebuild switch --flake '.#k-2'                              # k-2
sudo nixos-rebuild switch --flake '.#wsl-nixos'                        # wsl-nixos
```

## 開発コマンド

```bash
# flake の検証（自作 derivation (packages) のビルドも含む）
nix flake check

# Nix ファイルのフォーマット (nixpkgs-fmt)
nix fmt

# k-2: toplevel の評価と home-manager 部分のビルド
# (toplevel を丸ごとビルドすると linux-t2 カーネルと Apple 復旧イメージ (~700MB の取得) を抱えるので、
#  k-2 以外のホストではここまでに留める)
nix eval --raw '.#nixosConfigurations.k-2.config.system.build.toplevel.drvPath'
nix build '.#nixosConfigurations.k-2.config.home-manager.users.nanasess.home.activationPackage'

# wsl-nixos: toplevel の評価と home-manager 部分のビルド
nix eval --raw '.#nixosConfigurations.wsl-nixos.config.system.build.toplevel.drvPath'
nix build '.#nixosConfigurations.wsl-nixos.config.home-manager.users.nanasess.home.activationPackage'

# ビルドログの確認
nix log '.#nixosConfigurations.wsl-nixos.config.home-manager.users.nanasess.home.activationPackage'
```

## CI

GitHub Actions (`.github/workflows/check.yml`) が push / PR 時に以下を実行:

- **check** -- `nix flake check`
- **emacs** -- `emacs --batch` による init.el の読み込みテスト（elpaca キャッシュ付き。init.el か elpaca.lock が変わると全パッケージを入れ直す）
- **build** -- `nixosConfigurations` (k-2 / wsl-nixos) の toplevel 評価 + home-manager 部分の `activationPackage` ビルド（1 ジョブ。k-2 のカーネルとファームウェアは CI で作らない）
- **system-path** -- 両ホストの `config.system.path` (`environment.systemPackages` 一式) のビルド。unfree のバイナリを含むので、Cachix への push も Actions Cache への保存もしない

build ジョブは 2 つのキャッシュを使う:

- **cache-nix-action** -- `/nix` 全体を GitHub Actions Cache に保存する (main への push のときだけ)。
- **Cachix (`nanasess.cachix.org`、公開)** -- 自前ビルド物 (yaskkserv2 / xremap-gnome / wakatime-cli / mew-bin 等) をジョブの最後に push する。PR の run でも push するので、nixpkgs が変わる PR とマージ後の main で同じものを 2 回ビルドしない。flake update ではローカルで検証したものを先に push しておく (`.claude/skills/flake-update-pr`)。NixOS ホストも `modules/nixos/common.nix` で substituter に入れている。push 用のトークンは 1Password の `op://Personal/nanasess.cachenix.org-pat-home-manager/credential` で、GitHub の Secret `CACHIX_AUTH_TOKEN` に同じ値を入れている。無料枠は 5GB (超えると使われていないものから消える)。

## East Asian Ambiguous 文字幅 (EAW)

glibc 2.39+ で East Asian Ambiguous 文字 (△→○●■□▲ 等) の `wcwidth()` が 2→1 に変更された問題への方針。

メインターミナルの noctty (Ghostty の Windows port fork) は Ambiguous を**幅 1 に固定**しており設定で変更できないため、**ターミナル系はすべて幅 1 に統一**し、独立したレンダラである **Emacs GUI だけ幅 2** を維持している。

| レイヤー | 幅 | 設定 |
|---------|----|------|
| ターミナル (noctty / Ghostty 系) | 1 | uucode のテーブル (変更不可) |
| glibc (`wcwidth`) / zsh / tmux | 1 | 素の `ja_JP.utf8` を使う (`LOCPATH` の上書きは撤去) |
| Emacs GUI (WSLg) | 2 | `modules/emacs/site-lisp/eaw-console.el` + UDEV Gothic JPDOC |
| Emacs TUI (`emacs -nw` / `emacsclient -t`) | 1 | `use-default-char-width-table` で Emacs 既定のテーブルに戻す |

以前は locale-eaw EAW-CONSOLE で全レイヤーを幅 2 に揃えていたが、WezTerm から noctty へ移行した際に撤去した。詳細は [docs/eaw-width.md](docs/eaw-width.md) 参照。

## 詳細ドキュメント (`docs/`)

| ドキュメント | 内容 |
|---|---|
| [docs/nixos-t2.md](docs/nixos-t2.md) | k-2 (T2 Mac) の NixOS。カーネルのバイナリキャッシュ、ファームウェア、ESP と GRUB、インストール手順、NVRAM の整理 |
| [docs/eaw-width.md](docs/eaw-width.md) | East Asian Ambiguous 文字幅の方針 |
| [docs/bluetooth-audio.md](docs/bluetooth-audio.md) | Bluetooth の接続不安定の切り分け、A2DP / HFP の排他 |
| [docs/nix-desktop-integration.md](docs/nix-desktop-integration.md) | 非 NixOS (旧 Ubuntu) で nixpkgs の GUI アプリがランチャーに出ない問題 (記録) |
| [docs/ibus-skk.md](docs/ibus-skk.md) | 1.4.3 のバグと Nix ビルド 1.4.4 の登録 |
| [docs/xremap.md](docs/xremap.md) | Chrome のタブ移動リマップ、GNOME Wayland でのアプリ判定 |
| [docs/clipboard-image-paste.md](docs/clipboard-image-paste.md) | WSL から Claude Code への画像貼り付け |
| [docs/mew.md](docs/mew.md) | Mew (Emacs メーラ) の Gmail XOAUTH2 + 1Password 化。セットアップと初回認可の手順 |
| [docs/autohotkey.md](docs/autohotkey.md) | Windows の Emacs 風キー割り当て (AutoHotkey v2)。PowerToys から移した理由と Windows 側のセットアップ |

## ホストの追加

### home-manager standalone ホスト

現在は該当するホストが無い (wsl-gentoo / ubuntu は issue #183 で撤去した)。非 NixOS のホストを
足すときは `flake.nix` に `homeConfigurations` を作り直す。

1. `hosts/<hostname>.nix` を作成
2. `flake.nix` の `homeConfigurations` にエントリを追加:
   ```nix
   "nanasess@<hostname>" = home-manager.lib.homeManagerConfiguration {
     pkgs = nixpkgs.legacyPackages.x86_64-linux;
     modules = [ ./home.nix ./hosts/<hostname>.nix ./modules/emacs ./modules/zsh ];
   };
   ```
   GNOME デスクトップを持つホストは `gnomeHomeModules` を使う
3. `.github/workflows/check.yml` の `HM_TARGETS` にエントリを追加

### NixOS ホスト

1. `hosts/<hostname>/{configuration,hardware-configuration,home}.nix` を作成 (`hosts/k-2/` 参照)
2. `flake.nix` の `nixosConfigurations` に `nixpkgs.lib.nixosSystem` で追加し、
   `home-manager.nixosModules.home-manager` を `useUserPackages = true` で読み込む
   (`useGlobalPkgs` は `home.nix` の `nixpkgs.config` と衝突するので使わない)
3. home-manager モジュール内で Nix プロファイルのパスが要るときは `config.home.profileDirectory` を使う
   (`~/.nix-profile` を直書きすると NixOS の `/etc/profiles/per-user/<user>` で壊れる)
4. `.github/workflows/check.yml` の `HM_TARGETS` / `NIXOS_HOSTS` に追加
