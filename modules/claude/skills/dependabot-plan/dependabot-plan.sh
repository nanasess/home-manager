#!/usr/bin/env bash
# Dependabot の PR のブランチへ空コミットを push し、push した人の権限で CI (terraform plan) を走らせる。
#
#   dependabot-plan.sh [--force] [--dry-run] [PR 番号...]
#
# PR 番号を省くと、開いている Dependabot の PR すべてが対象。
# 先頭のコミットがすでに空コミット (MESSAGE) の PR は飛ばす (--force で送り直す)。
# チェックアウトはしない (git commit-tree で先頭と同じツリーのコミットを作り、fast-forward で push する)。
set -euo pipefail

MESSAGE="ci: plan を実行する"
force=0
dry_run=0
prs=()

while [ $# -gt 0 ]; do
  case "$1" in
    --force) force=1 ;;
    --dry-run) dry_run=1 ;;
    -h | --help)
      sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *[!0-9]* | '')
      echo "error: PR 番号ではない引数: $1" >&2
      exit 2
      ;;
    *) prs+=("$1") ;;
  esac
  shift
done

git rev-parse --git-dir > /dev/null
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)

# upstream などがあるクローンでも、GitHub のリポジトリと一致するリモートを使う
remote=""
while read -r name url; do
  case "$url" in
    *"github.com/$repo" | *"github.com/$repo.git" | *"github.com:$repo" | *"github.com:$repo.git")
      remote=$name
      break
      ;;
  esac
done < <(git remote -v | awk '$3 == "(push)" {print $1, $2}')
if [ -z "$remote" ]; then
  echo "error: $repo を指すリモートがありません" >&2
  exit 1
fi

if [ ${#prs[@]} -eq 0 ]; then
  mapfile -t prs < <(gh pr list -R "$repo" --author app/dependabot --state open --json number --jq '.[].number')
  if [ ${#prs[@]} -eq 0 ]; then
    echo "$repo: 開いている Dependabot の PR はありません"
    exit 0
  fi
fi

echo "repo: $repo (remote: $remote)"
pushed=()
for pr in "${prs[@]}"; do
  info=$(gh pr view "$pr" -R "$repo" --json author,state,headRefName,headRefOid,isCrossRepository,title)
  author=$(jq -r .author.login <<< "$info")
  state=$(jq -r .state <<< "$info")
  branch=$(jq -r .headRefName <<< "$info")
  head=$(jq -r .headRefOid <<< "$info")
  title=$(jq -r .title <<< "$info")

  # Dependabot 以外の PR には送らない (人の PR は普通に push すれば plan が走る)
  if [ "$author" != "app/dependabot" ] && [ "$author" != "dependabot" ]; then
    echo "#$pr: skip (Dependabot の PR ではない: $author)"
    continue
  fi
  if [ "$state" != "OPEN" ] || [ "$(jq -r .isCrossRepository <<< "$info")" = "true" ]; then
    echo "#$pr: skip (state=$state)"
    continue
  fi

  git fetch --quiet "$remote" "refs/heads/$branch"
  fetched=$(git rev-parse FETCH_HEAD)
  if [ "$fetched" != "$head" ]; then
    echo "#$pr: skip (fetch した先頭 $fetched が PR の先頭 $head と違う。少し待って再実行する)"
    continue
  fi
  if [ "$force" -eq 0 ] && [ "$(git log -1 --format=%s "$head")" = "$MESSAGE" ]; then
    echo "#$pr: skip (送信済み。送り直すときは --force)"
    continue
  fi

  if [ "$dry_run" -eq 1 ]; then
    echo "#$pr: dry-run ($branch @ ${head:0:7}) $title"
    continue
  fi
  commit=$(git commit-tree "$head^{tree}" -p "$head" -m "$MESSAGE")
  # fast-forward だけ (先頭が変わっていたら拒否される)
  git push --quiet "$remote" "$commit:refs/heads/$branch"
  echo "#$pr: pushed ${commit:0:7} → $branch  $title"
  pushed+=("$pr")
done

if [ ${#pushed[@]} -gt 0 ]; then
  echo "pushed: ${pushed[*]}"
fi
