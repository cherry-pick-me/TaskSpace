"""Verify redacted history findings against verified DAST report hashes."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys


def git_output(*args):
    return subprocess.check_output(["git", *args])


reports = [
    ("53d12e9", "docs/evidence/s12/before"),
    ("53d12e9", "docs/evidence/s12/after"),
    ("d93a6ae", "docs/evidence/s13/dast"),
]
known = {}
for revision, directory in reports:
    source = git_output("rev-parse", f"{revision}^{{commit}}").decode().strip()
    digest = hashlib.sha256(git_output("show", f"{source}:{directory}/authenticated.json")).hexdigest()
    path = f"{directory}/run-info.json"
    lines = git_output("show", f"{source}:{path}").decode("utf-8-sig").splitlines()
    for number, line in enumerate(lines, start=1):
        if line.strip().lower() == f'"authenticated.json": "{digest}"':
            known[(source, path, number)] = (line, digest)

findings = json.loads(Path(sys.argv[1]).read_text())
for item in findings:
    key = (item["Commit"], item["File"], item["StartLine"])
    if (item["RuleID"] != "generic-api-key"
            or key not in known or item["EndLine"] != item["StartLine"]):
        sys.exit(f"Unreviewed Gitleaks finding: {key!r}, rule {item['RuleID']!r}.")
    line, digest = known[key]
    match = line[item["StartColumn"] - 1:item["EndColumn"]]
    if digest not in match.lower():
        sys.exit("Finding does not cover the known report hash.")
print(f"Reviewed {len(findings)} findings.")
