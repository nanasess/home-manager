{ config, pkgs, lib, ... }:

{
  home.username = "nanasess";
  home.stateVersion = "24.05";

  # home.packages に入れる unfree パッケージの許可リスト (現在は空)。terraform (BSL 1.1)
  # はここで許可していたが、unfree は Hydra がビルドせず cache.nixos.org に無いので
  # nixpkgs を上げるたびにソースビルドになっていた。mise の aqua:hashicorp/terraform
  # (下の programs.mise) に移した。
  # 空でも消さない: useGlobalPkgs を使わない理由 (flake.nix) がこの nixpkgs.config。
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) [ ];

  programs.home-manager.enable = true;

  fonts.fontconfig.enable = true;

  home.packages = with pkgs; [
    # CLI tools
    ripgrep
    fd
    fzf
    eza
    jq
    tree
    htop
    vim
    ffmpeg
    whois
    pandoc
    # k1LoW/mo — Markdown をブラウザで開くビューア。バイナリ名は `mo`。
    # nixpkgs の `mo` は別物 (tests-always-included/mo, Bash 用 Moustache) なので混同しないこと。
    mo-viewer
    poppler-utils
    lftp
    pigz
    zip
    unzip
    socat
    stunnel
    sharutils
    dnsutils
    inetutils

    # DB CLI
    postgresql_18
    mariadb.client
    pgcli
    litecli
    # SQL Server (EcAuth など)。Microsoft 公式の go-sqlcmd で ODBC ドライバ不要
    sqlcmd

    # Development
    gh
    uv
    # pre-commit / pre-push フックで秘密情報を検査するプロジェクト向け
    gitleaks
    # terraform は programs.mise (aqua:hashicorp/terraform)
    awscli2
    # MFA 必須 (EnforceMFAPolicy) の IAM ユーザーで STS セッションを作り、環境変数で
    # コンテナ等に渡す (例: `aws-vault exec <profile> -- docker compose up`)。
    # nixpkgs は保守が続く ByteNess 版。長期キーは op-desktop バックエンドで 1Password に置く。
    # AWS_VAULT_BACKEND / AWS_VAULT_OP_VAULT_ID / AWS_VAULT_OP_DESKTOP_ACCOUNT_ID は
    # 公開リポジトリに UUID を置かないため 1Password Environments (.env.local) から供給する。
    # MFA コードは ~/.aws/config の mfa_process で 1Password の TOTP を読む。
    aws-vault
    # nanasess.cachix.org への push (flake update の検証後、.claude/skills/flake-update-pr)
    cachix
    hugo
    symfony-cli
    apacheHttpd

    # LSP servers (lsp-bridge から利用)
    phpactor
    bash-language-server
    typescript-language-server
    yaml-language-server
    vscode-langservers-extracted
    dockerfile-language-server
    nixd

    # Japanese input
    skktools

    # Fonts
    # noto-fonts (字形本体) はホスト側で管理する。Nix の noto-fonts は可変フォント版
    # (NotoSans[wdth,wght].ttf) で、Linux の Emacs ftcrhb バックエンドが realize できず
    # 各スクリプトが豆腐になるため。WSL は modules/wsl で入れ、k-2 は NixOS の
    # システムフォントに任せる (CJK は hosts/k-2/configuration.nix の fonts.packages)。
    noto-fonts-color-emoji
    udev-gothic
    udev-gothic-nf
    # nerd-icons が参照する "Symbols Nerd Font Mono" を提供する。
    # 未導入だと doom-modeline 等のアイコン (U+F0000 台) が豆腐になる。
    nerd-fonts.symbols-only
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    wl-clipboard
    xrandr
    libnotify
    json-glib
    google-cloud-sdk
    # TODO: NixOS/nixpkgs#593085 (mycli 2.32.0) が nixos-unstable に入ったら外す。
    # mycli 2.20.0 の要求 pycryptodomex~=3.23.0 を nixpkgs の 3.24.1 が満たさず、
    # pythonRuntimeDepsCheck で落ちる
    (mycli.overridePythonAttrs (old: {
      pythonRelaxDeps = (old.pythonRelaxDeps or [ ]) ++ [ "pycryptodomex" ];
    }))
  ];

  programs.git = {
    enable = true;
    signing = {
      key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIF0gg8ApM4YFGtY3k6gn/qjvdPE2Vr0MdbSHNa4traq+";
      signByDefault = true;
      format = "ssh";
    };
    lfs.enable = true;
    settings = {
      user = {
        name = "Kentaro Ohkouchi";
        email = "nanasess@fsm.ne.jp";
      };
      init.defaultBranch = "main";
      pull.rebase = true;
      commit.verbose = true;
      "credential \"https://github.com\"".helper = "!${config.home.profileDirectory}/bin/gh auth git-credential";
      "credential \"https://gist.github.com\"".helper = "!${config.home.profileDirectory}/bin/gh auth git-credential";
    };
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.fzf = {
    enable = true;
  };

  programs.zoxide = {
    enable = true;
  };

  programs.mise = {
    enable = true;
    globalConfig = {
      # mise は NixOS で all_compile を既定 true にし、node をソースビルドしようとして
      # configure の check_compiler で落ちる (Python 3.14 で戻り値の数が合わない)。
      # NixOS ホストは nix-ld が有効 (modules/nixos/common.nix) なので公式のビルド済み
      # バイナリがそのまま動く。この自動 true は deprecated で、mise 2027.8.0 で全環境 false が既定になる。
      # 影響は node / python / ruby / erlang の compile 既定値のみで、php (jdx/vfox-php) は
      # この設定を見ずに常にソースビルドする (shells/php-build.nix)。
      settings.all_compile = false;
      tools = {
        node = "lts";
        php = "8.5";
        bun = "latest";
        # nixpkgs の azure-cli は Python の依存木が大きく、無関係なパッケージ (fabric 等) が
        # broken になると評価ごと止まる (NixOS/nixpkgs#575989、issue #231)。Microsoft が
        # PyPI に出す wheel を uv tool で venv に入れる。NixOS では uv が取る Python を
        # nix-ld で動かす。バージョンは固定し、上げるときはここを書き換える。
        # uv tool の venv には pip が入らず、`az extension add` (内部で `python -m pip`) が
        # 失敗するので pip を同じ venv に入れる。
        # uv は自前の Python が未導入だとシステムの Python (NixOS は
        # /run/current-system/sw/bin/python) で venv を作り、nixpkgs の更新で
        # マイナーバージョンが変わると site-packages と合わずに起動しなくなる。
        # uv 管理の Python に固定する。
        "pipx:azure-cli" = {
          version = "2.91.0";
          "with" = [ "pip" ];
          uvx_args = "--managed-python";
        };
        # nixpkgs の terraform は unfree (BSL 1.1) で cache.nixos.org に無く、nixpkgs を
        # 上げるたびに Go のソースビルドになる。aqua バックエンドは HashiCorp 公式の
        # releases.hashicorp.com の zip を SHA256SUMS で検証して入れる (CI と同じ配布物)。
        # Go の静的バイナリなので NixOS でも nix-ld 不要。上げるときはここを書き換える。
        "aqua:hashicorp/terraform" = "1.17.1";
        # Cloudflare 公式の cf CLI (`cf` / `cloudflare` コマンド)。公式手順は
        # `npm install --global` だが、それだと mise の node (lts) のインストール先に入り、
        # node を上げると消える。npm バックエンドで node と切り離して固定する。
        # `cf self-update` は使わず、上げるときはここを書き換える。
        "npm:cf" = "1.1.0";
      };
    };
  };

  home.sessionVariables = {
    LANG = "ja_JP.UTF-8";
    SSH_AUTH_SOCK = "$HOME/.1password/agent.sock";
    # 1Password に複数アカウントでサインインしていると、--account を省いた op が
    # "account is not signed in" で失敗する (CLI 側に既定アカウントの設定が無い
    # 新規環境で起きる)。op://Personal/... 等の参照先である個人アカウントを既定にする。
    # WSL では op シム (modules/wsl) が OP_* を WSLENV に載せるので op.exe にも効く。
    OP_ACCOUNT = "my.1password.com";
    PAGER = "less";
    LESSCHARSET = "utf-8";
    LESS = "-R";
    LESSCOLORIZER = "pygmentize -O style=solarized-light";
    # mise の PHP (ソースビルド) は php.ini を持たず memory_limit が既定の 128M のままで、
    # EC-CUBE の rector / php-cs-fixer が Fatal になる。install 先の conf.d は
    # `mise install --force` で作り直されるので、home-manager 管理のディレクトリを追加で読ませる。
    # 先頭の ":" (空要素) はビルド時の既定 scan dir も併せて読む指定。
    PHP_INI_SCAN_DIR = ":${config.xdg.configHome}/php/conf.d";
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    # ホストごとの設定は private リポジトリ nanasess/ssh_conf.d を ~/.ssh/conf.d に
    # clone して読ませる。顧客名・接続先を含むので、このリポジトリ (public) には
    # submodule や flake input としても入れない (docs/ssh-conf-d.md)。
    includes = [
      "~/.ssh/conf.d/*.conf"
    ];
    settings."*" = {
      IdentityAgent = "~/.1password/agent.sock";
      # Ghostty の TERM=xterm-ghostty をそのまま送ると、terminfo エントリを
      # 持たないリモートで zsh/readline の行編集・履歴表示が崩れる。
      # GhostInTheWSL は Windows 側から WSL の PTY に直結するため WSL 側で
      # shell integration が有効にならず、Ghostty 公式の
      # shell-integration-features = ssh-terminfo に頼れない。
      # TERM は SetEnv の例外でリモート sshd の AcceptEnv 不要 (man ssh_config)。
      SetEnv.TERM = "xterm-256color";
    };
  };

  # ~/.ssh/conf.d が無くても ssh は Include を黙って無視するので、新しいホストで
  # clone し忘れると「ホスト別名が解決できない」まで気づかない。警告だけ出す。
  # activation では clone しない (switch のたびにネットワークと SSH agent に依存するため)。
  home.activation.sshConfDCheck = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -d "$HOME/.ssh/conf.d/.git" ]; then
      warnEcho "~/.ssh/conf.d がありません。ホスト別の ssh 設定を使うには clone してください:"
      warnEcho "  git clone git@github.com:nanasess/ssh_conf.d.git ~/.ssh/conf.d"
    fi
  '';

  # マルチリポ構成の親ディレクトリ (~/git-repos/<ws>/) の CLAUDE.md は案件名を含むので、
  # private の skirnir-dev/claude-workspaces で管理し、各親ディレクトリへ symlink している。
  # ワークスペース名をこの public リポジトリに書かないよう、clone 漏れの警告だけに留める。
  home.activation.claudeWorkspacesCheck = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -d "$HOME/git-repos/claude-workspaces/.git" ]; then
      warnEcho "~/git-repos/claude-workspaces がありません。マルチリポの CLAUDE.md を使うには clone してください:"
      warnEcho "  git clone git@github.com:skirnir-dev/claude-workspaces.git ~/git-repos/claude-workspaces"
      warnEcho "  ~/git-repos/claude-workspaces/clone.sh && ~/git-repos/claude-workspaces/link.sh"
    fi
  '';

  # 区切りは RFC 3676 の "-- " (末尾空白あり)。'' 文字列だと末尾空白が
  # フォーマッタやエディタで消されやすいので通常の文字列で書く。
  home.file.".signature".text = "-- \n大河内健太郎\n";

  home.file.".myclirc".source = ./dotfiles/myclirc;

  home.file.".npmrc".text = ''
    prefix=${config.home.homeDirectory}/.npm-global
  '';

  xdg.configFile."phpactor/phpactor.yml".source = ./dotfiles/phpactor.yml;

  xdg.configFile."php/conf.d/99-memory-limit.ini".text = ''
    memory_limit = 512M
  '';

  # AWS の長期アクセスキーを ~/.aws/credentials に平文で置かず、1Password から供給する。
  # ~/.aws/config のプロファイルに以下を書いて使う (--profile 指定のまま動く):
  #   credential_process = /home/nanasess/.local/bin/aws-credential-op <vault> <item>
  # アイテムは API Credential で "access key id" / "secret access key" フィールドを持つこと。
  # op は PATH から解決する (WSL は ~/.local/bin/op シム → op.exe、k-2 は wrapper)。
  # op run + 環境変数ではなく credential_process にしているのは、--profile を付けると
  # aws CLI が環境変数のクレデンシャルを無視し、プロファイル側の s3 設定
  # (multipart_chunksize 等) と両立しないため。
  home.file.".local/bin/aws-credential-op" = {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail
      if [ $# -ne 2 ]; then
        echo "usage: aws-credential-op <vault> <item>" >&2
        exit 2
      fi
      # op は起動時に継承した stdin を数百 KiB 読み捨てる。credential_process は
      # aws CLI の stdin を継承するので、`... | aws s3 cp - s3://...` のようにパイプで
      # データを流すと先頭が欠けて壊れる (issue #213)。stdin は使わないので切り離す。
      op item get "$2" --vault "$1" --reveal --format json \
        --fields 'label=access key id,label=secret access key' </dev/null \
        | ${pkgs.jq}/bin/jq -e '
            (map({(.label): .value}) | add) as $f
            | {Version: 1,
               AccessKeyId: $f["access key id"],
               SecretAccessKey: $f["secret access key"]}
            | if .AccessKeyId and .SecretAccessKey then . else error("fields not found") end'
    '';
  };

  xdg.mimeApps = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    enable = true;
    defaultApplications = {
      "text/html" = "google-chrome.desktop";
      "x-scheme-handler/http" = "google-chrome.desktop";
      "x-scheme-handler/https" = "google-chrome.desktop";
      "x-scheme-handler/about" = "google-chrome.desktop";
      "x-scheme-handler/unknown" = "google-chrome.desktop";
      "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
      # Slack が実行時に ~/.config/mimeapps.list へ自力で書き込むエントリ。
      # 宣言しておかないと home-manager が同ファイルを管理下に置いた時点で
      # 消え、slack:// リンク (チャンネル招待等) が開かなくなる。
      "x-scheme-handler/slack" = "slack.desktop";
    };
  };

}
