#!/usr/bin/env bash
# Pins the newest Node patch/minor release (same major) in the Dockerfiles and
# bumps the app and chart versions. Changes files only; node-update.yml commits.
set -euo pipefail
cd "$(dirname "$0")/../.."

DOCKERFILES=(app/Dockerfile backend/Dockerfile backend/Dockerfile.dev)
CHART=helm/live-home-page/Chart.yaml
OUT="${GITHUB_OUTPUT:-/dev/stdout}"

fail() { echo "::error::$*"; exit 1; }
bump_patch() { echo "${1%.*}.$((${1##*.} + 1))"; }

pins=$(grep -ohE '^FROM node:[^ ]+' "${DOCKERFILES[@]}" | tr -d '\r' | sort -u)
[[ "$pins" =~ ^FROM\ node:([0-9]+)\.([0-9]+\.[0-9]+)-alpine$ ]] ||
  fail "Expected one exact node:X.Y.Z-alpine pin in all Dockerfiles, found: $pins"
major="${BASH_REMATCH[1]}"
current="$major.${BASH_REMATCH[2]}"

json=$(curl -fsS --retry 3 "https://hub.docker.com/v2/repositories/library/node/tags?page_size=100&name=$major.")
latest=$(grep -oE "\"name\": *\"$major\.[0-9]+\.[0-9]+-alpine\"" <<<"$json" |
  grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -1) || fail "No Node $major alpine tags found on Docker Hub"

newest=$(printf '%s\n' "$current" "$latest" | sort -V | tail -1)
if [[ "$newest" == "$current" ]]; then
  echo "Node $current is up to date (newest on Docker Hub: $latest)"
  echo "changed=false" >>"$OUT"
  exit 0
fi

app=$(sed -nE 's/^\$version="([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' tag.ps1)
chart_app=$(sed -nE 's/^appVersion: v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$CHART")
chart=$(sed -nE 's/^version: ([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$CHART")
[[ -n "$app" && -n "$chart" ]] || fail "Could not read the versions from tag.ps1 and $CHART"
[[ "$app" == "$chart_app" ]] || fail "tag.ps1 ($app) and Chart appVersion ($chart_app) differ"

new_app=$(bump_patch "$app")
new_chart=$(bump_patch "$chart")
for tag in "v$new_app" "live-home-page-$new_chart"; do
  ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "Tag $tag already exists"
done

sed -i "s/^FROM node:$current-alpine/FROM node:$latest-alpine/" "${DOCKERFILES[@]}"
sed -i "s/^\$version=\"$app\"/\$version=\"$new_app\"/" tag.ps1
sed -i -e "s/^version: $chart/version: $new_chart/" -e "s/^appVersion: v$app/appVersion: v$new_app/" "$CHART"

echo "Node $current -> $latest, app v$app -> v$new_app, chart $chart -> $new_chart"
{
  echo "changed=true"
  echo "node=$latest"
  echo "tag=v$new_app"
  echo "chart=$new_chart"
} >>"$OUT"
