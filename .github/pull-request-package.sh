#!/bin/bash
# usage: pull-request-package.sh <artifact name> <folder>
# Downloads what the pull request merged as this commit built and tested from the same inputs.
# The name contains the hash of those inputs. Without an exact match the folder stays absent and the job compiles.
set -euo pipefail
name=$1 folder=${2//\\//} temp=${RUNNER_TEMP//\\//}
# A new version is always compiled here, so that a release can use the packages of this build.
git diff --quiet HEAD^ HEAD -- Resources/Info.plist || exit 0
# curl starts several seconds faster than gh on a fresh Windows runner. It does not send the token on to the storage host.
api() { curl -fsSL --retry 2 --max-time 60 -H "Authorization: Bearer $GH_TOKEN" "$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/$1"; }
api "commits/$GITHUB_SHA/pulls" > "$temp/pulls.json" &
pulls=$!
api "actions/artifacts?name=$name&per_page=50" > "$temp/artifacts.json"
wait "$pulls"
# Only a branch of this repository counts, never a fork.
head=$(jq -r --arg sha "$GITHUB_SHA" --arg base "$GITHUB_REF_NAME" --arg repo "$GITHUB_REPOSITORY" \
    '[.[] | select(.merged_at != null and .merge_commit_sha == $sha and .base.ref == $base and .head.repo.full_name == $repo)][0].head.sha // empty' \
    "$temp/pulls.json" | tr -d '\r')
[[ -n "$head" ]] || { echo "No merged pull request for this commit"; exit 0; }
found=$(jq -r --arg head "$head" \
    '[.artifacts[] | select(.expired == false and .workflow_run.head_sha == $head and (.digest // "" | startswith("sha256:")))][0]
     | select(. != null) | "\(.id) \(.digest) \(.workflow_run.id)"' "$temp/artifacts.json" | tr -d '\r')
[[ -n "$found" ]] || { echo "The pull request has no package for these inputs"; exit 0; }
read -r id digest run <<< "$found"
api "actions/artifacts/$id/zip" > "$temp/package.zip" &
download=$!
state=$(api "actions/runs/$run" | jq -r '"\(.event) \(.conclusion) \(.path)"' | tr -d '\r')
wait "$download"
[[ "$state" == "pull_request success .github/workflows/ci.yml"* ]] || { echo "Ignoring run $run: $state"; exit 0; }
if command -v sha256sum > /dev/null; then sum=(sha256sum); else sum=(shasum -a 256); fi
echo "${digest#sha256:}  $temp/package.zip" | "${sum[@]}" -c -
# Git Bash on the Windows runners has no unzip.
if command -v unzip > /dev/null; then unzip -q "$temp/package.zip" -d "$folder.new"; else 7z x -bso0 -o"$folder.new" "$temp/package.zip"; fi
mv "$folder.new" "$folder"
echo "Using the package from $GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$run"
