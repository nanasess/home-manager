{ config, lib, ... }:

# git-worktree-manager の worktree コマンドと Claude Code の Skill (/worktree-create など)。
# 自分で改修するツールなので、flake input にせず clone へ直接リンクする (改修が switch なしで
# 反映される)。`worktree install --skills` はコピーなので、clone 側を直しても古いまま残る。
# シェル統合 (自動 cd / 補完) は modules/zsh。
let
  repo = "${config.home.homeDirectory}/git-repos/git-worktree-manager";
  link = path: config.lib.file.mkOutOfStoreSymlink "${repo}/${path}";
in
{
  home.file.".local/bin/worktree".source = link "worktree";

  xdg.configFile = lib.listToAttrs (map
    (name: lib.nameValuePair "claude/skills/${name}" { source = link "skills/${name}"; })
    [
      "worktree-checkout"
      "worktree-cleanup"
      "worktree-create"
      "worktree-list"
      "worktree-pull"
    ]);

  home.activation.gitWorktreeManagerCheck = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -d "$HOME/git-repos/git-worktree-manager/.git" ]; then
      warnEcho "~/git-repos/git-worktree-manager がありません。worktree コマンドを使うには clone してください:"
      warnEcho "  git clone --recurse-submodules https://github.com/nanasess/git-worktree-manager.git ~/git-repos/git-worktree-manager"
    fi
  '';
}
