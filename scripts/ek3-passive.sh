#!/usr/bin/env bash
# Passive analysis of fixed read-only requests on the running Linux Compose candidate.
set -euo pipefail
base=${1:?API origin}
reports=${2:?report directory}
proxy=http://127.0.0.1:18091
key=$(openssl rand -hex 24)
scanner=$(docker run -d --network host ghcr.io/zaproxy/zaproxy:stable zap.sh -daemon \
  -host 127.0.0.1 -port 18091 -config "api.key=$key")
trap 'docker rm -f "$scanner" >/dev/null' EXIT
zap() {
  curl -fsS --max-time 10 -H "X-ZAP-API-Key: $key" "$proxy/JSON/$1"
}
for ((attempt=0; attempt<90; attempt++)); do
  if zap core/view/version/ >/dev/null 2>&1; then break; fi
  sleep 1
done
zap core/view/version/ > "$reports/zap-version.json"
docker inspect -f '{{.Image}}' "$scanner" > "$reports/zap-image.txt"
token=$(curl -fsS --max-time 10 -H 'Content-Type: application/json' --data '{"username":"alice","password":"Study123!"}' "$base/api/auth/login" | jq -er '.token | strings | select(length > 0)')
request() {
  local path=$1 expected=$2 status
  shift 2
  status=$(curl -sS --max-time 15 --proxy "$proxy" --noproxy '' "$@" \
    -o /dev/null -w '%{http_code}' "$base$path")
  printf '%s expected=%s actual=%s\n' "$path" "$expected" "$status" >> "$reports/dast-http.txt"
  test "$status" = "$expected"
}
: > "$reports/dast-http.txt"
request /health 200
request /api/tasks/1 401
request /api/tasks/1 200 -H "Authorization: Bearer $token"
request /api/tasks/3 404 -H "Authorization: Bearer $token"
zap "core/view/urls/?baseurl=$base" | jq -e --arg url "$base/api/tasks/3" '.urls | index($url) != null' >/dev/null
for ((attempt=0; attempt<90; attempt++)); do
  pending=$(zap pscan/view/recordsToScan/ | jq -er '.recordsToScan | tonumber')
  if ((pending == 0)); then break; fi
  sleep 1
done
test "$pending" = 0
zap "core/view/alerts/?baseurl=$base" | jq -e '.alerts | map({pluginId, alert, risk, url})' > "$reports/dast-alerts.json"
jq -e 'all(.[]; .risk != "High" and .risk != "Medium")' "$reports/dast-alerts.json" >/dev/null
