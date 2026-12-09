{ ... }:
{
  # Claude Code のユーザーレベル設定のうち、宣言的に管理したいものだけを
  # home-manager 経由で ~/.config/claude/ へ symlink する。
  #
  # 対象は CLAUDE.md (全プロジェクト共通指示)、hooks/ (PreToolUse hook 等)、skills/ の一部。
  # hooks/ のスクリプトは settings.json の hooks 設定から参照される
  # (配線となる settings.json 側の hooks エントリは下記の理由で宣言管理しない)。
  # settings.json はこのモジュールでは扱わない:
  #   - Claude Code は実行時 state (theme / feedbackSurveyState / verbose 等) を
  #     settings.json にも書き込む (2026-10 時点で .claude.json と両方に存在)。
  #     read-only symlink にすると、これらの書き込みや /config・update-config に
  #     よる設定変更が失敗する。
  #   - nanasess/claude.git (~/.config/claude) は 2025-10 以降コミットされておらず、
  #     settings.json の現行内容 (hooks エントリ含む) はどこにも追跡されていない。
  #   - その他の ~/.config/claude/ 配下 (.claude.json, projects/, sessions/ 等) は
  #     Claude Code が自由に書き込む runtime ディレクトリのため管理対象外。
  #
  # 注意: ~/.config/claude は別 git リポジトリ (nanasess/claude.git) でもあり、
  # symlink 化により当該リポジトリ側では CLAUDE.md が type-changed として見える。
  xdg.configFile."claude/CLAUDE.md".source = ./CLAUDE.md;

  # PreToolUse hook: 破壊的 Bash コマンド (rm -rf のシステムパス指定等) の
  # 決定論的ブロック。CLAUDE.md のインジェクション警戒ルールはソフト層のため、
  # ハーネス側の最後の砦としてモデルの判断を経由せず遮断する。
  xdg.configFile."claude/hooks/block-dangerous-bash.sh" = {
    source = ./hooks/block-dangerous-bash.sh;
    executable = true;
  };

  # ユーザーレベルの Skill (複数のリポジトリで使うもの)。
  # dependabot-plan: Dependabot の PR に空コミットを push して、秘密の要る CI (terraform plan) を走らせる
  xdg.configFile."claude/skills/dependabot-plan".source = ./skills/dependabot-plan;
}
