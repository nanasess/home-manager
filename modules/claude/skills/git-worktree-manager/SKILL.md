---
name: git-worktree-manager
description: git worktree を作る・切り替える・消すときの手順。git-worktree-manager の worktree コマンド (create / checkout / list / cleanup) の使い方と、複数リポジトリを束ねる親ディレクトリでの実行場所。Use before creating, reusing or removing a git worktree, or when separating work per PR / experiment.
---

# git worktree の扱い

PR ごとや実験ごとに worktree で分離する。**worktree の作成・削除は必ず git-worktree-manager の `worktree` コマンドで行う。** `git worktree add` / `git worktree remove`、`EnterWorktree` ツール、Agent ツールの `isolation: "worktree"` は使わない。これらで作ると `worktree list` / `switch` / `cleanup` の管理外になり、`~/git-repos/aka-bane/aka-bane.com.worktrees/239-setenv` のような野良 worktree が溜まる (実際に大量発生した)。

- **作成**: プロジェクトルートで `worktree create <task-name>` (ブランチに接頭辞が要るなら `--branch-prefix feat/`)。Issue / PR から切るなら `worktree checkout <issue または PR の URL>`。作る前に `worktree list` で同じタスクの worktree が既に無いか確認し、あれば再利用する。
- **プロジェクトルートの取り違えに注意**: `~/git-repos/aka-bane/` のように git 管理外のディレクトリが複数リポジトリを束ねている場合は、**子リポジトリ (`aka-bane.com/`) ではなく親ディレクトリで実行する**。正しい配置は `~/git-repos/aka-bane.worktrees/<task>/aka-bane.com/` で、`<子リポジトリ>.worktrees/` がワークスペース内にできていたら誤り。単一リポジトリなら `<repo>.worktrees/<task>/` になる。
- **削除**: `worktree cleanup <task-name>` (マージ済みの一括削除は `worktree cleanup --merged`)。破壊的操作なので、先に `--dry-run` で対象を示して承認を得る。`rm -rf` や `git worktree remove` で消さない。
- `/worktree-create` などの Skill は `disable-model-invocation: true` でユーザー起動専用だが、`worktree` コマンド自体は Claude が Bash から直接実行してよい。
