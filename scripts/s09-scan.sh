#!/usr/bin/env bash
set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1
report_dir="$(mktemp -d "${PWD%/*}/.taskspace-s09.XXXXXX")" || exit 1
trap 'rm -rf "$report_dir"' EXIT
chmod 777 "$report_dir"

semgrep_image='semgrep/semgrep:1.175.0@sha256:b94b53d02fd4a022f9eac4e2af1380f5c3c4c21400e79d3336bdff1d1db5e796'
gitleaks_image='ghcr.io/gitleaks/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f'

docker run --rm --mount "type=bind,src=$PWD,dst=/src,readonly" --mount "type=bind,src=$report_dir,dst=/reports" -w /src "$semgrep_image" semgrep scan --config p/csharp --config p/javascript --config p/security-audit --metrics=off --disable-version-check --json --output /reports/semgrep.json .
semgrep_status=$?
docker run --rm --mount "type=bind,src=$PWD,dst=/src,readonly" --mount "type=bind,src=$report_dir,dst=/reports" -w /src "$gitleaks_image" git /src --log-opts=HEAD --redact=100 --report-format json --report-path /reports/gitleaks-history.json --no-banner
history_status=$?
docker run --rm --mount "type=bind,src=$PWD,dst=/src,readonly" --mount "type=bind,src=$report_dir,dst=/reports" -w /src "$gitleaks_image" dir /src --redact=100 --report-format json --report-path /reports/gitleaks-working-tree.json --no-banner
tree_status=$?

mkdir -p docs/evidence/s09/latest
rm -f docs/evidence/s09/latest/semgrep.json docs/evidence/s09/latest/gitleaks-history.json docs/evidence/s09/latest/gitleaks-working-tree.json
for name in semgrep.json gitleaks-history.json gitleaks-working-tree.json; do
    if [ -f "$report_dir/$name" ]; then cp "$report_dir/$name" "docs/evidence/s09/latest/$name"; fi
done
{
    printf 'checked_commit=%s\n' "$(git rev-parse HEAD)"
    printf 'tracked_changes=%s\n' "$(git status --porcelain --untracked-files=no | wc -l | tr -d ' ')"
    printf 'untracked_entries=%s\n' "$(git ls-files --others --exclude-standard | wc -l | tr -d ' ')"
    printf 'semgrep_exit=%s\ngitleaks_history_exit=%s\ngitleaks_tree_exit=%s\n' "$semgrep_status" "$history_status" "$tree_status"
    printf 'semgrep_image=%s\ngitleaks_image=%s\n' "$semgrep_image" "$gitleaks_image"
    printf 'semgrep_profiles=p/csharp,p/javascript,p/security-audit (Registry; mutable)\n'
    printf 'gitleaks_scope=HEAD history and working tree; built-in default rules\n'
} > docs/evidence/s09/latest/run-info.txt

if [ "$semgrep_status" -ne 0 ] || [ "$history_status" -ne 0 ] || [ "$tree_status" -ne 0 ]; then
    printf 'Одна или несколько проверок завершились с ошибкой или находками. См. отчёты и коды в run-info.txt.\n' >&2
    exit 1
fi
printf 'Запуски завершены; проверьте отчёты и ограничения.\n'
