---
name: gh-stack
description: PR を複数積み重ねる (下の PR のブランチを base にする) ときの手順。GitHub の Stacked PRs 機能を gh stack (拡張 github/gh-stack) で使う。新規作成、既存 PR のスタック登録、rebase / push、マージ順。Use when creating dependent / stacked PRs, when the user says "stack PR にして", or when a PR's base is another PR's branch.
---

# Stacked PRs (`gh stack`)

PR を複数積み重ねるときは、必ず `gh stack` で作る。`gh pr create --base <下の PR のブランチ>` で base を連ねるだけの積み方はしない。base 連鎖だけではスタックとして表示されず、下の PR のマージ後の retarget や cascading rebase が効かない。

- **新規**: `gh stack init <branch>` → コミット → `gh stack add <branch>` → … → `gh stack submit`。`init` はブランチ名を省くと対話入力になるので必ず渡す。下の PR を直したら `gh stack rebase` / `gh stack push` で上に伝える。
- **既存の PR をスタックにする**: `gh stack link <下の PR> <上の PR>` (下 → 上の順)。base 連鎖で作ってしまった PR もこれで登録し直す。一番下の PR の base が既定ブランチ以外 (`release` 等) なら `--base <その base>` を付ける。省くと既定ブランチに付け替えられる (`init` も同じ)。
- マージは下から。`gh stack merge` もマージなので、明示的な指示があるときだけ行う。
- 拡張が無ければ `gh extension install github/gh-stack` (gh 2.90 以上)。
- **fork から出す PR では `gh stack` は使えない。** この規約が対象にするのは、自分が push できる同じリポジトリのブランチで積む場合だけ。
- リポジトリで Stacked PRs が有効になっておらず `gh stack` が失敗したときは、base 連鎖で代用せずに止まり、ユーザーに確認する。
