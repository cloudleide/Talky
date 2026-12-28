#!/bin/bash
# usage: pull-request-package.sh <artifact name> <folder>
# Downloads what the pull request merged as this commit built and tested from the same inputs.
# The name contains the hash of those inputs. Without an exact match the folder stays absent and the job compiles.
set -euo pipefail
name=$1 folder=${2//\\//} temp=${RUNNER_TEMP//\\//} repo=repos/$GITHUB_REPOSITORY
# A new version is always compiled here, so that a release can use the packages of this build.
git diff --quiet HEAD^ HEAD -- Resources/Info.plist || exit 0
# Only a branch of this repository counts, never a fork.
head=$(gh api "$repo/commits/$GITHUB_SHA/pulls" | jq -r --arg sha "$GITHUB_SHA" --arg base "$GITHUB_REF_NAME" --arg repo "$GITHUB_REPOSITORY" \
    '[.[] | select(.merged_at != null and .merge_commit_sha == $sha and .base.ref == $base and .head.repo.full_name == $repo)][0].head.sha // empty')
[[ -n "$head" ]] || { echo "No merged pull request for this commit"; exit 0; }
found=$(gh api "$repo/actions/artifacts?name=$name&per_page=50" | jq -r --arg head "$head" \
    '[.artifacts[] | select(.expired == false and .workflow_run.head_sha == $head and (.digest // "" | startswith("sha256:")))][0]
     | select(. != null) | "\(.id) \(.digest) \(.workflow_run.id)"')
[[ -n "$found" ]] || { echo "The pull request has no package for these inputs"; exit 0; }
read -r id digest run <<< "$found"
state=$(gh api "$repo/actions/runs/$run" | jq -r '"\(.event) \(.conclusion) \(.path)"')
[[ "$state" == "pull_request success .github/workflows/ci.yml"* ]] || { echo "Ignoring run $run: $state"; exit 0; }
gh api "$repo/actions/artifacts/$id/zip" > "$temp/package.zip"
echo "${digest#sha256:}  $temp/package.zip" | shasum -a 256 -c -
unzip -q "$temp/package.zip" -d "$folder.new"
mv "$folder.new" "$folder"
echo "Using the package from $GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$run"
