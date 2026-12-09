---
name: dependabot-plan
description: Dependabot の PR のブランチへ空コミットを push して、push した人の権限で CI (terraform plan など、秘密が要るジョブ) を走らせる。引数なしで開いている Dependabot の PR すべて、PR 番号を渡すとその PR だけ。Use when the user asks to run plan / CI on Dependabot PRs.
argument-hint: "[--force] [--dry-run] [PR 番号...]"
allowed-tools: Bash(~/.config/claude/skills/dependabot-plan/dependabot-plan.sh *)
---

# Dependabot の PR で CI を走らせる

Dependabot が起動した run は Actions / Environment の secret を読めないので、秘密が要るジョブ (`Terraform Plan` など) は skip される。人がブランチに空コミットを push すると、その人が actor になって通常の secret で走る。

対象のリポジトリ (のクローンか worktree) の中で、次を実行する:

```bash
~/.config/claude/skills/dependabot-plan/dependabot-plan.sh $ARGUMENTS
```

- 引数なし: 開いている Dependabot の PR すべてに送る。PR 番号を渡すと、その PR だけに送る
- Dependabot 以外の PR、閉じた PR、先頭がすでに空コミット (`ci: plan を実行する`) の PR は飛ばす。送り直すときは `--force`
- `--dry-run` は送る対象を表示するだけ
- チェックアウトしない。`git commit-tree` で先頭と同じツリーのコミットを作り、fast-forward で push する (force push はしない)。GitHub のリポジトリと URL が一致するリモートを使うので、upstream のあるクローンでもよい

## 送った後

1. 出力の `pushed:` にある PR ごとに、バックグラウンドで CI を監視する (前景で待たない)。push の直後はチェックが登録されていないことがあるので、登録を待ってから watch する:
   ```bash
   until gh pr checks <PR> 2>/dev/null | grep -q .; do sleep 10; done; gh pr checks <PR> --watch --fail-fast --interval 30
   ```
2. 結果を報告する。plan が No changes かどうか、`.terraform.lock.hcl` に入る provider の版と公開日 (リポジトリの CLAUDE.md の手順) も確かめる
3. **マージはしない。** マージすると main で apply が走る。マージするかはユーザーが決める

## 注意

- 空コミットを積んだ PR は Dependabot が rebase しなくなる。作り直すときは PR に `@dependabot recreate` とコメントし (ユーザーの指示があるときだけ)、もう一度このスクリプトを実行する
- 同じリポジトリの複数の PR に同時に送ると、plan が同じ state のロックを取り合う。workflow に `-lock-timeout` が無いと後の run が `Error acquiring the state lock` で失敗するので、そのときは PR を 1 つずつ、前の run が終わってから送る
