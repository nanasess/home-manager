---
name: actions-sha-pin
description: GitHub Actions の uses をコミット SHA に固定する手順。タグから正しいコミット SHA を引く方法 (注釈付きタグの落とし穴)、コメントの書き方、Dependabot / Renovate との関係、対象外のもの。Use when pinning or reviewing `uses:` in .github/workflows, or when an action is referenced by tag / branch.
---

# GitHub Actions の SHA 固定

ユーザーがオーナーのリポジトリで `uses:` がコミット SHA に固定されていないもの (`@v4` / `@main` 等のタグ・ブランチ参照) を見つけたら、SHA に固定するようユーザーに促す。タグやブランチは付け替えられるので、乗っ取られたアクションがそのまま CI で動く。

- 作業のついでに見つけたら、該当箇所 (ファイルと行) を挙げて固定を提案する。頼まれていない修正を、作業中の PR に勝手に混ぜない。
- 固定するときは `uses: <owner>/<repo>@<40 桁の SHA> # v4.2.1` の形にし、コメントにタグを残す。SHA はタグから引く:
  ```bash
  gh api repos/<owner>/<repo>/commits/<tag> --jq .sha
  ```
  注釈付きタグでもこれでコミットの SHA が取れる。`git/ref/tags/<tag>` の `.object.sha` は、注釈付きタグだとタグオブジェクトの SHA になるので使わない (`cachix/cachix-action@v18` で確認)。
- Dependabot / Renovate はこのコメント付きの形式でも SHA とコメントを一緒に更新するので、固定しても自動更新は止まらない。
- ローカルのアクション (`./.github/actions/...`) と `docker://` 参照の digest 固定済みのものは対象外。
