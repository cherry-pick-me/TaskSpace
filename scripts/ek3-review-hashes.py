"""Verify redacted history findings against the two previously triaged report hashes."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys


def git_output(*args):
    return subprocess.check_output(["git", *args])


source = git_output("rev-parse", "53d12e9^{commit}").decode().strip()
known = {}
for phase in ("before", "after"):
    directory = f"docs/evidence/s12/{phase}"
    digest = hashlib.sha256(git_output("show", f"{source}:{directory}/authenticated.json")).hexdigest()
    path = f"{directory}/run-info.json"
    lines = git_output("show", f"{source}:{path}").decode("utf-8-sig").splitlines()
    for number, line in enumerate(lines, start=1):
        if line.strip().lower() == f'"authenticated.json": "{digest}"':
            known[(path, number)] = (line, digest)

findings = json.loads(Path(sys.argv[1]).read_text())
for item in findings:
    key = (item["File"], item["StartLine"])
    if (item["Commit"] != source or item["RuleID"] != "generic-api-key"
            or key not in known or item["EndLine"] != key[1]):
        sys.exit("Unreviewed Gitleaks finding. Inspect the redacted report.")
    line, digest = known[key]
    match = line[item["StartColumn"] - 1:item["EndColumn"]]
    if digest not in match.lower():
        sys.exit("Finding does not cover the known report hash.")
print(f"Reviewed {len(findings)} findings.")
