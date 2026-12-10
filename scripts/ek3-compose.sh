#!/usr/bin/env bash
# Run after s11-scan.sh in the same checkout and Docker daemon.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
reports=docs/evidence/s11/latest
scan="$reports/run-info.txt"
rm -f "$reports/compose-runtime.txt"
grep -qx 'completed=yes' "$scan"
commit=$(git rev-parse HEAD)
grep -qx "checked_commit=$commit" "$scan"
image_id=$(jq -er '.Metadata.ImageID' "$reports/image-scan.json")
grep -Fxq "image_id=$image_id" "$scan"
image=taskspace:s11-scan
test "$(docker image inspect -f '{{.Os}}/{{.Architecture}} {{.Id}}' "$image")" = "linux/amd64 $image_id"

scratch=$(mktemp -d)
project="ek3-$(basename "$scratch" | tr -cd '[:alnum:]' | tr '[:upper:]' '[:lower:]')"
printf 'services:\n  api:\n    image: %s\n' "$image" > "$scratch/override.yaml"
compose=(docker compose -p "$project" -f compose.yaml -f "$scratch/override.yaml")
cleanup() {
  "${compose[@]}" down -v >/dev/null
  rm -rf "$scratch"
}
trap cleanup EXIT
"${compose[@]}" config > "$reports/compose-config.yaml"
"${compose[@]}" up -d --no-build --pull never --wait
container=$("${compose[@]}" ps -q api)
actual=$(docker inspect -f '{{.Image}}' "$container")
test "$actual" = "$image_id"
address=$("${compose[@]}" port api 8080)
[[ "$address" == 127.0.0.1:* ]]
mount=$(docker inspect "$container" | jq -er '.[0].Mounts[] | select(.Destination=="/data" and .Type=="volume") | .Name')
test "$mount" = "${project}_taskspace-data"
uid=$(docker exec "$container" id -u)
test "$uid" -gt 0
base="http://$address"
report="$reports/compose-runtime.txt"
printf 'commit=%s\nimage_id=%s\nutc=%s\naddress=%s\nvolume=%s\nuid=%s\n' "$commit" "$actual" "$(date -u +%FT%TZ)" "$address" "$mount" "$uid" > "$report"
check() {
  local path=$1 expected=$2 status
  shift 2
  status=$(curl -sS --max-time 10 -o /dev/null -w '%{http_code}' "$@" "$base$path")
  printf '%s expected=%s actual=%s\n' "$path" "$expected" "$status" >> "$report"
  test "$status" = "$expected"
}
check /health 200
check /api/tasks/1 401
token=$(curl -fsS --max-time 10 -H 'Content-Type: application/json' --data '{"username":"alice","password":"Study123!"}' "$base/api/auth/login" | jq -er '.token | strings | select(length > 0)')
check /api/tasks/1 200 -H "Authorization: Bearer $token"
echo 'completed=yes' >> "$report"
bash scripts/ek3-passive.sh "$base" "$reports"
