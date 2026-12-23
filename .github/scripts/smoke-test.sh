#!/usr/bin/env bash
# Starts both images with a throwaway MariaDB on a network without internet
# access and checks that they answer over HTTP on the expected Node version.
# Usage: smoke-test.sh <frontend image> <backend image> <node version>
set -euo pipefail
frontend=$1 backend=$2 node=$3

db_image=$(sed -nE 's/^ *image: *(mariadb:[^ #]+).*/\1/p' "$(dirname "$0")/../../docker-compose.yaml" | tr -d '\r')
name="smoke-$$"
trap 'docker rm -fv "$name-fe" "$name-be" "$name-db" >/dev/null 2>&1 || true; docker network rm "$name" >/dev/null' EXIT

docker network create --internal "$name" >/dev/null
docker run -d --name "$name-db" --network "$name" -e MARIADB_RANDOM_ROOT_PASSWORD=1 \
  -e MARIADB_DATABASE=smoke -e MARIADB_USER=smoke -e MARIADB_PASSWORD=smoke "$db_image" >/dev/null
docker run -d --name "$name-be" --network "$name" -e DB_HOST="$name-db" \
  -e DB_NAME=smoke -e DB_USER=smoke -e DB_PASSWORD=smoke "$backend" >/dev/null
docker run -d --name "$name-fe" --network "$name" -e BACKEND_URL="http://$name-be:4100" "$frontend" >/dev/null

check() {
  local id=$1 url=$2 actual
  fail() { echo "::error::$id: $*"; docker logs --tail 30 "$id" 2>&1; return 1; }
  running() { [[ "$(docker inspect -f '{{.State.Running}}' "$id")" == true ]]; }
  get() { docker exec "$id" wget -q -T 5 -O - "$url" >/dev/null 2>&1; }

  actual=$(docker exec "$id" node --version) || { fail "container is not running"; return 1; }
  [[ "$actual" == "v$node" ]] || { fail "runs Node $actual, expected v$node"; return 1; }
  for _ in {1..45}; do
    running || { fail "container stopped"; return 1; }
    if get; then
      sleep 5 # catch a crash shortly after startup
      get || { fail "stopped answering after startup"; return 1; }
      echo "$id: OK on Node $actual"
      return 0
    fi
    sleep 1
  done
  fail "no successful answer from $url"
}

check "$name-fe" http://127.0.0.1:4000/ & fe=$!
check "$name-be" http://127.0.0.1:4100/healthz & be=$!
status=0
wait "$fe" || status=1
wait "$be" || status=1
exit "$status"
