#!/usr/bin/env bash
# Starts a workflow on a tag and waits for it to succeed.
# Usage: run-workflow.sh <workflow file> <tag>
set -euo pipefail
workflow=$1 tag=$2

newest_run() {
  gh run list --workflow "$workflow" --branch "$tag" --event workflow_dispatch \
    --limit 1 --json databaseId --jq '.[0].databaseId // 0'
}

before=$(newest_run)
gh workflow run "$workflow" --ref "$tag"

id=$before
for _ in {1..24}; do
  sleep 5
  id=$(newest_run)
  [[ "$id" == "$before" ]] || break
done
[[ "$id" != "$before" ]] || { echo "::error::$workflow did not start on $tag"; exit 1; }

echo "Waiting for $workflow run $id"
for _ in {1..120}; do
  result=$(gh run view "$id" --json status,conclusion --jq '.status + " " + (.conclusion // "")') || result=unknown
  case "$result" in
    "completed success") echo "$workflow succeeded"; exit 0 ;;
    completed*) echo "::error::$workflow run $id: $result"; exit 1 ;;
  esac
  sleep 15
done
echo "::error::$workflow run $id did not finish within 30 minutes"
exit 1
